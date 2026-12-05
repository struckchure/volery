// The transmittance LUT without compute (Volery, D15: GLES3, WebGL2, macOS
// GL 4.1): transmittance_lut's math (transmittance_lut_functions) as a
// fullscreen pass into the RGBA16F LUT, one fragment a texel.
@vs atmosphere_transmittance_lut_raster_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;
void main() { fullscreen_vertex_shader(); }
@end

@fs atmosphere_transmittance_lut_raster_fs
import pbr::atmosphere::transmittance_lut_functions::transmittance_lut_texel;

layout(location = 0) out vec4 frag_color;

void main() {
    frag_color = transmittance_lut_texel(ivec2(gl_FragCoord.xy));
}
@end
@program atmosphere_transmittance_lut_raster atmosphere_transmittance_lut_raster_vs atmosphere_transmittance_lut_raster_fs
