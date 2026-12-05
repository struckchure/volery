// Port of bevy_pbr/src/atmosphere/sky_view_lut.wesl (Bevy 0.20.1): the
// sky's inscattering seen from the view, by zenith and azimuth in
// atmosphere space. Output in storage view 9. The math is in
// view_lut_functions (shared with sky_view_lut_raster).
@cs atmosphere_sky_view_lut_cs
import pbr::atmosphere::params::AtmosphereParams;
import pbr::atmosphere::view_lut_functions::sky_view_lut_texel;

layout(local_size_x = 16, local_size_y = 16, local_size_z = 1) in;
layout(binding = 9, rgba16f) uniform writeonly image2D sky_view_lut_out;

void main() {
    ivec2 idx = ivec2(gl_GlobalInvocationID.xy);
    vec2 size = atmosphere.view_lut_sizes.xy;
    if (idx.x >= int(size.x) || idx.y >= int(size.y)) return;
    imageStore(sky_view_lut_out, idx, sky_view_lut_texel(idx));
}
@end
@program atmosphere_sky_view_lut atmosphere_sky_view_lut_cs
