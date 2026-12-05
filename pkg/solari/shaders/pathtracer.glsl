// Solari's reference pathtracer (Bevy 0.20 crates/bevy_solari: pathtracer/
// pathtracer.wesl, with scene/bindings.wesl, scene/brdf.wesl and
// scene/sampling.wesl and the bevy_pbr helpers they import), in GLSL for
// the native-API escape hatch (Phase 14 T14g).
//
// Divergences from Bevy's shaders:
// - No binding arrays (D16): one vertex and one index buffer hold every
//   mesh (offsets in `geometry`), and every material texture is a layer of
//   one rgba8 2D array texture; base colour and emissive layers hold sRGB
//   bytes and are decoded here.
// - F_AB uses Bevy's polynomial approximation (its non-DFG_LUT path).
// - No environment map light yet: rays that miss return black.
#version 460
#extension GL_EXT_ray_query : require

layout(local_size_x = 8, local_size_y = 8) in;

const float PI = 3.141592653589793;
const float PI_2 = 6.283185307179586;
const float RAY_T_MIN = 0.001;
const float RAY_T_MAX = 100000.0;
const float MIRROR_ROUGHNESS_THRESHOLD = 0.001;
const uint TEXTURE_MAP_NONE = 0xFFFFFFFFu;
const uint LIGHT_SOURCE_KIND_DIRECTIONAL = 1u;

struct PackedVertex {
	vec4 a; // position.xyz, normal.x
	vec4 b; // normal.yz, uv
	vec4 tangent;
};

struct InstanceGeometry {
	uint vertex_offset;
	uint index_offset;
	uint triangle_count;
	uint material_id;
};

struct Material {
	uint normal_map_texture_id;
	uint base_color_texture_id;
	uint emissive_texture_id;
	uint metallic_roughness_texture_id;
	vec4 base_color_roughness; // base_color.rgb, perceptual_roughness
	vec4 emissive_metallic;    // emissive.rgb, metallic
	vec4 reflectance;          // x
};

struct LightSource {
	uint kind; // bit 0: kind; bits 1..: triangle count of an emissive mesh
	uint id;   // instance or directional light
	uint pad0;
	uint pad1;
};

struct DirectionalLight {
	vec4 direction_to_light_cos_theta_max;
	vec4 luminance_inverse_pdf;
};

layout(binding = 0) uniform accelerationStructureEXT tlas;
layout(std430, binding = 1) readonly buffer Vertices { PackedVertex vertices[]; };
layout(std430, binding = 2) readonly buffer Indices { uint indices[]; };
layout(std430, binding = 3) readonly buffer Materials { Material materials[]; };
layout(std430, binding = 4) readonly buffer Transforms { vec4 transforms[]; }; // 3 rows per instance
layout(std430, binding = 5) readonly buffer Geometry { InstanceGeometry geometry[]; };
layout(std430, binding = 6) readonly buffer LightSources { LightSource light_sources[]; };
layout(std430, binding = 7) readonly buffer DirectionalLights { DirectionalLight directional_lights[]; };
layout(std140, binding = 8) uniform View {
	mat4 world_from_clip;
	vec4 world_position;
	vec4 viewport; // x, y, width, height
	vec4 params;   // x: exposure, y: light count, z: reset (1), w: unused
} view;

layout(binding = 0, rgba32f) uniform image2D accumulation_texture;
layout(binding = 1, rgba16f) uniform writeonly image2D view_output;
layout(binding = 2) uniform sampler2DArray material_textures;

// --- bevy_pbr::render::utils -------------------------------------------------

uint rand_u(inout uint state) {
	state = state * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return (word >> 22u) ^ word;
}

float rand_f(inout uint state) {
	state = state * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return float((word >> 22u) ^ word) * uintBitsToFloat(0x2f800004u);
}

vec2 rand_vec2f(inout uint state) {
	float x = rand_f(state);
	float y = rand_f(state);
	return vec2(x, y);
}

uint rand_range_u(uint n, inout uint state) {
	return rand_u(state) % n;
}

vec3 sample_cosine_hemisphere(vec3 normal, inout uint rng) {
	float cos_theta = 1.0 - 2.0 * rand_f(rng);
	float phi = PI_2 * rand_f(rng);
	float sin_theta = sqrt(max(1.0 - cos_theta * cos_theta, 0.0));
	vec3 direction = normal + vec3(sin_theta * cos(phi), sin_theta * sin(phi), cos_theta);
	float len_sq = dot(direction, direction);
	if (len_sq < 1e-8) {
		return normal;
	}
	return direction * inversesqrt(len_sq);
}

// --- bevy_render::maths ---------------------------------------------------------

float copysign_(float a, float b) {
	return uintBitsToFloat((floatBitsToUint(a) & 0x7FFFFFFFu) | (floatBitsToUint(b) & 0x80000000u));
}

mat3 orthonormalize(vec3 z_basis) {
	float sign_ = copysign_(1.0, z_basis.z);
	float a = -1.0 / (sign_ + z_basis.z);
	float b = z_basis.x * z_basis.y * a;
	vec3 x_basis = vec3(1.0 + sign_ * z_basis.x * z_basis.x * a, sign_ * b, -sign_ * z_basis.x);
	vec3 y_basis = vec3(b, sign_ + z_basis.y * z_basis.y * a, -z_basis.y);
	return mat3(x_basis, y_basis, z_basis);
}

float luminance(vec3 v) {
	return dot(v, vec3(0.2126, 0.7152, 0.0722));
}

// --- bevy_pbr::render::pbr_lighting -------------------------------------------

float D_GGX(float roughness, float NdotH) {
	float one_minus = 1.0 - NdotH * NdotH;
	float a = NdotH * roughness;
	float k = roughness / (one_minus + a * a);
	return k * k * (1.0 / PI);
}

float V_SmithGGXCorrelated(float roughness, float NdotV, float NdotL) {
	float a2 = roughness * roughness;
	float lambdaV = NdotL * sqrt((NdotV - a2 * NdotV) * NdotV + a2);
	float lambdaL = NdotV * sqrt((NdotL - a2 * NdotL) * NdotL + a2);
	return 0.5 / (lambdaV + lambdaL);
}

vec3 specular_multiscatter(float D, float V, vec3 F, vec3 F0, vec2 F_ab, float specular_intensity) {
	vec3 Fr = (specular_intensity * D * V) * F;
	Fr *= 1.0 + F0 * (1.0 / (F_ab.x + F_ab.y) - 1.0);
	return Fr;
}

vec2 F_AB(float perceptual_roughness, float NdotV) {
	vec4 c0 = vec4(-1.0, -0.0275, -0.572, 0.022);
	vec4 c1 = vec4(1.0, 0.0425, 1.04, -0.04);
	vec4 r = perceptual_roughness * c0 + c1;
	float a004 = min(r.x * r.x, exp2(-9.28 * NdotV)) * r.x + r.y;
	return max(vec2(-1.04, 1.04) * a004 + r.zw, vec2(0.00005));
}

vec3 calculate_F0_dielectric(vec3 reflectance) {
	return 0.16 * reflectance * reflectance;
}

// --- scene/bindings -------------------------------------------------------------

struct ResolvedMaterial {
	vec3 base_color;
	vec3 emissive;
	float reflectance;
	float perceptual_roughness;
	float roughness;
	float metallic;
};

struct ResolvedRayHitFull {
	vec3 world_position;
	vec3 world_normal;
	vec3 geometric_world_normal;
	vec2 uv;
	float triangle_area;
	uint triangle_count;
	ResolvedMaterial material;
};

struct RayHit {
	bool hit;
	float t;
	uint instance;
	uint primitive;
	vec2 barycentrics;
};

RayHit trace_ray(vec3 origin, vec3 direction, float t_min, float t_max, bool first_hit) {
	rayQueryEXT rq;
	uint flags = gl_RayFlagsOpaqueEXT | (first_hit ? gl_RayFlagsTerminateOnFirstHitEXT : 0u);
	rayQueryInitializeEXT(rq, tlas, flags, 0xFFu, origin, t_min, direction, t_max);
	while (rayQueryProceedEXT(rq)) {
	}
	RayHit h;
	h.hit = rayQueryGetIntersectionTypeEXT(rq, true) == gl_RayQueryCommittedIntersectionTriangleEXT;
	h.t = 0.0;
	h.instance = 0u;
	h.primitive = 0u;
	h.barycentrics = vec2(0.0);
	if (h.hit) {
		h.t = rayQueryGetIntersectionTEXT(rq, true);
		h.instance = uint(rayQueryGetIntersectionInstanceCustomIndexEXT(rq, true));
		h.primitive = uint(rayQueryGetIntersectionPrimitiveIndexEXT(rq, true));
		h.barycentrics = rayQueryGetIntersectionBarycentricsEXT(rq, true);
	}
	return h;
}

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

vec3 sample_texture(uint id, vec2 uv) {
	return textureLod(material_textures, vec3(uv, float(id)), 0.0).rgb;
}

ResolvedMaterial resolve_material(Material material, vec2 uv) {
	ResolvedMaterial m;
	m.base_color = material.base_color_roughness.rgb;
	if (material.base_color_texture_id != TEXTURE_MAP_NONE) {
		m.base_color *= srgb_to_linear(sample_texture(material.base_color_texture_id, uv));
	}
	m.emissive = material.emissive_metallic.rgb;
	if (material.emissive_texture_id != TEXTURE_MAP_NONE) {
		m.emissive *= srgb_to_linear(sample_texture(material.emissive_texture_id, uv));
	}
	m.reflectance = material.reflectance.x;
	m.perceptual_roughness = material.base_color_roughness.a;
	m.metallic = material.emissive_metallic.a;
	if (material.metallic_roughness_texture_id != TEXTURE_MAP_NONE) {
		vec3 mr = sample_texture(material.metallic_roughness_texture_id, uv);
		m.perceptual_roughness *= mr.g;
		m.metallic *= mr.b;
	}
	m.roughness = m.perceptual_roughness * m.perceptual_roughness;
	return m;
}

vec3 transform_point(uint instance, vec3 p) {
	vec4 q = vec4(p, 1.0);
	return vec3(dot(transforms[instance * 3u], q), dot(transforms[instance * 3u + 1u], q),
		dot(transforms[instance * 3u + 2u], q));
}

ResolvedRayHitFull resolve_triangle_data_full(uint instance, uint triangle_id, vec3 barycentrics) {
	InstanceGeometry g = geometry[instance];
	Material material = materials[g.material_id];
	uint i0 = indices[g.index_offset + triangle_id * 3u] + g.vertex_offset;
	uint i1 = indices[g.index_offset + triangle_id * 3u + 1u] + g.vertex_offset;
	uint i2 = indices[g.index_offset + triangle_id * 3u + 2u] + g.vertex_offset;
	PackedVertex v0 = vertices[i0];
	PackedVertex v1 = vertices[i1];
	PackedVertex v2 = vertices[i2];
	vec3 w0 = transform_point(instance, v0.a.xyz);
	vec3 w1 = transform_point(instance, v1.a.xyz);
	vec3 w2 = transform_point(instance, v2.a.xyz);
	ResolvedRayHitFull r;
	r.world_position = mat3(w0, w1, w2) * barycentrics;
	r.uv = mat3x2(v0.b.zw, v1.b.zw, v2.b.zw) * barycentrics;
	// The upper 3x3 of the transform (rows) as columns, then its cofactor
	// for normals, as Bevy does.
	vec3 c0 = vec3(transforms[instance * 3u].x, transforms[instance * 3u + 1u].x, transforms[instance * 3u + 2u].x);
	vec3 c1 = vec3(transforms[instance * 3u].y, transforms[instance * 3u + 1u].y, transforms[instance * 3u + 2u].y);
	vec3 c2 = vec3(transforms[instance * 3u].z, transforms[instance * 3u + 1u].z, transforms[instance * 3u + 2u].z);
	mat3 t3 = mat3(c0, c1, c2);
	mat3 cofactor = mat3(cross(c1, c2), cross(c2, c0), cross(c0, c1));
	float det = dot(c0, cofactor[0]);
	float det_sign = det == 0.0 ? 1.0 : sign(det);
	vec3 local_tangent = mat3(v0.tangent.xyz, v1.tangent.xyz, v2.tangent.xyz) * barycentrics;
	vec4 world_tangent = vec4(normalize(t3 * local_tangent + vec3(1e-12)), v0.tangent.w * det_sign);
	vec3 n0 = vec3(v0.a.w, v0.b.xy);
	vec3 n1 = vec3(v1.a.w, v1.b.xy);
	vec3 n2 = vec3(v2.a.w, v2.b.xy);
	vec3 local_normal = mat3(n0, n1, n2) * barycentrics;
	vec3 world_normal = normalize(det_sign * (cofactor * local_normal));
	r.geometric_world_normal = world_normal;
	if (material.normal_map_texture_id != TEXTURE_MAP_NONE) {
		vec3 N = world_normal;
		vec3 T = world_tangent.xyz;
		vec3 B = world_tangent.w * cross(N, T);
		vec3 Nt = sample_texture(material.normal_map_texture_id, r.uv) * 2.0 - 1.0;
		Nt.z = sqrt(max(1.0 - dot(Nt.xy, Nt.xy), 0.0));
		world_normal = normalize(Nt.x * T + Nt.y * B + Nt.z * N);
	}
	r.world_normal = world_normal;
	r.triangle_area = length(cross(w0 - w1, w0 - w2)) / 2.0;
	r.triangle_count = g.triangle_count;
	r.material = resolve_material(material, r.uv);
	return r;
}

ResolvedRayHitFull resolve_ray_hit_full(RayHit h) {
	vec3 bary = vec3(1.0 - h.barycentrics.x - h.barycentrics.y, h.barycentrics);
	return resolve_triangle_data_full(h.instance, h.primitive, bary);
}

// --- scene/sampling -------------------------------------------------------------

float balance_heuristic(float f, float g) {
	if (f == 0.0) {
		return 0.0;
	}
	float weight = 1.0 / (1.0 + (g / f));
	return isnan(weight) ? 0.5 : weight;
}

float power_heuristic(float f, float g) {
	return balance_heuristic(f * f, g * g);
}

vec3 sample_ggx_vndf(vec3 wi_tangent, float roughness, inout uint rng) {
	if (roughness <= MIRROR_ROUGHNESS_THRESHOLD) {
		return vec3(-wi_tangent.xy, wi_tangent.z);
	}
	vec3 i = wi_tangent;
	vec2 rand = rand_vec2f(rng);
	vec3 i_std = normalize(vec3(i.xy * roughness, i.z));
	float phi = PI_2 * rand.x;
	float a = roughness;
	float s = 1.0 + length(i.xy);
	float a2 = a * a;
	float s2 = s * s;
	float k = (1.0 - a2) * s2 / (s2 + a2 * i.z * i.z);
	float b = i.z > 0.0 ? k * i_std.z : i_std.z;
	float z = fma(1.0 - rand.y, 1.0 + b, -b);
	float sin_theta = sqrt(clamp(1.0 - z * z, 0.0, 1.0));
	vec3 o_std = vec3(sin_theta * cos(phi), sin_theta * sin(phi), z);
	vec3 m_std = i_std + o_std;
	vec3 m = normalize(vec3(m_std.xy * roughness, m_std.z));
	return 2.0 * dot(i, m) * m - i;
}

bool ggx_vndf_sample_invalid(vec3 ray_tangent) {
	return !(ray_tangent.z > 0.0);
}

float ggx_vndf_pdf(vec3 wi_tangent, vec3 wo_tangent, float roughness) {
	if (roughness <= MIRROR_ROUGHNESS_THRESHOLD) {
		vec3 mirror_wo = vec3(-wi_tangent.xy, wi_tangent.z);
		return distance(mirror_wo, wo_tangent) < 0.0001 ? uintBitsToFloat(0x7F800000u) : 0.0;
	}
	vec3 i = wi_tangent;
	vec3 o = wo_tangent;
	vec3 m = normalize(i + o);
	float ndf = D_GGX(roughness, clamp(m.z, 0.0, 1.0));
	vec2 ai = roughness * i.xy;
	float len2 = dot(ai, ai);
	float t = sqrt(len2 + i.z * i.z);
	float pdf;
	if (i.z >= 0.0) {
		float a = roughness;
		float s = 1.0 + length(i.xy);
		float a2 = a * a;
		float s2 = s * s;
		float k = (1.0 - a2) * s2 / (s2 + a2 * i.z * i.z);
		pdf = ndf / (2.0 * (k * i.z + t));
	} else {
		pdf = ndf * (t - i.z) / (2.0 * len2);
	}
	return isnan(pdf) ? 0.0 : pdf;
}

struct ResolvedLightSample {
	vec4 world_position;
	vec3 world_normal;
	vec3 radiance;
	float inverse_pdf;
};

struct LightContribution {
	vec3 radiance;
	float inverse_pdf;
	float inverse_solid_angle_pdf;
	vec3 wi;
	bool brdf_rays_can_hit;
};

vec3 triangle_barycentrics(uint seed) {
	uint rng = seed;
	vec2 b = rand_vec2f(rng);
	if (b.x + b.y > 1.0) {
		b = 1.0 - b;
	}
	return vec3(1.0 - b.x - b.y, b);
}

ResolvedLightSample resolve_light_sample(uint light_id, uint seed, LightSource light_source) {
	ResolvedLightSample s;
	if (light_source.kind == LIGHT_SOURCE_KIND_DIRECTIONAL) {
		DirectionalLight d = directional_lights[light_source.id];
		uint rng = seed;
		vec2 random = rand_vec2f(rng);
		float cos_theta_max = d.direction_to_light_cos_theta_max.w;
		float cos_theta = (1.0 - random.x) + random.x * cos_theta_max;
		float sin_theta = sqrt(1.0 - cos_theta * cos_theta);
		float phi = random.y * PI_2;
		vec3 dir = vec3(cos(phi) * sin_theta, sin(phi) * sin_theta, cos_theta);
		dir = orthonormalize(d.direction_to_light_cos_theta_max.xyz) * dir;
		s.world_position = vec4(dir, 0.0);
		s.world_normal = -dir;
		s.radiance = d.luminance_inverse_pdf.rgb;
		s.inverse_pdf = d.luminance_inverse_pdf.w;
		return s;
	}
	uint triangle_count = light_source.kind >> 1u;
	uint triangle_id = light_id & 0xFFFFu;
	ResolvedRayHitFull t = resolve_triangle_data_full(light_source.id, triangle_id, triangle_barycentrics(seed));
	s.world_position = vec4(t.world_position, 1.0);
	s.world_normal = t.world_normal;
	s.radiance = t.material.emissive;
	s.inverse_pdf = float(triangle_count) * t.triangle_area;
	return s;
}

LightContribution calculate_resolved_light_contribution(ResolvedLightSample s, vec3 ray_origin) {
	vec3 ray = s.world_position.xyz - (s.world_position.w * ray_origin);
	float light_distance = length(ray);
	vec3 wi = ray / light_distance;
	float cos_theta_light = clamp(dot(-wi, s.world_normal), 0.0, 1.0);
	float denominator = cos_theta_light / (light_distance * light_distance);
	LightContribution c;
	c.radiance = s.radiance * denominator;
	c.inverse_pdf = s.inverse_pdf;
	c.inverse_solid_angle_pdf = s.inverse_pdf * denominator;
	c.wi = wi;
	c.brdf_rays_can_hit = s.world_position.w == 1.0;
	return c;
}

float trace_visibility(vec3 ray_origin, vec4 point) {
	vec3 ray_direction = point.xyz;
	float ray_t_max = RAY_T_MAX;
	if (point.w == 1.0) {
		vec3 ray = ray_direction - ray_origin;
		float dist = length(ray);
		ray_direction = ray / dist;
		ray_t_max = dist - RAY_T_MIN;
	}
	if (ray_t_max < RAY_T_MIN) {
		return 0.0;
	}
	return trace_ray(ray_origin, ray_direction, RAY_T_MIN, ray_t_max, true).hit ? 0.0 : 1.0;
}

LightContribution sample_random_light(vec3 ray_origin, vec3 origin_world_normal, inout uint rng) {
	uint light_count = uint(view.params.y);
	uint light_id = rand_range_u(light_count, rng);
	LightSource source = light_sources[light_id];
	uint triangle_id = 0u;
	if (source.kind != LIGHT_SOURCE_KIND_DIRECTIONAL) {
		triangle_id = rand_range_u(source.kind >> 1u, rng);
	}
	uint seed = rand_u(rng);
	ResolvedLightSample s = resolve_light_sample((light_id << 16u) | triangle_id, seed, source);
	s.inverse_pdf *= float(light_count);
	LightContribution c = calculate_resolved_light_contribution(s, ray_origin);
	c.radiance *= trace_visibility(ray_origin, s.world_position);
	return c;
}

float random_emissive_light_pdf(ResolvedRayHitFull hit, float ray_distance, float NdotV) {
	float light_count = view.params.y;
	float area_pdf = 1.0 / (light_count * float(hit.triangle_count) * hit.triangle_area);
	return area_pdf * (ray_distance * ray_distance) / NdotV;
}

// --- scene/brdf -------------------------------------------------------------------

struct LobeReflectances {
	vec3 specular;
	vec3 diffuse;
};

LobeReflectances lobe_reflectances(vec3 F0_metal, vec3 F0_dielectric, ResolvedMaterial m, vec2 F_ab) {
	float ms = 1.0 / (F_ab.x + F_ab.y) - 1.0;
	vec3 rho_metal = (F0_metal * F_ab.x + F_ab.y) * (1.0 + F0_metal * ms);
	vec3 rho_dielectric = (F0_dielectric * F_ab.x + F_ab.y) * (1.0 + F0_dielectric * ms);
	LobeReflectances r;
	r.specular = mix(rho_dielectric, rho_metal, m.metallic);
	r.diffuse = (1.0 - m.metallic) * (1.0 - rho_dielectric) * m.base_color;
	return r;
}

float specular_lobe_sampling_probability(LobeReflectances rho, float perceptual_roughness) {
	float specular_luminance = luminance(rho.specular);
	float total = specular_luminance + luminance(rho.diffuse);
	float energy = specular_luminance / max(total, 0.0001);
	float biased = mix(0.5, energy, perceptual_roughness);
	return max(energy, biased);
}

vec3 fresnel(vec3 f0, float LdotH) {
	return f0 + (1.0 - f0) * pow(clamp(1.0 - LdotH, 0.0, 1.0), 5.0);
}

vec3 evaluate_diffuse_brdf(vec3 wo, vec3 wi, vec3 n, ResolvedMaterial m, vec2 F_ab) {
	float NdotL = dot(n, wi);
	float NdotV = dot(n, wo);
	if (NdotL < 0.0001 || NdotV < 0.0001) {
		return vec3(0.0);
	}
	LobeReflectances rho = lobe_reflectances(m.base_color, calculate_F0_dielectric(vec3(m.reflectance)), m, F_ab);
	return rho.diffuse / PI * NdotL;
}

vec3 evaluate_specular_brdf(vec3 wo, vec3 wi, vec3 n, ResolvedMaterial m, vec2 F_ab) {
	vec3 H = normalize(wi + wo);
	float NdotL = dot(n, wi);
	float NdotH = min(dot(n, H), 1.0);
	float LdotH = dot(wi, H);
	float NdotV = dot(n, wo);
	if (NdotL < 0.0001 || NdotH < 0.0001 || LdotH < 0.0001 || NdotV < 0.0001) {
		return vec3(0.0);
	}
	vec3 F0_metal = m.base_color;
	vec3 F0_dielectric = calculate_F0_dielectric(vec3(m.reflectance));
	if (m.roughness <= MIRROR_ROUGHNESS_THRESHOLD) {
		vec3 mirror_wi = 2.0 * NdotV * n - wo;
		if (distance(mirror_wi, wi) < 0.0001) {
			return mix(fresnel(F0_dielectric, LdotH), fresnel(F0_metal, LdotH), m.metallic);
		}
		return vec3(0.0);
	}
	float D = D_GGX(m.roughness, NdotH);
	float Vs = V_SmithGGXCorrelated(m.roughness, NdotV, NdotL);
	return mix(specular_multiscatter(D, Vs, fresnel(F0_dielectric, LdotH), F0_dielectric, F_ab, 1.0),
		specular_multiscatter(D, Vs, fresnel(F0_metal, LdotH), F0_metal, F_ab, 1.0), m.metallic) * NdotL;
}

vec3 evaluate_brdf(vec3 wo, vec3 wi, vec3 n, ResolvedMaterial m, vec2 F_ab) {
	return evaluate_diffuse_brdf(wo, wi, n, m, F_ab) + evaluate_specular_brdf(wo, wi, n, m, F_ab);
}

float brdf_pdf(vec3 wo, vec3 wi, vec3 n, ResolvedMaterial m, vec2 F_ab) {
	LobeReflectances rho = lobe_reflectances(m.base_color, calculate_F0_dielectric(vec3(m.reflectance)), m, F_ab);
	float specular_weight = specular_lobe_sampling_probability(rho, m.perceptual_roughness);
	mat3 TBN = orthonormalize(n);
	vec3 wo_t = vec3(dot(wo, TBN[0]), dot(wo, TBN[1]), dot(wo, TBN[2]));
	vec3 wi_t = vec3(dot(wi, TBN[0]), dot(wi, TBN[1]), dot(wi, TBN[2]));
	return (1.0 - specular_weight) * (wi_t.z / PI) + specular_weight * ggx_vndf_pdf(wo_t, wi_t, m.roughness);
}

struct BrdfSample {
	vec3 wi;
	vec3 throughput;
	float pdf;
};

BrdfSample evaluate_and_sample_brdf(vec3 wo, vec3 n, ResolvedMaterial m, vec2 F_ab, inout uint rng) {
	BrdfSample r;
	r.wi = vec3(0.0);
	r.throughput = vec3(0.0);
	r.pdf = 0.0;
	if (dot(n, wo) < 0.0001) {
		return r;
	}
	LobeReflectances rho = lobe_reflectances(m.base_color, calculate_F0_dielectric(vec3(m.reflectance)), m, F_ab);
	float specular_weight = specular_lobe_sampling_probability(rho, m.perceptual_roughness);
	float diffuse_weight = 1.0 - specular_weight;
	mat3 TBN = orthonormalize(n);
	vec3 wo_t = vec3(dot(wo, TBN[0]), dot(wo, TBN[1]), dot(wo, TBN[2]));
	vec3 wi;
	vec3 wi_t;
	if (rand_f(rng) < diffuse_weight) {
		wi = sample_cosine_hemisphere(n, rng);
		wi_t = vec3(dot(wi, TBN[0]), dot(wi, TBN[1]), dot(wi, TBN[2]));
	} else {
		wi_t = sample_ggx_vndf(wo_t, m.roughness, rng);
		if (ggx_vndf_sample_invalid(wi_t)) {
			return r;
		}
		wi = wi_t.x * TBN[0] + wi_t.y * TBN[1] + wi_t.z * TBN[2];
		if (m.roughness <= MIRROR_ROUGHNESS_THRESHOLD) {
			r.wi = wi;
			r.throughput = evaluate_specular_brdf(wo, wi, n, m, F_ab) / specular_weight;
			r.pdf = uintBitsToFloat(0x7F800000u);
			return r;
		}
	}
	float pdf = diffuse_weight * (wi_t.z / PI) + specular_weight * ggx_vndf_pdf(wo_t, wi_t, m.roughness);
	r.wi = wi;
	r.throughput = evaluate_brdf(wo, wi, n, m, F_ab) / pdf;
	r.pdf = pdf;
	return r;
}

// --- pathtracer -------------------------------------------------------------------

void main() {
	uvec2 id = gl_GlobalInvocationID.xy;
	if (any(greaterThanEqual(id, uvec2(view.viewport.zw)))) {
		return;
	}
	ivec2 px = ivec2(id);
	vec4 old_color = view.params.z > 0.5 ? vec4(0.0) : imageLoad(accumulation_texture, px);

	uint pixel_index = id.x + id.y * uint(view.viewport.z);
	uint frame_index = uint(old_color.a) * 5782582u;
	uint rng = pixel_index + frame_index;

	vec2 pixel_center = vec2(id) + 0.5;
	vec2 jitter = rand_vec2f(rng) - 0.5;
	vec2 pixel_uv = (pixel_center + jitter) / view.viewport.zw;
	vec2 pixel_ndc = (pixel_uv * 2.0) - 1.0;
	vec4 primary_target = view.world_from_clip * vec4(pixel_ndc.x, -pixel_ndc.y, 1.0, 1.0);
	vec3 ray_origin = view.world_position.xyz;
	vec3 ray_direction = normalize((primary_target.xyz / primary_target.w) - ray_origin);
	float ray_t_min = 0.0;

	vec3 radiance = vec3(0.0);
	vec3 throughput = vec3(1.0);
	float p_bounce = 0.0;
	for (int bounce = 0; bounce < 64; bounce++) {
		RayHit ray = trace_ray(ray_origin, ray_direction, ray_t_min, RAY_T_MAX, false);
		if (!ray.hit) {
			break; // no environment map light (see the header)
		}
		ResolvedRayHitFull hit = resolve_ray_hit_full(ray);
		vec3 wo = -ray_direction;
		float NdotV = max(dot(hit.world_normal, wo), 0.0001);
		vec2 F_ab = F_AB(hit.material.perceptual_roughness, NdotV);

		float mis_weight = 1.0;
		if (p_bounce != 0.0) {
			mis_weight = power_heuristic(p_bounce, random_emissive_light_pdf(hit, ray.t, NdotV));
		}
		if (dot(hit.world_normal, wo) > 0.0) {
			radiance += mis_weight * throughput * hit.material.emissive;
		}

		bool perfectly_specular = hit.material.roughness <= MIRROR_ROUGHNESS_THRESHOLD && hit.material.metallic > 0.9999;
		if (!perfectly_specular && view.params.y > 0.0) {
			LightContribution direct = sample_random_light(hit.world_position, hit.world_normal, rng);
			mis_weight = 1.0;
			if (direct.brdf_rays_can_hit) {
				float pdf_of_bounce = brdf_pdf(wo, direct.wi, hit.world_normal, hit.material, F_ab);
				mis_weight = power_heuristic(1.0 / direct.inverse_solid_angle_pdf, pdf_of_bounce);
			}
			vec3 brdf = evaluate_brdf(wo, direct.wi, hit.world_normal, hit.material, F_ab);
			radiance += mis_weight * throughput * direct.radiance * direct.inverse_pdf * brdf;
		}

		BrdfSample next = evaluate_and_sample_brdf(wo, hit.world_normal, hit.material, F_ab, rng);
		if (next.pdf == 0.0) {
			break;
		}
		ray_direction = next.wi;
		ray_origin = hit.world_position + hit.geometric_world_normal * RAY_T_MIN;
		ray_t_min = RAY_T_MIN;
		p_bounce = next.pdf;
		throughput *= next.throughput;

		float rr = clamp(luminance(throughput), 0.0, 1.0);
		if (rand_f(rng) >= rr) {
			break;
		}
		throughput /= rr;
	}

	radiance *= view.params.x;
	vec3 new_color = mix(old_color.rgb, radiance, 1.0 / (old_color.a + 1.0));
	imageStore(accumulation_texture, px, vec4(new_color, old_color.a + 1.0));
	imageStore(view_output, px, vec4(new_color, 1.0));
}
