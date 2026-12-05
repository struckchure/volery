// The aerial-view LUT without compute (Volery, D15: GLES3, WebGL2, macOS
// GL 4.1): aerial_view_lut's march (view_lut_functions) as a fullscreen
// pass over the same 2D atlas of slices (slice i in rows i*h .. (i+1)*h),
// one fragment a texel. A fragment marches from the camera through its own
// slice, so the result is the compute program's value for that slice.
@vs atmosphere_aerial_view_lut_raster_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;
void main() { fullscreen_vertex_shader(); }
@end

@fs atmosphere_aerial_view_lut_raster_fs
import pbr::atmosphere::params::{AtmosphereParams, uv_to_ray_direction, get_view_position};
import pbr::atmosphere::view_lut_functions::{aerial_view_march_slice, aerial_view_slice_value};

layout(location = 0) out vec4 frag_color;

void main() {
    ivec2 texel = ivec2(gl_FragCoord.xy);
    vec2 size = atmosphere.view_lut_sizes.zw;
    int h = int(size.y);
    uint slice = uint(texel.y / h);
    ivec2 idx = ivec2(texel.x, texel.y - int(slice) * h);
    vec2 uv = (vec2(idx) + 0.5) / size;
    vec3 ray_dir = uv_to_ray_direction(uv);
    vec3 world_pos = get_view_position();
    float prev_t = 0.0;
    vec3 total_inscattering = vec3(0.0);
    vec3 throughput = vec3(1.0);
    for (uint slice_i = 0u; slice_i <= slice; slice_i++) {
        aerial_view_march_slice(world_pos, ray_dir, slice_i, prev_t, total_inscattering, throughput);
    }
    frag_color = aerial_view_slice_value(total_inscattering);
}
@end
@program atmosphere_aerial_view_lut_raster atmosphere_aerial_view_lut_raster_vs atmosphere_aerial_view_lut_raster_fs
