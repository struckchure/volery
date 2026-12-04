// Port of the octahedral helpers of bevy_render/src/utils.wesl (Bevy 0.20.1):
// unit vectors to two [0, 1] coordinates and back (Cigolle et al. 2014).

// octahedral_encode maps a unit vector to [0, 1]^2.
vec2 octahedral_encode(vec3 v) {
    vec3 n = v / (abs(v.x) + abs(v.y) + abs(v.z));
    vec2 octahedral_wrap = (1.0 - abs(n.yx)) * vec2(n.x >= 0.0 ? 1.0 : -1.0, n.y >= 0.0 ? 1.0 : -1.0);
    vec2 n_xy = n.z >= 0.0 ? n.xy : octahedral_wrap;
    return n_xy * 0.5 + 0.5;
}

// octahedral_decode_signed decodes coordinates in [-1, 1]^2.
vec3 octahedral_decode_signed(vec2 v) {
    vec3 n = vec3(v.xy, 1.0 - abs(v.x) - abs(v.y));
    float t = clamp(-n.z, 0.0, 1.0);
    vec2 w = vec2(n.x >= 0.0 ? -t : t, n.y >= 0.0 ? -t : t);
    n = vec3(n.xy + w, n.z);
    return normalize(n);
}

// octahedral_decode decodes coordinates in [0, 1]^2.
vec3 octahedral_decode(vec2 v) {
    return octahedral_decode_signed(v * 2.0 - 1.0);
}
