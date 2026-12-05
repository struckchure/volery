// The atmosphere environment cube without compute (Volery, D15: GLES3,
// WebGL2, macOS GL 4.1): environment's math (environment_functions) as a
// fullscreen pass into one face layer of one mip of the RGBA16F cube, one
// fragment a texel.
@vs atmosphere_environment_raster_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;
void main() { fullscreen_vertex_shader(); }
@end

@fs atmosphere_environment_raster_fs
import pbr::atmosphere::params::AtmosphereParams;
import pbr::atmosphere::environment_functions::{AtmosphereEnvironmentFace, environment_texel};

layout(location = 0) out vec4 frag_color;

void main() {
    frag_color = environment_texel(ivec2(gl_FragCoord.xy));
}
@end
@program atmosphere_environment_raster atmosphere_environment_raster_vs atmosphere_environment_raster_fs
