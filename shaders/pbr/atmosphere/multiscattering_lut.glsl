// Port of bevy_pbr/src/atmosphere/multiscattering_lut.wesl (Bevy 0.20.1):
// Hillaire's multiple-scattering transfer, 64 directions per texel summed
// in workgroup memory (one workgroup a texel). Output in storage view 9.
// The per-direction math is in multiscattering_lut_functions (shared with
// multiscattering_lut_raster).
@cs atmosphere_multiscattering_lut_cs
import pbr::atmosphere::params::AtmosphereParams;
import pbr::atmosphere::multiscattering_lut_functions::{multiscattering_direction, multiscattering_psi};

layout(local_size_x = 1, local_size_y = 1, local_size_z = 64) in;
layout(binding = 9, rgba16f) uniform writeonly image2D multiscattering_lut_out;

shared vec3 multi_scat_shared_mem[64];
shared vec3 l_shared_mem[64];

void main() {
    uvec3 global_id = gl_GlobalInvocationID;
    vec3 f_ms, l_2;
    multiscattering_direction(ivec2(global_id.xy), global_id.z, f_ms, l_2);
    multi_scat_shared_mem[global_id.z] = f_ms;
    l_shared_mem[global_id.z] = l_2;
    barrier();
    for (uint step_size = 32u; step_size > 0u; step_size >>= 1u) {
        if (global_id.z < step_size) {
            multi_scat_shared_mem[global_id.z] += multi_scat_shared_mem[global_id.z + step_size];
            l_shared_mem[global_id.z] += l_shared_mem[global_id.z + step_size];
        }
        barrier();
    }
    if (global_id.z > 0u) return;
    vec3 psi_ms = multiscattering_psi(multi_scat_shared_mem[0], l_shared_mem[0]);
    imageStore(multiscattering_lut_out, ivec2(global_id.xy), vec4(psi_ms, 1.0));
}
@end
@program atmosphere_multiscattering_lut atmosphere_multiscattering_lut_cs
