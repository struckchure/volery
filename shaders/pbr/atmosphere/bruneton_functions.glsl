// Port of bevy_pbr/src/atmosphere/bruneton_functions.wesl (Bevy 0.20.1):
// Eric Bruneton's transmittance LUT parameterisation and ray-sphere
// distances, with the planet's radii as arguments (Bevy passes its
// `Atmosphere` struct), so the forward shader and the volumetric fog can
// share them without the atmosphere passes' bindings.
import render::maths::fast_acos_4;

float distance_to_top_atmosphere_boundary(float outer_radius, float r, float mu) {
    float positive_discriminant = max(r * r * (mu * mu - 1.0) + outer_radius * outer_radius, 0.0);
    return max(-r * mu + sqrt(positive_discriminant), 0.0);
}

float distance_to_bottom_atmosphere_boundary(float inner_radius, float r, float mu) {
    float positive_discriminant = max(r * r * (mu * mu - 1.0) + inner_radius * inner_radius, 0.0);
    return max(-r * mu - sqrt(positive_discriminant), 0.0);
}

// transmittance_lut_r_mu_to_uv maps a view height r and zenith cosine mu
// to the transmittance LUT's uv.
vec2 transmittance_lut_r_mu_to_uv(float inner_radius, float outer_radius, float r, float mu) {
    float H = sqrt(outer_radius * outer_radius - inner_radius * inner_radius);
    float rho = sqrt(max(r * r - inner_radius * inner_radius, 0.0));
    float d = distance_to_top_atmosphere_boundary(outer_radius, r, mu);
    float d_min = outer_radius - r; // the ray straight up to the top boundary
    float d_max = rho + H; // the ray to the top boundary grazing the horizon
    float u = (d - d_min) / (d_max - d_min);
    float v = rho / H;
    return vec2(u, v);
}

// transmittance_lut_uv_to_r_mu is the inverse mapping.
vec2 transmittance_lut_uv_to_r_mu(float inner_radius, float outer_radius, vec2 uv) {
    float H = sqrt(outer_radius * outer_radius - inner_radius * inner_radius);
    float rho = H * uv.y;
    float r = sqrt(rho * rho + inner_radius * inner_radius);
    float d_min = outer_radius - r;
    float d_max = rho + H;
    float d = d_min + uv.x * (d_max - d_min);
    float mu = d == 0.0 ? 1.0 : (H * H - rho * rho - d * d) / (2.0 * r * d);
    return vec2(r, clamp(mu, -1.0, 1.0));
}

bool ray_intersects_ground(float inner_radius, float r, float mu) {
    return mu < 0.0 && r * r * (mu * mu - 1.0) + inner_radius * inner_radius >= 0.0;
}

// Bevy's `calculate_visible_sun_ratio`: the fraction of the sun's disk
// above the horizon.
float calculate_visible_sun_ratio(float inner_radius, float r, float mu, float sun_angular_size) {
    float horizon_cos = -sqrt(1.0 - (inner_radius * inner_radius) / (r * r));
    float horizon_angle = fast_acos_4(horizon_cos);
    float sun_zenith_angle = fast_acos_4(mu);
    if (sun_zenith_angle + sun_angular_size * 0.5 <= horizon_angle) return 1.0;
    if (sun_zenith_angle - sun_angular_size * 0.5 >= horizon_angle) return 0.0;
    float d = (horizon_angle - sun_zenith_angle) / (sun_angular_size * 0.5);
    return clamp(0.5 + d * 0.5, 0.0, 1.0);
}

// Bevy's `clamp_to_surface`: a position clamped a metre above the ground.
vec3 clamp_to_surface(float inner_radius, vec3 position) {
    float min_radius = inner_radius + 1.0;
    float r = length(position);
    if (r < min_radius) return normalize(position) * min_radius;
    return position;
}
