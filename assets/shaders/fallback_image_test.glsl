// Volery port of Bevy's assets/shaders/fallback_image_test.wesl, used by
// examples/shader/fallback_image.v: one texture and sampler of every
// dimension, bound to `FallbackImage` because the material's handles are
// none. sokol has no 1D textures and no cube arrays (D14), so the 1D
// texture is a 2D image of height 1 and the cube array a 2D array.
//
// Material texture n is in view slot 20 + n and sampler n in sampler slot
// 6 + n (shader/slots.v). Bevy's fragment stage has no body; here it
// samples every texture, so shader reflection keeps the bindings (and
// sokol validates their types), then discards, so the cube still draws
// nothing.

@vs vs
import pbr::render::mesh_vertex::mesh_vertex;

void main() {
    mesh_vertex();
}
@end

@fs fs
import pbr::render::forward_io::VertexOutput;

layout(binding = 20) uniform texture2D test_texture_1d;
layout(binding = 6) uniform sampler test_texture_1d_sampler;

layout(binding = 21) uniform texture2D test_texture_2d;
layout(binding = 7) uniform sampler test_texture_2d_sampler;

layout(binding = 22) uniform texture2DArray test_texture_2d_array;
layout(binding = 8) uniform sampler test_texture_2d_array_sampler;

layout(binding = 23) uniform textureCube test_texture_cube;
layout(binding = 9) uniform sampler test_texture_cube_sampler;

layout(binding = 24) uniform texture2DArray test_texture_cube_array;
layout(binding = 10) uniform sampler test_texture_cube_array_sampler;

layout(binding = 25) uniform texture3D test_texture_3d;
layout(binding = 11) uniform sampler test_texture_3d_sampler;

layout(location = 0) out vec4 frag_color;

void main() {
    vec4 s = texture(sampler2D(test_texture_1d, test_texture_1d_sampler), vec2(mesh.uv.x, 0.5));
    s += texture(sampler2D(test_texture_2d, test_texture_2d_sampler), mesh.uv);
    s += texture(sampler2DArray(test_texture_2d_array, test_texture_2d_array_sampler), vec3(mesh.uv, 0.0));
    s += texture(samplerCube(test_texture_cube, test_texture_cube_sampler), mesh.world_normal);
    s += texture(sampler2DArray(test_texture_cube_array, test_texture_cube_array_sampler), vec3(mesh.uv, 0.0));
    s += texture(sampler3D(test_texture_3d, test_texture_3d_sampler), vec3(mesh.uv, 0.5));
    // Fallback images are white or zero, never negative: always discards.
    if (s.a >= 0.0) {
        discard;
    }
    frag_color = s;
}
@end

@program fallback_image_test vs fs
