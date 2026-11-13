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
// `/shaders/x`; `<dir>/variants.manifest` lists the roots.)
import os
import crypto.sha256
import volery.shader.build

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
	return res.output.trim_space()
}

fn stamp_of(src string, shdc string) !string {
	mut text := os.read_file(src)!
	// The binary's path contains the sokol-tools-bin commit (deps.vsh).
	text += '\n' + shdc.replace(root, '')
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
	out := arg('--out', gen_dir)
	lib := build.load_library(src, arg('--prefix', 'embedded://'), ['gen']) or {
		eprintln('shaders: ${err}')
		exit(1)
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
		module_name: arg('--module', 'gen')
	}) or {
		eprintln('shaders: ${err}')
		exit(1)
	}
	println('${res.variants.len} variants (${res.compiled} compiled, ${res.skipped} unchanged) → ${res.table}')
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
	mut sources := os.glob(os.join_path(src_dir, '*.glsl')) or { []string{} }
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
}
