module compile

import volery.pkg.shader

// image_units_source samples `n` textures through one sampler in the
// fragment stage.
fn image_units_source(n int) string {
	mut decls := ''
	mut sum := 'vec4 c = vec4(0.0);\n'
	for i in 0 .. n {
		decls += 'layout(binding = ${i}) uniform texture2D tex${i};\n'
		sum += '    c += texture(sampler2D(tex${i}, smp), vec2(0.5));\n'
	}
	return '@vs vs
layout(location = 0) in vec3 position;
void main() { gl_Position = vec4(position, 1.0); }
@end
@fs fs
${decls}layout(binding = 0) uniform sampler smp;
layout(location = 0) out vec4 frag_color;
void main() {
    ${sum}    frag_color = c;
}
@end
@program units vs fs
'
}

// GL 4.1 has sixteen image units per stage: sixteen compile, seventeen fail
// with the images named; other dialects are not limited here.
fn test_glsl410_rejects_more_than_sixteen_fragment_images() ! {
	sixteen := compile(image_units_source(16), .glsl410, 'sixteen')!
	assert sixteen[0].pairs.filter(it.stage == .fragment).len == 16
	if _ := compile(image_units_source(17), .glsl410, 'seventeen') {
		assert false, 'seventeen images must not compile for GL 4.1'
	} else {
		assert err.msg().contains('samples 17 images, GL 4.1 allows 16')
		assert err.msg().contains('tex16')
	}
	metal := compile(image_units_source(17), .metal_macos, 'seventeen')!
	assert metal[0].views.filter(it.stage == .fragment).len == 17
	_ = shader.Dialect.glsl410
}
