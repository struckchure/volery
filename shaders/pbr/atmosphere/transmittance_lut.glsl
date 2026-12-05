// Port of bevy_pbr/src/atmosphere/transmittance_lut.wesl (Bevy 0.20.1):
// the transmittance from each view height and zenith angle to the top of
// the atmosphere. Output in storage view 9. The math is in
// transmittance_lut_functions (shared with transmittance_lut_raster).
@cs atmosphere_transmittance_lut_cs
import pbr::atmosphere::params::AtmosphereParams;
import pbr::atmosphere::transmittance_lut_functions::transmittance_lut_texel;

layout(local_size_x = 16, local_size_y = 16, local_size_z = 1) in;
layout(binding = 9, rgba16f) uniform writeonly image2D transmittance_lut_out;

void main() {
    ivec2 idx = ivec2(gl_GlobalInvocationID.xy);
    vec2 size = atmosphere.lut_sizes.xy;
    if (idx.x >= int(size.x) || idx.y >= int(size.y)) return;
    imageStore(transmittance_lut_out, idx, transmittance_lut_texel(idx));
}
@end
@program atmosphere_transmittance_lut atmosphere_transmittance_lut_cs
