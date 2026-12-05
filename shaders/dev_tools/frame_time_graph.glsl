// The frame time graph of the FPS overlay, ported from Bevy 0.20
// `bevy_dev_tools/src/frame_time_graph/frame_time_graph.wesl`; a UI material
// (`ui_render/ui_vertex_output.glsl`) registered by
// `dev_tools.frame_time_graph.FrameTimeGraphPlugin` as
// `dev_tools::frame_time_graph` (with `PROPORTIONAL_WIDTH`) and
// `dev_tools::frame_time_graph_fixed`.
//
// Volery: Bevy reads the frame times from a storage buffer and its config
// from a uniform. Here the config is the node's `params` (dt_min, dt_max,
// dt_min_log2, dt_max_log2), `proportional_width` is the shader def, and the
// frame times (seconds, oldest first) are the `.r` channel of a
// `capacity × 1` rgba32_float image whose `.g` channel holds how many are
// valid, so the graph also draws on GL 4.1, which has no storage buffers.

@vs frame_time_graph_vs
import ui_render::ui_vertex_output::ui_material_vertex;

void main() {
    ui_material_vertex();
}
@end

@fs frame_time_graph_fs
import ui_render::ui_vertex_output::{UiVertexOutput, ui_vertex_output};

layout(location = 0) out vec4 frag_color;

@image_sample_type values unfilterable_float
@sampler_type values_sampler nonfiltering
layout(binding = 0) uniform texture2D values;
layout(binding = 0) uniform sampler values_sampler;

const vec4 RED = vec4(1.0, 0.0, 0.0, 1.0);
const vec4 GREEN = vec4(0.0, 1.0, 0.0, 1.0);

float value_at(int i) {
    return texelFetch(sampler2D(values, values_sampler), ivec2(i, 0), 0).r;
}

// Gets a color based on the delta time.
vec4 color_from_dt(float dt, float dt_max) {
    return mix(GREEN, RED, dt / dt_max);
}

// Draw an SDF square.
float sdf_square(vec2 pos, vec2 half_size, vec2 offset) {
    vec2 p = pos - offset;
    vec2 dist = abs(p) - half_size;
    float outside_dist = length(max(dist, vec2(0.0, 0.0)));
    float inside_dist = min(max(dist.x, dist.y), 0.0);
    return outside_dist + inside_dist;
}

vec4 fragment(UiVertexOutput in_) {
    float dt_min = in_.params.x;
    float dt_max = in_.params.y;
    float dt_min_log2 = in_.params.z;
    float dt_max_log2 = in_.params.w;

    // The general algorithm is highly inspired by
    // <https://asawicki.info/news_1758_an_idea_for_visualization_of_frame_times>

    int len = int(texelFetch(sampler2D(values, values_sampler), ivec2(0, 0), 0).g);
    float graph_width = 0.0;
    for (int i = 1; i <= len; i += 1) {
        float dt = value_at(len - i);

        float frame_width = 0.015;
@if(PROPORTIONAL_WIDTH)
        frame_width = (dt / dt_min) / float(len);

        float frame_height_factor = (log2(dt) - dt_min_log2) / (dt_max_log2 - dt_min_log2);
        float frame_height_factor_norm = min(max(0.0, frame_height_factor), 1.0);
        float frame_height = mix(0.0, 1.0, frame_height_factor_norm);

        vec2 size = vec2(frame_width, frame_height) / 2.0;
        vec2 offset = vec2(1.0 - graph_width - size.x, 1.0 - size.y);
        if (sdf_square(in_.uv, size, offset) < 0.0) {
            return color_from_dt(dt, dt_max);
        }

        graph_width += frame_width;
    }

    return vec4(0.0, 0.0, 0.0, 0.5);
}

void main() {
    frag_color = fragment(ui_vertex_output());
}
@end

@program frame_time_graph frame_time_graph_vs frame_time_graph_fs
