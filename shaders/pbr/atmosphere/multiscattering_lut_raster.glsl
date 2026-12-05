// The multiscattering LUT without compute (Volery, D15: GLES3, WebGL2,
// macOS GL 4.1): multiscattering_lut's math
// (multiscattering_lut_functions) as a fullscreen pass, one fragment a
// texel sampling all 64 directions and summing them in the compute
// program's pairwise order (its workgroup reduction).
@vs atmosphere_multiscattering_lut_raster_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;
void main() { fullscreen_vertex_shader(); }
@end

@fs atmosphere_multiscattering_lut_raster_fs
import pbr::atmosphere::multiscattering_lut_functions::{multiscattering_direction, multiscattering_psi};

layout(location = 0) out vec4 frag_color;

void main() {
    ivec2 idx = ivec2(gl_FragCoord.xy);
    vec3 f_ms[64];
    vec3 l_2[64];
    for (uint i = 0u; i < 64u; i++) {
        multiscattering_direction(idx, i, f_ms[i], l_2[i]);
    }
    for (uint step_size = 32u; step_size > 0u; step_size >>= 1u) {
        for (uint i = 0u; i < step_size; i++) {
            f_ms[i] += f_ms[i + step_size];
            l_2[i] += l_2[i + step_size];
        }
    }
    frag_color = vec4(multiscattering_psi(f_ms[0], l_2[0]), 1.0);
}
@end
@program atmosphere_multiscattering_lut_raster atmosphere_multiscattering_lut_raster_vs atmosphere_multiscattering_lut_raster_fs
