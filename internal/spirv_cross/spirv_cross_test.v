module spirv_cross

// SPIR-V of `#version 450; layout(location=0) out vec4 c;
// layout(binding=0) uniform U { vec4 col; }; void main() { c = col; }`
// is not inlined here: the module is exercised end to end by
// volery.pkg.shader.compile's tests. These cover what needs no SPIR-V.

fn test_fallback_name() {
	assert fallback_name(98) == '_98'
}

fn test_parse_rejects_garbage() {
	mut x := new_context()!
	defer {
		x.free()
	}
	x.compiler([u32(1), 2, 3], .msl) or {
		assert err.msg().starts_with('spirv_cross: parse')
		return
	}
	assert false
}
