// Sampling algorithms ported from the preserved tested shader. No shader root,
// material ownership or graphics resources are created by this function module.
import pbr::render::standard_material_bindings::StandardMaterialParams;
import pbr::render::forward_io::VertexOutput;
import pbr::render::mesh_view_bindings::view_nearest_sampler;

vec2 material_uv_shift;
// material_mesh_uv_offset moves the mesh's first uv set (the forward decal's
// parallax, `pbr_input_from_standard_material`).
vec2 material_mesh_uv_offset;

vec2 material_raw_uv(int slot) {
    vec2 uv0 = vec2(0.0), uv1 = vec2(0.0);
@if(VERTEX_UVS_A)
    uv0 = mesh.uv + material_mesh_uv_offset;
@if(VERTEX_UVS_B)
    uv1 = mesh.uv_b;
    vec3 uv = vec3(standard_material.uv_rows[slot*2].w>0.5 ? uv1 : uv0,1.0);
    return vec2(dot(standard_material.uv_rows[slot*2].xyz,uv),
        dot(standard_material.uv_rows[slot*2+1].xyz,uv));
}

vec2 material_uv(int slot) {
    vec2 delta = slot==7 ? vec2(0.0) : material_uv_shift;
    return material_raw_uv(slot)+vec2(dot(standard_material.uv_rows[slot*2].xy,delta),
        dot(standard_material.uv_rows[slot*2+1].xy,delta));
}

ivec2 material_extension_size(int slot) {
@if(PBR_ANISOTROPY_TEXTURE_SUPPORTED)
    if (slot==0) return textureSize(sampler2D(anisotropy_tex,view_nearest_sampler),0);
@if(PBR_MULTI_LAYER_MATERIAL_TEXTURES_SUPPORTED) {
    if (slot==1) return textureSize(sampler2D(clearcoat_tex,view_nearest_sampler),0);
    if (slot==2) return textureSize(sampler2D(clearcoat_roughness_tex,view_nearest_sampler),0);
    if (slot==3) return textureSize(sampler2D(clearcoat_normal_tex,view_nearest_sampler),0);
}
@if(PBR_SPECULAR_TEXTURES_SUPPORTED)
    if (slot==4) return textureSize(sampler2D(specular_color_tex,view_nearest_sampler),0);
    return ivec2(1);
}

int material_address(int coordinate, int size, float mode) {
    if (mode<0.5) return clamp(coordinate,0,size-1);
    if (mode<1.5) return ((coordinate%size)+size)%size;
    int period = size*2;
    int p = ((coordinate%period)+period)%period;
    return p<size ? p : period-1-p;
}

vec4 material_extension_fetch(int slot, ivec2 coordinate) {
    ivec2 size = material_extension_size(slot);
    vec4 state = standard_material.extra_samplers[slot];
    ivec2 p = ivec2(material_address(coordinate.x,size.x,state.x),
        material_address(coordinate.y,size.y,state.y));
@if(PBR_ANISOTROPY_TEXTURE_SUPPORTED)
    if (slot==0) return texelFetch(sampler2D(anisotropy_tex,view_nearest_sampler),p,0);
@if(PBR_MULTI_LAYER_MATERIAL_TEXTURES_SUPPORTED) {
    if (slot==1) return texelFetch(sampler2D(clearcoat_tex,view_nearest_sampler),p,0);
    if (slot==2) return texelFetch(sampler2D(clearcoat_roughness_tex,view_nearest_sampler),p,0);
    if (slot==3) return texelFetch(sampler2D(clearcoat_normal_tex,view_nearest_sampler),p,0);
}
@if(PBR_SPECULAR_TEXTURES_SUPPORTED)
    if (slot==4) return texelFetch(sampler2D(specular_color_tex,view_nearest_sampler),p,0);
    return vec4(0.0);
}

vec4 material_extension_sample(int slot, vec2 uv) {
    vec2 size = vec2(material_extension_size(slot));
    vec2 pixel_uv = uv*size;
    vec2 dx = dFdx(pixel_uv), dy = dFdy(pixel_uv);
    bool minifying = max(dot(dx,dx),dot(dy,dy))>1.0;
    bool linear_filter = (minifying ? standard_material.extra_samplers[slot].z :
        standard_material.extra_samplers[slot].w)>0.5;
    if (!linear_filter) return material_extension_fetch(slot,ivec2(floor(pixel_uv)));
    vec2 p = pixel_uv-0.5;
    ivec2 cell = ivec2(floor(p));
    vec2 f = fract(p);
    return mix(mix(material_extension_fetch(slot,cell),material_extension_fetch(slot,cell+ivec2(1,0)),f.x),
        mix(material_extension_fetch(slot,cell+ivec2(0,1)),material_extension_fetch(slot,cell+ivec2(1,1)),f.x),f.y);
}

vec2 material_parallax_uv(vec2 original_uv, vec3 Vt) {
    vec4 parallax = standard_material.parallax;
    if (parallax.y<1.0) return original_uv;
    float steepness = max(abs(Vt.z),0.0001);
    float layers = mix(parallax.y,1.0,min(steepness,1.0));
    float layer_depth = 1.0/layers;
    vec2 delta = parallax.x*layer_depth*Vt.xy*vec2(1.0,-1.0)/steepness;
    vec2 uv = original_uv;
    float current = 0.0;
    float sampled = textureLod(sampler2D(depth_tex,depth_smp),uv,0.0).r;
    for (int i=0;i<=int(layers) && sampled>current;i++) {
        current += layer_depth;
        uv += delta;
        sampled = textureLod(sampler2D(depth_tex,depth_smp),uv,0.0).r;
    }
    if (parallax.w>0.5) {
        delta *= 0.5;
        float delta_depth = layer_depth*0.5;
        uv -= delta;
        current -= delta_depth;
        for (int i=0;i<int(parallax.z);i++) {
            sampled = textureLod(sampler2D(depth_tex,depth_smp),uv,0.0).r;
            delta *= 0.5;
            delta_depth *= 0.5;
            if (sampled>current) { uv+=delta; current+=delta_depth; }
            else { uv-=delta; current-=delta_depth; }
        }
    } else {
        vec2 previous = uv-delta;
        float next_depth = sampled-current;
        float previous_depth = textureLod(sampler2D(depth_tex,depth_smp),previous,0.0).r-current+layer_depth;
        float denominator = next_depth-previous_depth;
        float weight = abs(denominator)>0.0000001 ? next_depth/denominator : 0.0;
        uv = mix(uv,previous,weight);
    }
    return uv;
}

vec3 material_lightmap_linear(vec2 uv) {
    ivec2 size = textureSize(sampler2D(lightmap_tex,view_nearest_sampler),0);
    vec2 p = uv*vec2(size)-0.5;
    ivec2 cell = ivec2(floor(p));
    vec2 f = fract(p);
    vec3 a = texelFetch(sampler2D(lightmap_tex,view_nearest_sampler),clamp(cell,ivec2(0),size-1),0).rgb;
    vec3 b = texelFetch(sampler2D(lightmap_tex,view_nearest_sampler),clamp(cell+ivec2(1,0),ivec2(0),size-1),0).rgb;
    vec3 c = texelFetch(sampler2D(lightmap_tex,view_nearest_sampler),clamp(cell+ivec2(0,1),ivec2(0),size-1),0).rgb;
    vec3 d = texelFetch(sampler2D(lightmap_tex,view_nearest_sampler),clamp(cell+ivec2(1,1),ivec2(0),size-1),0).rgb;
    return mix(mix(a,b,f.x),mix(c,d,f.x),f.y);
}

float material_cubic_g0(float a) {
    float w0 = (a*(a*(-a+3.0)-3.0)+1.0)/6.0;
    float w1 = (a*a*(3.0*a-6.0)+4.0)/6.0;
    return w0+w1;
}

vec3 material_lightmap_sample(vec2 uv) {
    if (standard_material.lightmap_info.y<0.5)
        return material_lightmap_linear(uv)*standard_material.lightmap_info.x;
    vec2 size = vec2(textureSize(sampler2D(lightmap_tex,view_nearest_sampler),0));
    vec2 p = uv*size+0.5;
    vec2 i = floor(p), f = fract(p);
    vec2 g0 = vec2(material_cubic_g0(f.x),material_cubic_g0(f.y)), g1 = vec2(1.0)-g0;
    vec2 h0 = -0.2-f*(0.24*f-0.44), h1 = 1.0+f*(0.24*f-0.04);
    vec3 c = g0.y*(g0.x*material_lightmap_linear((i+vec2(h0.x,h0.y)-0.5)/size)+
        g1.x*material_lightmap_linear((i+vec2(h1.x,h0.y)-0.5)/size))+
        g1.y*(g0.x*material_lightmap_linear((i+vec2(h0.x,h1.y)-0.5)/size)+
        g1.x*material_lightmap_linear((i+vec2(h1.x,h1.y)-0.5)/size));
    return c*standard_material.lightmap_info.x;
}
