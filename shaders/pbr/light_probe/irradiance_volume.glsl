// Port of bevy_pbr/src/light_probe/irradiance_volume.wesl (Bevy 0.20.1):
// diffuse light from the irradiance volumes containing a fragment, each
// voxel an ambient cube (Valve's basis, "Shading in Valve's Source Engine",
// slide 28), blended by the volumes' falloff weights.
//
// Volery: the volumes' voxels share one 3D atlas (view 11, the environment's
// linear-clamp sampler 2), side by side along X; each record (eight texels
// from texel 512 of the light texture's last row) holds the volume's
// light_from_world, falloff, intensity, atlas column and voxel grid. The
// count is block 6's environment_map_info.w / 16.
import pbr::render::physical_lighting_bindings::PhysicalLightingParams;
import pbr::render::environment::environment_sampler;
layout(binding = 11) uniform texture3D irradiance_volume;

vec3 irradiance_volume_light(vec3 world_position, vec3 N) {
    int count = int(physical_lighting.environment_map_info.w+0.5)/16;
    if (count==0) return vec3(0.0);
    int row = textureSize(sampler2D(physical_light_texture,view_nearest_sampler),0).y-1;
    vec3 atlas_resolution = vec3(textureSize(sampler3D(irradiance_volume,environment_sampler),0));
    float total_weight = 0.0;
    vec3 total_irradiance = vec3(0.0);
    for (int i=0;i<count;i++) {
        int t = 512+i*8;
        vec4 r0 = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2(t,row),0);
        vec4 r1 = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2(t+1,row),0);
        vec4 r2 = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2(t+2,row),0);
        vec4 falloff_intensity = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2(t+3,row),0);
        vec4 place = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2(t+4,row),0);
        mat4 light_from_world = transpose(mat4(r0,r1,r2,vec4(0.0,0.0,0.0,1.0)));
        vec3 unit_pos = (light_from_world*vec4(world_position,1.0)).xyz;
        // Bevy's light probe weight.
        vec3 falloff = max(falloff_intensity.xyz,vec3(0.0001));
        vec3 axis_weights = clamp((1.0-2.0*abs(unit_pos))/(2.0*falloff),0.0,1.0);
        float weight = min(min(axis_weights.x,axis_weights.y),axis_weights.z);
        if (weight==0.0) continue;
        vec3 resolution = place.yzw;
        // Clamp to the volume's edge voxels to avoid bleeding.
        vec3 stp = clamp((unit_pos+0.5)*resolution,vec3(0.5),resolution-vec3(0.5));
        vec3 base = vec3(place.x+stp.x,stp.y,stp.z);
        // The bottom half of each slab is the negative face.
        vec3 neg_offset = mix(vec3(0.0),vec3(resolution.y),lessThan(N,vec3(0.0)));
        vec3 rgb_x = textureLod(sampler3D(irradiance_volume,environment_sampler),(base+vec3(0.0,neg_offset.x,0.0))/atlas_resolution,0.0).rgb;
        vec3 rgb_y = textureLod(sampler3D(irradiance_volume,environment_sampler),(base+vec3(0.0,neg_offset.y,resolution.z))/atlas_resolution,0.0).rgb;
        vec3 rgb_z = textureLod(sampler3D(irradiance_volume,environment_sampler),(base+vec3(0.0,neg_offset.z,2.0*resolution.z))/atlas_resolution,0.0).rgb;
        vec3 NN = N*N;
        total_irradiance += (rgb_x*NN.x+rgb_y*NN.y+rgb_z*NN.z)*falloff_intensity.w*weight;
        total_weight += weight;
    }
    if (total_weight!=0.0) total_irradiance /= total_weight;
    return total_irradiance;
}
