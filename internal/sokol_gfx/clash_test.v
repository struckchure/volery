// Linking Volery's sokol_gfx together with another copy (vlib's `sokol` or
// `gg`, or a raw sokol_gfx.h include) must fail the build, in every order
// (spec §4). The fixtures live in testdata/.
module sokol_gfx

import os

const data = os.join_path(os.dir(@FILE), 'testdata')

fn testsuite_begin() {
	os.setenv('V_MACOS_V3_NO_FALLBACK', '1', true)
}

fn build_fixture(file string) os.Result {
	out := os.join_path(os.vtmp_dir(), 'vsg_' + file.all_before_last('.'))
	return os.exec([@VEXE, '-d', 'volery_sokol_dummy', '-o', out, os.join_path(data, file)])
}

fn test_vlib_sokol_in_either_import_order_is_a_v_error() {
	// V rejects the second declaration of each C struct before any C is
	// compiled, whichever module comes first.
	for file in ['clash_vlib_first.v', 'clash_volery_first.v'] {
		res := build_fixture(file)
		assert res.exit_code != 0, file
		assert res.output.contains('cannot redeclare C struct `C.sg_'), res.output
	}
}

fn test_raw_sokol_include_before_ours_hits_the_guard() {
	res := build_fixture('clash_raw_include_first.v')
	assert res.exit_code != 0
	assert res.output.contains('volery.internal.sokol_gfx: sokol_gfx.h is already included'), res.output
}

fn test_raw_sokol_include_after_ours_fails_in_c() {
	// Our header comes first, so the guard cannot see the second copy. Its
	// declarations are skipped (same include guard), but SOKOL_IMPL is
	// still defined, so it compiles sokol's implementation a second time
	// and the C compiler rejects the duplicate types. Loud, but not our
	// message.
	res := build_fixture('clash_raw_include.v')
	assert res.exit_code != 0
	assert res.output.contains('redefinition'), res.output
}
