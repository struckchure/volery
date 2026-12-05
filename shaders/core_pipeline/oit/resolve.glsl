// Port of bevy_core_pipeline/src/oit/resolve/oit_resolve.wesl (Bevy
// 0.20.1): a fullscreen triangle over the camera's main texture that sorts
// each pixel's transparent fragments, blends them front to back and clears
// the pixel's list for the next frame; it is blended over the main texture
// (premultiplied OVER).
// Reference: order-independent transparency with per-pixel ordered linked
// lists, https://github.com/KhronosGroup/Vulkan-Samples/blob/main/shaders/oit_linked_lists/combine.frag
//
// Volery differences: the lists are one word buffer (`core_pipeline::oit::draw`),
// and fragments behind opaque ones never reach the lists (early fragment
// tests in the draw), so there is no depth binding or test here. Bevy's
// `SORTED_FRAGMENT_MAX_COUNT` is a shader def, as in Bevy.
@vs oit_resolve_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;

void main() {
    fullscreen_vertex_shader();
}
@end

@fs oit_resolve_fs
import core_pipeline::oit::draw::{oit_words, OIT_COUNTER, OIT_WIDTH, OIT_HEIGHT, OIT_HEADER_WORDS, OIT_NODE_WORDS, oit_nodes_offset, pack_24bit_depth_8bit_alpha, unpack_24bit_depth_8bit_alpha};
import pbr::render::rgb9e5::rgb9e5_to_vec3_;

layout(location = 0) out vec4 frag_color;

const uint LINKED_LIST_END_SENTINEL = 0xFFFFFFFFu;
@if(SORTED_FRAGMENT_MAX_COUNT)
const uint OIT_SORTED_FRAGMENT_MAX_COUNT = constants::SORTED_FRAGMENT_MAX_COUNT;
@if(!SORTED_FRAGMENT_MAX_COUNT)
const uint OIT_SORTED_FRAGMENT_MAX_COUNT = 8u;

struct OitFragment {
    uint color;
    uint depth_alpha;
};

// OVER operator using premultiplied alpha
// (https://en.wikipedia.org/wiki/Alpha_compositing).
vec4 oit_blend(vec4 color_a, vec4 color_b) {
    vec3 final_color = color_a.rgb + (1.0 - color_a.a) * color_b.rgb;
    float alpha = color_a.a + (1.0 - color_a.a) * color_b.a;
    return vec4(final_color, alpha);
}

float packed_depth_alpha_get_alpha(uint packed) {
    return unpack_24bit_depth_8bit_alpha(packed).y;
}

vec4 oit_resolve(uint head) {
    // Every fragment of this pixel, sorted front to back (depth values in
    // descending order, reverse-Z). The transparent pass sorts objects, so
    // the list usually comes in descending order, which keeps the insertion
    // sort short.
    OitFragment fragment_list[OIT_SORTED_FRAGMENT_MAX_COUNT];
    vec4 final_color = vec4(0.0);
    uint nodes = oit_nodes_offset();
    uint current_node = head;
    uint sorted_frag_count = 0u;
    while (current_node != LINKED_LIST_END_SENTINEL) {
        uint node = nodes + current_node * OIT_NODE_WORDS;
        uint node_color = oit_words[node].value;
        uint node_depth_alpha = oit_words[node + 1u].value;
        current_node = oit_words[node + 2u].value;
        if (sorted_frag_count < OIT_SORTED_FRAGMENT_MAX_COUNT) {
            // There is still room in the sorted list: insert the fragment
            // so that the list stays sorted.
            uint i = sorted_frag_count;
            for (; i > 0u && node_depth_alpha > fragment_list[i - 1u].depth_alpha; i -= 1u) {
                fragment_list[i] = fragment_list[i - 1u];
            }
            fragment_list[i].color = node_color;
            fragment_list[i].depth_alpha = node_depth_alpha;
            sorted_frag_count += 1u;
        } else if (fragment_list[0].depth_alpha > node_depth_alpha) {
            // The fragment is farther than the nearest sorted one. Make room
            // by blending the nearest sorted fragment, then insert this one
            // (an approximation).
            vec3 nearest_color = rgb9e5_to_vec3_(fragment_list[0].color);
            float nearest_alpha = packed_depth_alpha_get_alpha(fragment_list[0].depth_alpha);
            final_color = oit_blend(final_color, vec4(nearest_color * nearest_alpha, nearest_alpha));
            uint i = 0u;
            for (; i < OIT_SORTED_FRAGMENT_MAX_COUNT - 1u && node_depth_alpha < fragment_list[i + 1u].depth_alpha; i += 1u) {
                fragment_list[i] = fragment_list[i + 1u];
            }
            fragment_list[i].color = node_color;
            fragment_list[i].depth_alpha = node_depth_alpha;
        } else {
            // The fragment is nearer than any sorted one: blend it early
            // (an approximation).
            vec3 color = rgb9e5_to_vec3_(node_color);
            float alpha = packed_depth_alpha_get_alpha(node_depth_alpha);
            final_color = oit_blend(final_color, vec4(color * alpha, alpha));
        }
    }
    // Blend the sorted fragments.
    for (uint i = 0u; i < sorted_frag_count; i += 1u) {
        vec3 color = rgb9e5_to_vec3_(fragment_list[i].color);
        float alpha = packed_depth_alpha_get_alpha(fragment_list[i].depth_alpha);
        final_color = oit_blend(final_color, vec4(color, alpha));
        if (final_color.a == 1.0) {
            break;
        }
    }
    return final_color;
}

void main() {
    // The counter is reset for the next frame (every fragment writes 0).
    oit_words[OIT_COUNTER].value = 0u;
    uint width = oit_words[OIT_WIDTH].value;
    uint x = uint(floor(gl_FragCoord.x));
    uint y = uint(floor(gl_FragCoord.y));
    if (x >= width || y >= oit_words[OIT_HEIGHT].value) {
        discard;
    }
    uint screen_index = OIT_HEADER_WORDS + x + y * width;
    uint head = oit_words[screen_index].value - 1u;
    if (head == LINKED_LIST_END_SENTINEL) {
        discard;
    }
    frag_color = oit_resolve(head);
    oit_words[screen_index].value = 0u;
}
@end

@program oit_resolve oit_resolve_vs oit_resolve_fs
