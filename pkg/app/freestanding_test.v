module app

import os

// The freestanding build check (Phase 14 T14c) builds and runs
// testdata/freestanding_app.v with `-freestanding` (about half a minute of
// compiling), so it runs only with VOLERY_FREESTANDING_TEST=1, on macOS and
// Linux amd64/arm64 (V's bare runtimes; Windows has none).
fn test_freestanding_build() {
	$if !(macos || (linux && (amd64 || arm64))) {
		return
	}
	if os.getenv('VOLERY_FREESTANDING_TEST') != '1' {
		eprintln('skipped: set VOLERY_FREESTANDING_TEST=1 to build and run the freestanding program')
		return
	}
	dir := os.join_path(os.vtmp_dir(), 'volery_freestanding_${os.getpid()}')
	os.mkdir_all(dir)!
	defer {
		os.rmdir_all(dir) or {}
	}
	exe := os.join_path(dir, 'freestanding_app')
	src := os.join_path(os.dir(@FILE), 'testdata', 'freestanding_app.v')
	build := os.exec([@VEXE, '-freestanding', '-o', exe, src])
	assert build.exit_code == 0, build.output
	run := os.exec([exe])
	assert run.exit_code == 0, run.output
	for c in ['clock', 'single threaded', 'math', 'observer', 'ecs'] {
		assert run.output.contains('ok ${c}\n'), '${c}: ${run.output}'
	}
}
