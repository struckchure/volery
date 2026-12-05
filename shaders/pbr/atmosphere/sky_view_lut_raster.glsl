// The sky-view LUT without compute (Volery, D15: GLES3, WebGL2, macOS GL
// 4.1): sky_view_lut's math (view_lut_functions) as a fullscreen pass, one
// fragment a texel.
@vs atmosphere_sky_view_lut_raster_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;
void main() { fullscreen_vertex_shader(); }
@end

@fs atmosphere_sky_view_lut_raster_fs
import pbr::atmosphere::view_lut_functions::sky_view_lut_texel;

layout(location = 0) out vec4 frag_color;

void main() {
    frag_color = sky_view_lut_texel(ivec2(gl_FragCoord.xy));
}
@end
@program atmosphere_sky_view_lut_raster atmosphere_sky_view_lut_raster_vs atmosphere_sky_view_lut_raster_fs
