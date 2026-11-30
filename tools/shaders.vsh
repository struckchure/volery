#!/usr/bin/env -S v run

// shaders.vsh compiles shaders/*.glsl (sokol-annotated GLSL) with the
// pinned sokol-shdc into C headers in shaders/gen/ (git-ignored):
//
//   v run tools/shaders.vsh            # rebuild what changed
//   v run tools/shaders.vsh --force    # rebuild everything
//
// sokol-shdc writes one GL dialect per run, so each shader gets two headers:
//
//   shaders/gen/<name>.h          Metal (macOS), HLSL 5 (D3D11), GLSL 4.30
//   shaders/gen/<name>.glsl410.h  GLSL 4.10, for GL on macOS (its GL stops at 4.1)
//
// A stamp file holds the hash of the source, the sokol-shdc pin and the
// targets; a shader whose stamp matches and whose headers exist is skipped.
// (These C headers serve the Phase 0 spike, spikes/sdl3_sokol.)
//
// Then it builds the engine's shader variants (spec §3.5, D5) with
// `volery.shader.build`: every root listed in shaders/variants.manifest is
// preprocessed for each def set of its key space and compiled for every
// dialect (Metal, HLSL 5, GLSL 4.30, GLSL 4.10) into shaders/gen/<dialect>/,
// skipping variants whose stamp matches, and shaders/gen/variants.v (module
// `volery.shaders.gen`) lists them as `shader.ShaderVariant`s with the
// sources embedded. A program's own shaders go through the same step:
//
//   v run tools/shaders.vsh --src <dir> --prefix shaders/ --out <dir> --module <name>
//
// (`--prefix` is the asset path of `<dir>`, so `<dir>/x.glsl` is the module
// `/shaders/x`; `<dir>/variants.manifest` lists the roots; engine modules
// can be imported.) The repository's own assets/shaders (the examples'
// material shaders) are built this way by default, into assets/shaders/gen
// (module `volery.assets.shaders.gen`).
import os
import crypto.sha256
import volery.pkg.shader.build

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))
const src_dir = os.join_path(root, 'shaders')
const gen_dir = os.join_path(src_dir, 'gen')

struct Output {
	suffix string // appended to the shader name
	slang  string // sokol-shdc --slang value
}

const outputs = [
	Output{'.h', 'metal_macos:hlsl5:glsl430'},
	Output{'.glsl410.h', 'glsl410'},
]

fn shdc_path() string {
	res := os.exec([@VEXE, 'run', os.join_path(root, 'tools', 'deps.vsh'), '--path'])
	if res.exit_code != 0 {
		eprintln('shaders: tools/deps.vsh failed:\n${res.output}')
		exit(1)
	}
	// The last line: compiler notices about deps.vsh come before it.
	return res.output.trim_space().all_after_last('\n').trim_space()
}

fn stamp_of(src string, shdc string) !string {
	mut text := os.read_file(src)!
	// The binary's path below sokol-shdc/ holds the sokol-tools-bin commit
	// and platform (deps.vsh). Written as under the old .cache/ location so
	// moving the binaries to vendor/bin/ kept every stamp valid.
	text += '\n/.cache/sokol-shdc/' + shdc.replace('\\', '/').all_after('/sokol-shdc/')
	for o in outputs {
		text += '\n' + o.suffix + '=' + o.slang
	}
	return sha256.hexhash(text)
}

fn up_to_date(name string, stamp string) bool {
	stamp_file := os.join_path(gen_dir, name + '.stamp')
	if (os.read_file(stamp_file) or { '' }) != stamp {
		return false
	}
	return outputs.all(os.exists(os.join_path(gen_dir, name + it.suffix)))
}

fn compile(shdc string, src string, name string) ! {
	for o in outputs {
		out := os.join_path(gen_dir, name + o.suffix)
		res := os.exec([shdc, '--input', src, '--output', out, '--slang', o.slang])
		if res.exit_code != 0 {
			return error('${os.file_name(src)} (${o.slang}):\n${res.output}')
		}
	}
}

fn arg(name string, default string) string {
	i := os.args.index(name)
	if i >= 0 && i + 1 < os.args.len {
		return os.args[i + 1]
	}
	return default
}

fn build_variants(shdc string, force bool) {
	src := os.real_path(arg('--src', src_dir))
	build_dir(shdc, force, src, arg('--prefix', 'embedded://'), arg('--out', gen_dir), arg('--module',
		'gen'))
}

// build_dir builds the variants of the manifest in `src`. A program's own
// shaders (any `src` other than the engine's) import engine modules, so
// the engine library is loaded under them.
fn build_dir(shdc string, force bool, src string, prefix string, out string, module_name string) {
	mut lib := build.load_library(src, prefix, ['gen']) or {
		eprintln('shaders: ${err}')
		exit(1)
	}
	if src != os.real_path(src_dir) {
		engine := build.load_library(src_dir, 'embedded://', ['gen']) or {
			eprintln('shaders: ${err}')
			exit(1)
		}
		for k, v in engine.shaders {
			if k !in lib.shaders {
				lib.shaders[k] = v
			}
		}
	}
	manifest := os.read_file(os.join_path(src, 'variants.manifest')) or {
		eprintln('shaders: ${err}')
		exit(1)
	}
	specs := build.parse_manifest(manifest) or {
		eprintln('shaders: ${err}')
		exit(1)
	}
	res := build.build(lib, specs, build.Options{
		shdc:        shdc
		out_dir:     out
		force:       force
		module_name: module_name
	}) or {
		eprintln('shaders: ${err}')
		exit(1)
	}
	println('${res.compiled + res.skipped} variants (${res.compiled} compiled, ${res.skipped} unchanged) → ${os.dir(res.table)}')
}

fn main() {
	force := '--force' in os.args
	shdc := shdc_path()
	if '--src' in os.args {
		build_variants(shdc, force)
		return
	}
	os.mkdir_all(gen_dir) or { panic(err) }
	mut built := 0
	// Not os.glob: on a path that repeats a component (CI checks out to
	// …/volery/volery) it also returns a parent directory as a match.
	mut sources := (os.ls(src_dir) or { []string{} }).filter(it.ends_with('.glsl')).map(os.join_path(src_dir,
		it)).filter(os.is_file(it))
	sources.sort()
	for src in sources {
		name := os.file_name(src).all_before_last('.')
		stamp := stamp_of(src, shdc) or { panic(err) }
		if !force && up_to_date(name, stamp) {
			println('skip ${name} (unchanged)')
			continue
		}
		compile(shdc, src, name) or {
			eprintln('shaders: ${err}')
			exit(1)
		}
		os.write_file(os.join_path(gen_dir, name + '.stamp'), stamp) or { panic(err) }
		println('built ${name}')
		built++
	}
	println('${built} of ${sources.len} shaders compiled')
	build_variants(shdc, force)
	// The examples' shaders (assets/shaders, asset paths `shaders/…`), as
	// the module `volery.assets.shaders.gen`.
	assets_src := os.join_path(root, 'assets', 'shaders')
	if os.exists(os.join_path(assets_src, 'variants.manifest')) {
		build_dir(shdc, force, os.real_path(assets_src), 'shaders/', os.join_path(assets_src,
			'gen'), 'gen')
	}
}
