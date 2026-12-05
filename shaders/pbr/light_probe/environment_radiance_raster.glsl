// The generated specular map without compute (Volery, D15: GLES3, WebGL2,
// macOS GL 4.1): environment_radiance's math (environment_filter_texels)
// as a fullscreen pass into one face layer of one mip of the RGBA16F map,
// one fragment a texel.
@vs light_probe_radiance_raster_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;
void main() { fullscreen_vertex_shader(); }
@end

@fs light_probe_radiance_raster_fs
import pbr::light_probe::environment_filter_texels::{FilteringConstants, radiance_texel};

layout(location = 0) out vec4 frag_color;

void main() {
    frag_color = radiance_texel(ivec2(gl_FragCoord.xy));
}
@end
@program light_probe_radiance_raster light_probe_radiance_raster_vs light_probe_radiance_raster_fs
