// Compiler behaviour that needs a separate build: programs that must fail
// with a specific error, and programs built with different -d flags. The
// programs live in testdata/ (skipped by tools/check.vsh).
import os

const data = os.join_path(os.dir(@FILE), 'testdata')

fn testsuite_begin() {
	// Never let V retry with its older fallback compiler (see README).
	os.setenv('V_MACOS_V3_NO_FALLBACK', '1', true)
}

fn build(file string, flags []string) os.Result {
	out := os.join_path(os.vtmp_dir(), 'vcap_' + os.file_name(file).all_before_last('.'))
	mut args := [@VEXE]
	args << flags
	args << ['-o', out, os.join_path(data, file)]
	return os.exec(args)
}

fn run(file string, flags []string) string {
	res := build(file, flags)
	assert res.exit_code == 0, res.output
	out := os.join_path(os.vtmp_dir(), 'vcap_' + os.file_name(file).all_before_last('.'))
	ran := os.exec([out])
	assert ran.exit_code == 0, ran.output
	return ran.output.trim_space()
}

fn test_write_to_read_only_field_fails() {
	res := build('readonly_write.v', [])
	assert res.exit_code != 0
	assert res.output.contains('immutable'), res.output
}

fn test_generic_call_with_field_type_fails() {
	// Known limit: recover the type from the field value instead (D1).
	res := build('generic_typ_call.v', [])
	assert res.exit_code != 0
	assert res.output.contains('name_of'), res.output
}

fn test_compile_error_in_generic_branch() {
	assert run('compile_error_generic.v', []) == 'int'
	res := build('compile_error_generic.v', ['-d', 'trigger'])
	assert res.exit_code != 0
	assert res.output.contains('volery: strings are not components'), res.output
}

fn test_undeclared_attribute_rejected_under_w() {
	assert build('undeclared_attr.v', []).exit_code == 0
	res := build('undeclared_attr.v', ['-W'])
	assert res.exit_code != 0
	assert res.output.contains('NotDeclared'), res.output
}

fn test_define_flags() {
	assert run('flags.v', []) == 'off'
	assert run('flags.v', ['-d', 'volery_probe']) == 'on'
}

fn test_negated_conditional_import() {
	assert run('cond_import.v', []) == 'aGk='
	assert run('cond_import.v', ['-d', 'volery_no_b64']) == 'b64 off'
}

fn test_duplicate_underscore_fields_fail() {
	res := build('dup_underscore.v', [])
	assert res.exit_code != 0
	assert res.output.contains('duplicate'), res.output
}

fn test_string_pointer_indexing_is_broken() {
	// Known bug: if this starts passing, the workaround in memory_test.v and
	// the README note can go.
	res := build('string_ptr_index.v', [])
	assert res.exit_code != 0
	assert res.output.contains('invalid operand'), res.output
}

fn test_option_field_address_fails() {
	res := build('option_field_address.v', [])
	assert res.exit_code != 0
	assert res.output.contains('cannot take the address of an Option field'), res.output
}

fn test_offsetof_with_comptime_field_fails() {
	assert build('offsetof_comptime.v', []).exit_code != 0
}

fn test_module_named_like_vlib_imports_vlib() {
	// testdata/layout/volery mirrors the repo: no v.mod, directory named
	// volery, modules named math and log in pkg/ (`volery.pkg.math`).
	out := os.join_path(os.vtmp_dir(), 'vcap_layout')
	res := os.exec([@VEXE, '-o', out, os.join_path(data, 'layout', 'volery', 'examples', 'main.v')])
	assert res.exit_code == 0, res.output
	ran := os.exec([out])
	// Also: an attribute schema from another module is written qualified,
	// `@[ecs.Bundle]`. With the modules in pkg/ (`volery.pkg.ecs`, since
	// 2026-11-15) `$if a is Bundle` inside that module no longer matches it
	// (it did at `volery.ecs`): the fourth value is `false`, which is why
	// `volery.pkg.ecs` also matches attributes by name.
	assert ran.output.trim_space() == '4.0 3.0 info false false', ran.output
}

fn test_generic_struct_array_literal_in_generic_fn_fails() {
	// Pinned 2026-11-11 (found porting glam's vec2 tests). When this starts
	// passing, drop the workaround in math/vec2_test.v and the README note.
	assert build('generic_array_literal.v', []).exit_code != 0
}

fn test_embedded_generic_method_shadowing_in_generic_fn_fails() {
	// Pinned 2026-11-11 (found adding math's `Dir2`/`Dir3`, which embed
	// `Vec2`/`Vec3` as Bevy's `Deref`). When this starts passing, drop the
	// `dir*_interpolate_stable` dispatch helpers in math/common.v.
	assert build('embedded_generic_method_dispatch.v', []).exit_code != 0
}

fn test_generic_call_inferred_from_interface_not_instantiated() {
	// Pinned 2026-11-11 (found adding volery.curve, whose functions take a
	// `Curve[T]` interface). Inside `==` and with a `!` argument, a
	// cross-module generic call whose T comes from an interface parameter is
	// emitted uninstantiated. When this starts passing, drop the explicit
	// type arguments in curve/curve_test.v and the note in curve/README.md.
	res := build('generic_iface_infer.v', [])
	assert res.exit_code != 0
	assert res.output.contains('geninfer__pick') || res.output.contains('geninfer__at'), res.output
}

fn test_option_of_fixed_array_of_generic_struct_or_block_fails() {
	// Pinned 2026-11-11 (found adding shape's ViewFrustum.corners, Bevy's
	// `Option<[Vec3; 8]>`). Unwrapping `?[N]V3T[f32]` with `or { … }`
	// generates C that does not compile. When this starts passing,
	// `ViewFrustum.corners` can return `?[8]math.Vec3` as Bevy's does
	// (shape/README.md, T8b).
	res := build('option_fixed_array_generic.v', ['-cc', 'cc'])
	assert res.exit_code != 0
	assert res.output.contains('V3T_f32'), res.output
}

fn test_generic_interface_with_alias_type_argument_fails() {
	// Pinned 2026-11-11 (found adding volery.curve's splines, whose Bevy
	// generator traits return `CubicCurve<P>`). A generic interface whose
	// method returns a generic struct, instantiated with an alias such as
	// `math.Vec2`, gets that struct emitted under two C names. When this
	// starts passing, curve's splines can gain Bevy's `CubicGenerator` /
	// `RationalGenerator` interfaces (curve/README.md, T11a).
	res := build('generic_iface_alias.v', [])
	assert res.exit_code != 0
	assert res.output.contains('Seg_V2'), res.output
}

fn test_generic_call_on_generic_result_with_alias_fails() {
	// Pinned 2026-11-11 (found adding volery.curve's splines). With an alias
	// such as `math.Vec2` as the type argument, `seg(quad(p))` gives the
	// variable the base type's C name and the method the alias's. When this
	// starts passing, the notes in curve/README.md (T11a) and the non-generic
	// point helpers in curve/cubic_test.v can go.
	res := build('generic_alias_nested_call.v', [])
	assert res.exit_code != 0
	assert res.output.contains('Seg_V2'), res.output
}

fn test_aligned_struct_method_call_for_tcc_is_miscompiled() {
	// Pinned 2026-11-11 (found adding math's 16-byte-aligned Vec3A, Vec4,
	// BVec3A, BVec4A). For tcc, V emits a double dereference of a value
	// receiver, tcc rejects the file and V falls back to cc: such programs
	// still build and run, only without tcc's fast compile. When this starts
	// failing, the workaround note in math/README.md (T4a) can go.
	out := os.join_path(os.vtmp_dir(), 'vcap_aligned_method_tcc.c')
	res := os.exec([@VEXE, '-cc', 'tcc', '-o', out, os.join_path(data, 'aligned_method_tcc.v')])
	assert res.exit_code == 0, res.output
	c := os.read_file(out) or { panic(err) }
	assert c.contains('A16__first(*(*a))'), 'V now emits the tcc call correctly'
}

fn test_type_argument_named_like_the_generic_parameter_is_miscompiled() {
	// Known bug (Phase 2 T5a): a user type `D` passed to a generic parameter
	// also named `D` in another module makes `for item in iter` (over
	// `next() ?D`) type `item` as `int`, and the C compile fails. Volery's
	// generic parameters use letters Bevy's tests and examples never use as
	// type names (K, Q, H, J, N), so ported code does not hit it.
	out := os.join_path(os.vtmp_dir(), 'vcap_genclash')
	res := os.exec([@VEXE, '-o', out, os.join_path(data, 'layout', 'volery', 'examples',
		'genclash_main.v')])
	assert res.exit_code != 0
	assert res.output.contains("incompatible type 'main__D'") || res.output.contains('main__D'), res.output
}
