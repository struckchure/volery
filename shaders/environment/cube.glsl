// Portable twelve-layer cube-array addressing. Keep CPU cube_address in sync.
vec3 environment_cube_address(vec3 d) {
    vec3 a = abs(d);
    vec2 uv;
    float face;
    float major;
    if (a.x >= a.y && a.x >= a.z) {
        major = a.x;
        uv = d.x >= 0.0 ? vec2(-d.z,-d.y) : vec2(d.z,-d.y);
        face = d.x >= 0.0 ? 0.0 : 1.0;
    } else if (a.y >= a.z) {
        major = a.y;
        uv = d.y >= 0.0 ? vec2(d.x,d.z) : vec2(d.x,-d.z);
        face = d.y >= 0.0 ? 2.0 : 3.0;
    } else {
        major = a.z;
        uv = d.z >= 0.0 ? vec2(d.x,-d.y) : vec2(-d.x,-d.y);
        face = d.z >= 0.0 ? 4.0 : 5.0;
    }
    return vec3(uv / max(major,0.00000001) * 0.5 + 0.5, face);
}

vec3 environment_rotate(vec3 d, vec4 q) {
    return d + 2.0 * cross(q.xyz, cross(q.xyz,d) + q.w*d);
}
