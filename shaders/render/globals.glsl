// Port of bevy_render/src/globals.wesl (Bevy 0.20.1) plus the `globals`
// binding (group 0, binding 11 in Bevy → uniform block slot 1). Mixed
// float / int members are allowed in a block of at most 16 members;
// `frame_count` is Bevy's u32, read with `uint(globals.frame_count)`.

layout(binding = 1) uniform Globals {
    // The time since startup in seconds. Wraps to 0 after 1 hour.
    float time;
    // The delta time since the previous frame in seconds.
    float delta_time;
    // Frame count since the start of the app (u32 bits, wraps).
    int frame_count;
} globals;
