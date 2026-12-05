#!/usr/bin/env -S v run

// screenshots.vsh is the screenshot gate (spec §3.8, T15): it builds each
// example listed in examples/ci/, runs it with a real window and its
// `CI_TESTING_CONFIG` (examples/ci/<name>.ron, Bevy's format), and compares
// the screenshot with examples/ci/reference/<name>.png through
// tools/imgdiff.vsh.
//
//   v run tools/screenshots.vsh                 # compare (exit 1 on a mismatch)
//   v run tools/screenshots.vsh --update        # write references (Metal, reviewed once)
//   v run tools/screenshots.vsh --backend gl    # build with -d volery_gl
//   v run tools/screenshots.vsh clear_color     # only the named examples
//   --vflags '-cc gcc -subsystem console'       # extra V build flags (Windows CI)
//   --copy-dlls DIR                             # copy DIR/*.dll next to each build
//
// Configs use ScreenshotAndExit, or NamedScreenshot with an explicit exit
// or the example's own bounded exit. Keep bounded numeric oracles in control
// of termination; the newest screenshot-*.png the run writes is compared.
// A config without events is a scene testbed's (Bevy's `testbed/*` with
// `switch_scene_in_ci`): the example names one screenshot per scene,
// `screenshot-<Scene>.png`, and each is compared with
// examples/ci/reference/<name>/<Scene>.png.
// Tolerances per backend: Metal is the reference; D3D11 (WARP) and GL
// (llvmpipe) rasterise and filter slightly differently.
import os

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))
const ci_dir = os.join_path(root, 'examples', 'ci')
const ref_dir = os.join_path(ci_dir, 'reference')
const out_dir = os.join_path(root, 'build', 'screenshots')

struct Tolerance {
	channel   int
	max_share f64
}

fn tolerance(backend string) Tolerance {
	return match backend {
		'metal' { Tolerance{2, 0.001} }
		'd3d11' { Tolerance{8, 0.01} }
		else { Tolerance{8, 0.02} }
	}
}

// example_path finds examples/<dir>/<name>.v for a config name.
fn example_path(name string) ?string {
	for d in os.ls(os.join_path(root, 'examples')) or { []string{} } {
		p := os.join_path(root, 'examples', d, name + '.v')
		if os.is_file(p) {
			return p
		}
	}
	return none
}

fn newest_screenshot(dir string) ?string {
	mut best := ''
	mut best_t := i64(0)
	for f in os.ls(dir) or { []string{} } {
		if f.starts_with('screenshot-') && f.ends_with('.png') {
			p := os.join_path(dir, f)
			t := os.file_last_mod_unix(p)
			if t >= best_t {
				best = p
				best_t = t
			}
		}
	}
	return if best == '' { none } else { best }
}

fn main() {
	mut update := false
	mut backend := $if macos { 'metal' } $else $if windows { 'd3d11' } $else { 'gl' }
	mut only := []string{}
	mut vflags := []string{}
	mut dll_dirs := []string{}
	args := os.args[1..]
	mut i := 0
	for i < args.len {
		match args[i] {
			'--update' {
				update = true
			}
			'--backend' {
				backend = args[i + 1]
				i++
			}
			'--vflags' {
				vflags << args[i + 1].fields()
				i++
			}
			'--copy-dlls' {
				dll_dirs << args[i + 1]
				i++
			}
			else {
				only << args[i]
			}
		}
		i++
	}
	os.setenv('V_MACOS_V3_NO_FALLBACK', '1', true)
	os.setenv('VOLERY_INTERACTIVE', '1', true)
	os.setenv('VOLERY_SINGLE_THREADED', '1', true)
	// Examples run in their build directory; assets load from the repo.
	os.setenv('VOLERY_ASSET_ROOT', root, true)
	os.mkdir_all(out_dir)!
	os.mkdir_all(ref_dir)!
	tol := tolerance(backend)
	mut failed := []string{}
	for f in os.ls(ci_dir)!.sorted() {
		if !f.ends_with('.ron') {
			continue
		}
		name := f.trim_string_right('.ron')
		if only.len > 0 && name !in only {
			continue
		}
		src := example_path(name) or {
			eprintln('screenshots: no example for ${f}')
			failed << name
			continue
		}
		run_dir := os.join_path(out_dir, '${name}-${backend}')
		os.rmdir_all(run_dir) or {}
		os.mkdir_all(run_dir)!
		bin := os.join_path(run_dir, name)
		mut build := [@VEXE, '-W']
		build << vflags
		build << ['-o', bin]
		if backend == 'gl' {
			build << ['-d', 'volery_gl']
		}
		build << src
		b := os.exec(build)
		if b.exit_code != 0 {
			eprintln('FAIL build ${name}\n${b.output}')
			failed << name
			continue
		}
		for dd in dll_dirs {
			for dll in os.ls(dd) or { []string{} } {
				if dll.to_lower().ends_with('.dll') {
					os.cp(os.join_path(dd, dll), os.join_path(run_dir, dll)) or {}
				}
			}
		}
		os.setenv('CI_TESTING_CONFIG', os.join_path(ci_dir, f), true)
		os.chdir(run_dir)!
		r := os.exec([bin])
		os.chdir(root)!
		// A capture is not proof that later numeric or lifecycle checks
		// passed. Reject failed examples before comparison OR --update.
		if r.exit_code != 0 {
			eprintln('FAIL run ${name} (exit ${r.exit_code})\n${r.output}')
			failed << name
			continue
		}
		config := os.read_file(os.join_path(ci_dir, f))!
		if !config.contains('Screenshot') && !config.contains('AppExit') {
			if !compare_scenes(name, run_dir, ref_dir, update, tol, backend) {
				failed << name
			}
			continue
		}
		shot := newest_screenshot(run_dir) or {
			eprintln('FAIL ${name}: no screenshot (exit ${r.exit_code})\n${r.output}')
			failed << name
			continue
		}
		reference := os.join_path(ref_dir, '${name}.png')
		if update {
			os.cp(shot, reference)!
			println('updated ${os.base(reference)}')
			continue
		}
		if !os.is_file(reference) {
			eprintln('FAIL ${name}: no reference (run with --update on Metal and review it)')
			failed << name
			continue
		}
		d := os.exec([@VEXE, 'run', os.join_path(root, 'tools', 'imgdiff.vsh'), reference, shot,
			'--tolerance', tol.channel.str(), '--max-share', tol.max_share.str()])
		println('${name} [${backend}]: ${d.output.trim_space()}')
		if d.exit_code != 0 {
			failed << name
		}
	}
	if failed.len > 0 {
		eprintln('screenshots failed: ${failed.join(', ')}')
		exit(1)
	}
}

// compare_scenes compares every named scene screenshot of a testbed run
// with reference/<name>/<Scene>.png (or writes them with --update).
fn compare_scenes(name string, run_dir string, ref_dir string, update bool, tol Tolerance, backend string) bool {
	mut shots := (os.ls(run_dir) or { []string{} }).filter(it.starts_with('screenshot-')
		&& it.ends_with('.png'))
	shots.sort()
	if shots.len == 0 {
		eprintln('FAIL ${name}: no scene screenshots')
		return false
	}
	scene_dir := os.join_path(ref_dir, name)
	os.mkdir_all(scene_dir) or {}
	mut ok := true
	for f in shots {
		scene := f.trim_string_left('screenshot-')
		shot := os.join_path(run_dir, f)
		reference := os.join_path(scene_dir, scene)
		if update {
			os.cp(shot, reference) or {
				eprintln('FAIL ${name}/${scene}: ${err}')
				ok = false
				continue
			}
			println('updated ${name}/${scene}')
			continue
		}
		if !os.is_file(reference) {
			eprintln('FAIL ${name}/${scene}: no reference (run with --update on Metal and review it)')
			ok = false
			continue
		}
		d := os.exec([@VEXE, 'run', os.join_path(root, 'tools', 'imgdiff.vsh'), reference, shot,
			'--tolerance', tol.channel.str(), '--max-share', tol.max_share.str()])
		println('${name}/${scene} [${backend}]: ${d.output.trim_space()}')
		if d.exit_code != 0 {
			ok = false
		}
	}
	return ok
}
