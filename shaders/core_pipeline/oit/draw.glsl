// Port of bevy_core_pipeline/src/oit/draw.wesl (Bevy 0.20.1): adds a
// transparent fragment to its pixel's linked list.
//
// Volery differences. Bevy binds the heads, the nodes, the atomic counter
// and the settings separately; every view slot but 7 is taken in the
// forward shader (spec §3.3) and sokol storage buffers hold one flexible
// array of a struct, so here the lists live in one word buffer at view 7:
// a header (node counter, node capacity, alpha threshold bits, target width
// and height), then one head per pixel (0 is the end of a list, a node index
// plus one otherwise), then three words per node (Bevy's `OitFragmentNode`:
// colour in rgb9e5, depth and alpha, next). Bevy tests transparent
// fragments against the opaque depth by hand (in the draw with a depth
// prepass, in the resolve without); here the program forces early fragment
// tests (`layout(early_fragment_tests) in;` in the material program), so
// fragments behind opaque ones never run and need no test.
import pbr::render::rgb9e5::vec3_to_rgb9e5_;

struct OitWord {
    uint value;
};

layout(binding = 7) buffer OitBuffer {
    OitWord oit_words[];
};

const uint OIT_COUNTER = 0u;
const uint OIT_CAPACITY = 1u;
const uint OIT_ALPHA_THRESHOLD = 2u;
const uint OIT_WIDTH = 3u;
const uint OIT_HEIGHT = 4u;
const uint OIT_HEADER_WORDS = 8u;
const uint OIT_NODE_WORDS = 3u;

// The packing scheme puts depth in the higher bits so that
// depth(a) < depth(b) <=> packed(a) < packed(b) irregardless of alpha.
uint pack_24bit_depth_8bit_alpha(float depth, float alpha) {
    uint depth_bits = uint(clamp(depth, 0.0, 1.0) * float(0xFFFFFFu) + 0.5);
    uint alpha_bits = uint(clamp(alpha, 0.0, 1.0) * float(0xFFu) + 0.5);
    return (depth_bits << 8u) | alpha_bits;
}

vec2 unpack_24bit_depth_8bit_alpha(uint packed) {
    uint depth_bits = packed >> 8u;
    uint alpha_bits = packed & 0xFFu;
    return vec2(float(depth_bits) / float(0xFFFFFFu), float(alpha_bits) / float(0xFFu));
}

// oit_nodes_offset is the word index of node 0.
uint oit_nodes_offset() {
    return OIT_HEADER_WORDS + oit_words[OIT_WIDTH].value * oit_words[OIT_HEIGHT].value;
}

// oit_draw adds a fragment with premultiplied `color` at `position`
// (gl_FragCoord) to the lists.
void oit_draw(vec4 position, vec4 color) {
    // Don't add fully transparent fragments to the list because we don't
    // want to have to sort them in the resolve pass.
    float alpha_threshold = uintBitsToFloat(oit_words[OIT_ALPHA_THRESHOLD].value);
    if (color.r < alpha_threshold && color.g < alpha_threshold
        && color.b < alpha_threshold && color.a < alpha_threshold) {
        return;
    }
    uint width = oit_words[OIT_WIDTH].value;
    uint x = uint(floor(position.x));
    uint y = uint(floor(position.y));
    if (x >= width || y >= oit_words[OIT_HEIGHT].value) {
        return;
    }
    uint screen_index = x + y * width;
    uint new_node_index = atomicAdd(oit_words[OIT_COUNTER].value, 1u);
    // Exit early once the buffer is full.
    if (new_node_index >= oit_words[OIT_CAPACITY].value) {
        return;
    }
    uint next = atomicExchange(oit_words[OIT_HEADER_WORDS + screen_index].value, new_node_index + 1u) - 1u;
    uint node = oit_nodes_offset() + new_node_index * OIT_NODE_WORDS;
    oit_words[node].value = vec3_to_rgb9e5_(color.rgb);
    oit_words[node + 1u].value = pack_24bit_depth_8bit_alpha(position.z, color.a);
    oit_words[node + 2u].value = next;
}
