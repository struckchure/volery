// Scene-linear fullscreen skybox; exposure once, tone only in camera driver.
// Dedicated UB0 VS; no shared View block / fragment View clone.
@vs skybox_vs
import environment::cube::environment_rotate;
layout(binding = 0) uniform SkyboxParams {
    mat4 inverse_clip;
    vec4 rotation;
    vec4 options;
} skybox;
layout(location = 0) out vec3 map_direction;
layout(location = 1) out float brightness;
void main() {
    vec2 p = vec2(float((gl_VertexIndex<<1)&2),float(gl_VertexIndex&2))*2.0-1.0;
    // Composer applies the GL [-1,1] remap once after this main function.
    gl_Position = vec4(p,0.0,1.0);
    vec4 far_world = skybox.inverse_clip*vec4(p,0.001,1.0);
    vec4 near_world = skybox.inverse_clip*vec4(p,1.0,1.0);
    // Two unprojected points also work for infinite/orthographic projections.
    vec3 d = far_world.xyz/far_world.w-near_world.xyz/near_world.w;
    map_direction = environment_rotate(d,skybox.rotation);
    brightness = skybox.options.x;
}
@end

@fs skybox_fs
import environment::cube::environment_cube_address;
layout(binding = 2) uniform texture2DArray environment_texture;
layout(binding = 2) uniform sampler environment_sampler;
layout(location = 0) in vec3 map_direction;
layout(location = 1) in float brightness;
layout(location = 0) out vec4 frag_color;
void main() {
    vec3 address = environment_cube_address(map_direction);
    address.z += 6.0;
    frag_color = vec4(textureLod(sampler2DArray(environment_texture,environment_sampler),address,0.0).rgb*brightness,1.0);
}
@end
@program skybox skybox_vs skybox_fs
