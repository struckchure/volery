#!/usr/bin/env -S v run

// shader_parity.vsh checks run-time shader compilation against sokol-shdc
// (runtime shader compilation plan, S4): it builds every variant of
// shaders/variants.manifest with the pinned sokol-shdc into
// .cache/shader-parity/ (`volery.pkg.shader.build`, skipping unchanged
// ones), then compiles each again with volery.pkg.shader.compile from the
// composed source beside it, which must give the same
// `shader.ShaderVariant`: the same reflection and byte-identical stage
// sources. sokol-shdc is used for nothing else (S6); this is opt-in, not a
// `tools/check.vsh` step.
//
//   v run tools/shader_parity.vsh [--dialect D]... [--filter TEXT] [--limit N] [--no-build]
//
// --dialect limits the run to some dialects (default: all four); --filter
// to variants whose file name contains TEXT; --limit to the first N per
// dialect; --no-build compares the reference already built. VJOBS sets the threads (default: all cores). Exits 1 on any
// difference, listing the first few with the fields that differ.
import os
import runtime
import volery.pkg.shader
import volery.pkg.shader.compile
import volery.pkg.shader.build

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))
const gen_dir = os.join_path(root, '.cache', 'shader-parity')

// build_reference builds the manifest's variants with sokol-shdc.
fn build_reference() ! {
	res := os.exec([@VEXE, 'run', os.join_path(root, 'tools', 'deps.vsh'), '--path'])
	if res.exit_code != 0 {
		return error('tools/deps.vsh failed:\n${res.output}')
	}
	shdc := res.output.trim_space().all_after_last('\n').trim_space()
	src := os.join_path(root, 'shaders')
	lib := build.load_library(src, 'embedded://', ['gen'])!
	specs := build.parse_manifest(os.read_file(os.join_path(src, 'variants.manifest'))!)!
	r := build.build(lib, specs, build.Options{
		shdc:    shdc
		out_dir: gen_dir
		log:     false
	})!
	println('ref  ${r.compiled + r.skipped} variants (${r.compiled} built with sokol-shdc) in .cache/shader-parity')
}

struct Job {
	dialect shader.Dialect
	base    string // shaders/gen-relative path without extension
	yaml    string
	vertex  string
	fragmnt string
}

fn arg_values(name string) []string {
	mut out := []string{}
	for i, a in os.args {
		if a == name && i + 1 < os.args.len {
			out << os.args[i + 1]
		}
	}
	return out
}

fn jobs_for(d shader.Dialect, filter string, limit int) ![]Job {
	index := os.read_file(os.join_path(gen_dir, d.str(), shader.index_file_name))!
	mut out := []Job{}
	for line in index.split_into_lines() {
		if line.starts_with('#') || line.trim_space() == '' {
			continue
		}
		f := line.split('\t')
		yaml := f[4]
		stem := yaml.all_before_last('_reflection.yaml')
		if filter != '' && !stem.contains(filter) {
			continue
		}
		out << Job{
			dialect: d
			base:    stem
			yaml:    yaml
			vertex:  if f[5] == '-' { '' } else { f[5] }
			fragmnt: if f[6] == '-' { '' } else { f[6] }
		}
		if limit > 0 && out.len >= limit {
			break
		}
	}
	return out
}

fn read_gen(rel string) string {
	if rel == '' {
		return ''
	}
	return os.read_file(os.join_path(gen_dir, rel)) or { '' }
}

// diff names the fields of `got` that differ from `want`.
fn diff(got shader.ShaderVariant, want shader.ShaderVariant) []string {
	mut out := []string{}
	if got.program != want.program {
		out << 'program (${got.program} vs ${want.program})'
	}
	if got.vertex.source != want.vertex.source {
		out << 'vertex source'
	}
	if got.fragment.source != want.fragment.source {
		out << 'fragment source'
	}
	if got.vertex.entry != want.vertex.entry || got.fragment.entry != want.fragment.entry {
		out << 'entry (${got.vertex.entry}/${got.fragment.entry} vs ${want.vertex.entry}/${want.fragment.entry})'
	}
	if got.vertex.d3d11_target != want.vertex.d3d11_target
		|| got.fragment.d3d11_target != want.fragment.d3d11_target {
		out << 'd3d11_target'
	}
	if got.attrs != want.attrs {
		out << 'attrs\n      got  ${got.attrs}\n      want ${want.attrs}'
	}
	if got.uniform_blocks != want.uniform_blocks {
		out << 'uniform_blocks\n      got  ${got.uniform_blocks}\n      want ${want.uniform_blocks}'
	}
	if got.views != want.views {
		out << 'views\n      got  ${got.views}\n      want ${want.views}'
	}
	if got.samplers != want.samplers {
		out << 'samplers\n      got  ${got.samplers}\n      want ${want.samplers}'
	}
	if got.pairs != want.pairs {
		out << 'pairs\n      got  ${got.pairs}\n      want ${want.pairs}'
	}
	return out
}

fn check(j Job) string {
	src := read_gen(j.base + '.glsl')
	if src == '' {
		return '${j.base}: composed source missing'
	}
	progs := shader.parse_reflection(read_gen(j.yaml)) or { return '${j.base}: ${err}' }
	got := compile.compile(src, j.dialect, j.base + '.glsl') or { return '${j.base}: ${err}' }
	if got.len != progs.len {
		return '${j.base}: ${got.len} programs, sokol-shdc ${progs.len}'
	}
	mut msgs := []string{}
	for i, p in progs {
		want := shader.ShaderVariant{
			...p.variant
			vertex:   shader.StageFunc{
				...p.variant.vertex
				source: read_gen(j.vertex)
			}
			fragment: shader.StageFunc{
				...p.variant.fragment
				source: read_gen(j.fragmnt)
			}
		}
		d := diff(got[i], want)
		if d.len > 0 {
			msgs << '${j.base} (${p.variant.program}): ${d.join('; ')}'
		}
	}
	return msgs.join('\n')
}

fn run_chunk(jobs []Job) []string {
	mut fails := []string{}
	for j in jobs {
		m := check(j)
		if m != '' {
			fails << m
		}
	}
	return fails
}

fn main() {
	if '--no-build' !in os.args {
		build_reference() or {
			eprintln('shader_parity: ${err}')
			exit(2)
		}
	}
	mut dialects := []shader.Dialect{}
	for name in arg_values('--dialect') {
		dialects << shader.dialect_from(name) or {
			eprintln('shader_parity: unknown dialect `${name}`')
			exit(2)
		}
	}
	if dialects.len == 0 {
		dialects = shader.all_dialects()
	}
	filter := arg_values('--filter')[0] or { '' }
	limit := (arg_values('--limit')[0] or { '0' }).int()
	mut jobs := []Job{}
	for d in dialects {
		jobs << jobs_for(d, filter, limit) or {
			eprintln('shader_parity: ${d}: ${err} (drop --no-build)')
			exit(2)
		}
	}
	n := if os.getenv('VJOBS') != '' { os.getenv('VJOBS').int() } else { runtime.nr_jobs() }
	threads := if n < 1 { 1 } else { n }
	chunk := (jobs.len + threads - 1) / threads
	mut ts := []thread []string{}
	for start := 0; start < jobs.len; start += chunk {
		end := if start + chunk < jobs.len { start + chunk } else { jobs.len }
		ts << spawn run_chunk(jobs[start..end])
	}
	mut fails := []string{}
	for t in ts {
		fails << t.wait()
	}
	if fails.len > 0 {
		for f in fails[..if fails.len < 10 { fails.len } else { 10 }] {
			println('DIFF ${f}')
		}
		println('FAIL ${fails.len} of ${jobs.len} variants differ from sokol-shdc')
		exit(1)
	}
	println('ok   ${jobs.len} variants equal to sokol-shdc (${dialects.map(it.str()).join(', ')})')
}
