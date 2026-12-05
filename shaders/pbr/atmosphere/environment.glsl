// Port of bevy_pbr/src/atmosphere/environment.wesl (Bevy 0.20.1): the sky
// from the sky-view LUT rendered into one face of one mip of an
// environment cube (`AtmosphereEnvironmentMapLight`), which the generated
// environment filters then turn into diffuse and specular light. Bevy
// writes mip 0 and downsamples; sokol cannot sample and store one image in
// a dispatch, so Volery renders every mip from the LUT (the sky is smooth).
// One dispatch per face and mip (storage view 9 holds one array slice); the
// face and size are in block 4. The math is in environment_functions
// (shared with environment_raster).
@cs atmosphere_environment_cs
import pbr::atmosphere::params::AtmosphereParams;
import pbr::atmosphere::environment_functions::{AtmosphereEnvironmentFace, environment_face_size, environment_texel};

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(binding = 9, rgba16f) uniform writeonly image2DArray environment_out;

void main() {
    int size = environment_face_size();
    ivec2 id = ivec2(gl_GlobalInvocationID.xy);
    if (id.x >= size || id.y >= size) return;
    imageStore(environment_out, ivec3(id, 0), environment_texel(id));
}
@end
@program atmosphere_environment atmosphere_environment_cs
