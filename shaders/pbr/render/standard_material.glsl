// Scene-linear full StandardMaterial. Canonical post owns tonemapping.
// Twelve material images + light/shadow/environment + per-entity lightmap =16.
@vs standard_material_vs
import pbr::render::mesh_vertex::mesh_vertex;
import pbr::render::mesh_bindings::{get_mesh, mesh_instance_index};
layout(location = 8) flat out uint standard_mesh_flags;
void main() {
    mesh_vertex();
    standard_mesh_flags = get_mesh(mesh_instance_index()).flags;
}
@end

@fs standard_material_fs
@image_sample_type physical_light_texture unfilterable_float
@sampler_type physical_light_sampler nonfiltering
@image_sample_type lightmap_tex unfilterable_float
@sampler_type lightmap_smp nonfiltering
@image_sample_type anisotropy_tex unfilterable_float
@image_sample_type clearcoat_tex unfilterable_float
@image_sample_type clearcoat_roughness_tex unfilterable_float
@image_sample_type clearcoat_normal_tex unfilterable_float
@image_sample_type specular_color_tex unfilterable_float
import pbr::render::forward_io::VertexOutput;
import render::view::View;
import pbr::render::mesh_types::MESH_FLAGS_SHADOW_RECEIVER_BIT;
import pbr::render::physical_lighting_bindings::PhysicalLightingParams;
import pbr::render::standard_material_functions;
import pbr::render::material_brdf::material_direct_brdf;
import pbr::render::lighting_functions::{lighting_f_ab, lighting_pow5, lighting_cluster_texel, lighting_mask_contains};
import pbr::render::shadow_sampling::shadow_visibility;
import pbr::render::environment::{environment_lighting_full, environment_apply_fog};
layout(location = 8) flat in uint standard_mesh_flags;
layout(location = 0) out vec4 frag_color;

void main() {
    material_uv_shift = vec2(0.0);
    vec3 raw_n = vec3(0.0,0.0,1.0);
    vec4 tangent = vec4(1.0,0.0,0.0,1.0);
@if(VERTEX_NORMALS)
    raw_n = mesh.world_normal;
@if(VERTEX_TANGENTS)
    tangent = mesh.world_tangent;
    vec3 geometric_n = normalize(raw_n);
    vec3 raw_t = tangent.xyz, raw_b = tangent.w*cross(raw_n,raw_t);
    float face_sign = standard_material.normal_occlusion.w>0.5 && !gl_FrontFacing ? -1.0 : 1.0;
    vec3 coat_n = geometric_n*face_sign;
    vec3 position = mesh.world_position.xyz;
    vec3 v = abs(view.clip_from_view[3][3]-1.0)<0.0001 ?
        normalize(view.world_from_view[2].xyz) : normalize(view.world_position-position);
    if (standard_material.uv_rows[13].w>0.5) {
        vec3 Vt = -vec3(dot(v,raw_t),dot(v,raw_b),dot(v,raw_n));
        vec2 original = material_raw_uv(6);
        vec2 offset = material_parallax_uv(original,Vt)-original;
        mat2 transform = mat2(standard_material.uv_rows[12].x,standard_material.uv_rows[13].x,
            standard_material.uv_rows[12].y,standard_material.uv_rows[13].y);
        if (abs(determinant(transform))>0.0000001) material_uv_shift = inverse(transform)*offset;
    }
    vec4 color = standard_material.base_color*texture(sampler2D(base_tex,base_smp),material_uv(0));
@if(VERTEX_COLORS)
    color *= mesh.color;
    int mode = int(standard_material.alpha.y);
    bool mask = mode==1 || (mode==6 && standard_material.surface.w<1.5);
    if (mask && color.a<standard_material.alpha.x) discard;
    if (mode==0 || mask) color.a = 1.0;
    if (mode==6 && standard_material.surface.w>1.5)
        color.a = clamp((color.a-standard_material.alpha.x)/max(fwidth(color.a),0.0001)+0.5,0.0,1.0);
    if (standard_material.alpha.z<0.5) {
        vec3 n = coat_n;
        if (standard_material.uv_rows[7].w>0.5) {
            vec3 mapped = texture(sampler2D(normal_tex,normal_smp),material_uv(3)).xyz*2.0-1.0;
            mapped.xy *= vec2(standard_material.normal_occlusion.x,
                standard_material.normal_occlusion.x*standard_material.normal_occlusion.y);
            mapped *= face_sign;
            n = normalize(raw_t*mapped.x+raw_b*mapped.y+raw_n*mapped.z);
        }
        float anisotropy = standard_material.extensions.x;
        float coat_strength = standard_material.extensions.z;
        float coat_pr = standard_material.extensions.w;
        vec2 aniso_direction = vec2(cos(standard_material.extensions.y),sin(standard_material.extensions.y));
        if (standard_material.uv_rows[17].w>0.5) {
            vec3 texel = material_extension_sample(0,material_uv(8)).rgb;
            vec2 direction = texel.rg*2.0-1.0;
            direction = dot(direction,direction)>0.0000001 ? normalize(direction) : vec2(1.0,0.0);
            aniso_direction = mat2(aniso_direction,aniso_direction.yx*vec2(-1.0,1.0))*direction;
            anisotropy = clamp(anisotropy*texel.b,0.0,1.0);
        }
        if (standard_material.uv_rows[19].w>0.5) coat_strength = clamp(coat_strength*material_extension_sample(1,material_uv(9)).r,0.0,1.0);
        if (standard_material.uv_rows[21].w>0.5) coat_pr *= material_extension_sample(2,material_uv(10)).g;
        if (standard_material.uv_rows[23].w>0.5) {
            vec3 mapped = material_extension_sample(3,material_uv(11)).xyz*2.0-1.0;
            mapped.xy *= vec2(standard_material.extension_flags.x,
                standard_material.extension_flags.x*standard_material.normal_occlusion.y);
            mapped *= face_sign;
            coat_n = normalize(raw_t*mapped.x+raw_b*mapped.y+raw_n*mapped.z);
        }
        vec3 aniso_t = normalize(raw_t*aniso_direction.x+raw_b*aniso_direction.y);
        vec3 aniso_b = normalize(cross(raw_n,aniso_t));
        vec4 mr = texture(sampler2D(metal_tex,metal_smp),material_uv(2));
        float pr = clamp(standard_material.surface.x*mr.g,0.089,1.0);
        float metallic = clamp(standard_material.surface.y*mr.b,0.0,1.0);
        vec3 diffuse = color.rgb*(1.0-metallic);
        vec3 reflectance = standard_material.surface.z*standard_material.specular.rgb;
        float specular_alpha = standard_material.uv_rows[11].w>0.5 ?
            texture(sampler2D(specular_tex,specular_smp),material_uv(5)).a : 1.0;
        vec3 specular_color = standard_material.uv_rows[25].w>0.5 ?
            material_extension_sample(4,material_uv(12)).rgb : vec3(1.0);
        if (standard_material.specular.w<0.5) {
            if (standard_material.uv_rows[11].w>0.5) reflectance *= specular_alpha*0.5;
            reflectance *= specular_color;
        }
        vec3 dielectric_f0 = 0.16*reflectance*reflectance;
        if (standard_material.specular.w>0.5) dielectric_f0 *= specular_alpha*specular_color;
        vec3 f0 = mix(dielectric_f0,color.rgb,metallic);
        float nv = max(dot(n,v),0.0001);
        vec2 da = lighting_f_ab(1.0,nv), sa = lighting_f_ab(pr,nv);
        float ao = mix(1.0,texture(sampler2D(occlusion_tex,occlusion_smp),material_uv(4)).r,
            standard_material.normal_occlusion.z);
        vec3 radiance = ((diffuse*da.x+da.y)+(f0*sa.x+sa.y)*clamp(dot(f0,vec3(16.5)),0.0,1.0))*physical_lighting.ambient_count.rgb*ao;
        bool lightmapped = standard_material.lightmap_info.w>0.5;
        if (lightmapped) {
            if (physical_lighting.reserved.x<0.5) radiance = vec3(0.0);
            radiance += material_lightmap_sample(material_uv(7))*diffuse;
        }
        float view_depth = -(view.view_from_world*vec4(position,1.0)).z;
        int count = clamp(int(physical_lighting.ambient_count.w),0,256);
        for (int i=0;i<count;i++) {
            vec4 p = texelFetch(sampler2D(physical_light_texture,physical_light_sampler),ivec2(i*4,0),0);
            if (p.w>0.5 && physical_lighting.grid.w>0.5) {
                ivec2 coord = lighting_cluster_texel(i,count,position,view.clip_from_world,view.view_from_world,physical_lighting.grid,physical_lighting.depth);
                if (coord.x<0 || coord.y<1 || coord.y>=textureSize(sampler2D(physical_light_texture,physical_light_sampler),0).y) continue;
                if (!lighting_mask_contains(texelFetch(sampler2D(physical_light_texture,physical_light_sampler),coord,0),i,count)) continue;
            }
            vec4 d = texelFetch(sampler2D(physical_light_texture,physical_light_sampler),ivec2(i*4+1,0),0);
            vec4 r = texelFetch(sampler2D(physical_light_texture,physical_light_sampler),ivec2(i*4+2,0),0);
            vec4 s = texelFetch(sampler2D(physical_light_texture,physical_light_sampler),ivec2(i*4+3,0),0);
            vec3 delta = p.xyz-position, l = d.xyz;
            float attenuation = 1.0;
            if (p.w>0.5) {
                float dist2 = max(dot(delta,delta),0.0001);
                l = delta*inversesqrt(dist2);
                float falloff = max(1.0-pow(dist2*d.w,2.0),0.0);
                attenuation = falloff*falloff/dist2;
                if (p.w>1.5) attenuation *= pow(clamp(dot(-l,d.xyz)*r.w+s.x,0.0,1.0),2.0);
            }
            float visibility = 1.0;
            if ((standard_mesh_flags&MESH_FLAGS_SHADOW_RECEIVER_BIT)!=0u)
                visibility = shadow_visibility(i,int(p.w),p.xyz,d.xyz,position,geometric_n,view_depth);
            radiance += material_direct_brdf(n,v,l,diffuse,f0,pr*pr,delta,p.w>0.5 ? s.w : 0.0,
                aniso_t,aniso_b,coat_n,anisotropy,coat_strength,coat_pr)*r.rgb*attenuation*visibility;
        }
        radiance += environment_lighting_full(n,v,color.rgb,metallic,pr,dielectric_f0,aniso_b,
            anisotropy,coat_n,coat_strength,coat_pr,ao,lightmapped);
        vec3 emission = standard_material.emissive.rgb*
            texture(sampler2D(emissive_tex,emissive_smp),material_uv(1)).rgb;
        if (coat_strength>0.0) emission *= 1.0-coat_strength*(0.04+0.96*lighting_pow5(1.0-max(dot(coat_n,v),0.0)));
        emission *= color.a;
        color.rgb = radiance*view.exposure+emission*mix(1.0,view.exposure,clamp(standard_material.emissive.a,0.0,1.0));
    }
    if (standard_material.extension_flags.y>0.5)
        color.rgb = environment_apply_fog(color.rgb,length(view.world_position-position),view.exposure);
    color.rgb = clamp(color.rgb,vec3(0.0),vec3(65504.0));
    if (mode==4 || mode==5) color.rgb *= color.a;
    if (mode==4) color.a = 0.0;
    frag_color = color;
}
@end
@program standard_material standard_material_vs standard_material_fs
