#!/usr/bin/env -S v run

// check.vsh runs every repository check. Run it before each commit:
//
//   v run tools/check.vsh
//
// Steps: V version pin, layout rules, formatting, vet, compile examples,
// and `v -W test` on every directory that has tests. It exits non-zero on the
// first failing step and prints what failed.
import os

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))

// Directories never scanned: reference checkouts, downloads, vendored C
// code, generated files, and test fixtures that are meant to fail.
const skip_dirs = ['.git', '.ref', '.cache', 'thirdparty', 'shaders/gen']
const skip_parts = ['/testdata/']

fn rel(path string) string {
	return path.replace(root + '/', '')
}

fn skipped(path string) bool {
	r := rel(path)
	for d in skip_dirs {
		if r == d || r.starts_with(d + '/') {
			return true
		}
	}
	for p in skip_parts {
		if ('/' + r).contains(p) {
			return true
		}
	}
	return false
}

// v_files lists every .v and .vsh file in the repo that the checks cover.
fn v_files() []string {
	mut files := []string{}
	collect(root, mut files)
	files.sort()
	return files
}

// collect walks `dir`, pruning skipped directories instead of descending
// into them (.ref holds tens of thousands of files).
fn collect(dir string, mut files []string) {
	entries := os.ls(dir) or { return }
	for e in entries {
		path := os.join_path(dir, e)
		if skipped(path) {
			continue
		}
		if os.is_dir(path) {
			collect(path, mut files)
		} else if path.ends_with('.v') || path.ends_with('.vsh') {
			files << path
		}
	}
}

// run executes `v <args>` and reports a failure under `label`.
fn run(label string, args []string) bool {
	mut cmd := [@VEXE]
	cmd << args
	res := os.exec(cmd)
	if res.exit_code != 0 {
		eprintln('FAIL ${label}\n${res.output.trim_space()}')
		return false
	}
	return true
}

fn check_version() bool {
	pinned := os.read_file(os.join_path(root, '.v-version')) or {
		eprintln('FAIL version: .v-version is missing')
		return false
	}
	pin := pinned.trim_space()
	// `v version` prints e.g. `V 0.5.2 fe88363`; the last word is the commit.
	res := os.exec([@VEXE, 'version'])
	current := res.output.trim_space().all_after_last(' ')
	if res.exit_code != 0 || current.len < 7 || !pin.starts_with(current) {
		eprintln('FAIL version: V is at `${res.output.trim_space()}`, .v-version pins ${pin}')
		return false
	}
	return true
}

fn check_layout() bool {
	// A root v.mod makes in-repo imports resolve against the repo first, so
	// volery's math, time, log, image and clipboard modules would hide vlib's.
	if os.exists(os.join_path(root, 'v.mod')) {
		eprintln('FAIL layout: remove the root v.mod (see docs/phases/phase-00-spikes-and-skeleton.md §3.2)')
		return false
	}
	return true
}

fn check_format(files []string) bool {
	mut ok := true
	for f in files {
		ok = run('fmt ${rel(f)} (fix with: v fmt -w ${rel(f)})', ['fmt', '-verify', f])
			&& ok
	}
	return ok
}

fn check_vet(files []string) bool {
	mut dirs := map[string]bool{}
	for f in files {
		dirs[os.dir(f)] = true
	}
	mut ok := true
	for d, _ in dirs {
		ok = run('vet ${rel(d)}', ['vet', '-W', d]) && ok
	}
	return ok
}

fn check_examples(files []string) bool {
	out := os.join_path(os.temp_dir(), 'volery_check_example')
	mut ok := true
	for f in files {
		if !rel(f).starts_with('examples/') || !f.ends_with('.v') {
			continue
		}
		ok = run('build ${rel(f)}', ['-W', '-o', out, f])
			&& ok
	}
	os.rm(out) or {}
	return ok
}

fn check_tests(files []string) bool {
	mut dirs := map[string]bool{}
	for f in files {
		if f.ends_with('_test.v') {
			dirs[os.dir(f)] = true
		}
	}
	mut ok := true
	for d, _ in dirs {
		ok = run('test ${rel(d)}', ['-W', 'test', d]) && ok
	}
	return ok
}

fn main() {
	os.chdir(root)!
	files := v_files()
	steps := [
		'version',
		'layout',
		'format',
		'vet',
		'examples',
		'tests',
	]
	for step in steps {
		ok := match step {
			'version' { check_version() }
			'layout' { check_layout() }
			'format' { check_format(files) }
			'vet' { check_vet(files) }
			'examples' { check_examples(files) }
			'tests' { check_tests(files) }
			else { false }
		}
		if !ok {
			eprintln('check failed at step: ${step}')
			exit(1)
		}
		println('ok   ${step}')
	}
	println('all checks passed (${files.len} V files)')
}
