module main

import crypto.sha256
import json2
import os
import rand
import time

struct BuildReceipt {
	inputs string
	binary string
}

struct ReuseInputs {
	v   string
	key string
	// The compiler's file list is out of date, so `key` is not known yet:
	// build_with_receipt works it out while the compiler runs.
	pending bool
	base    ReuseBase
}

// ReuseBase is the part of a build's inputs that does not depend on the
// compiler's file list.
struct ReuseBase {
	v     string
	sdk   string
	xcode string
	args  []string
	files []string
}

struct PendingKey {
	key    string
	reason string
}

fn file_digest(path string) !string {
	if !os.is_file(path) {
		return error('not a file: ${path}')
	}
	mut f := os.open(path)!
	defer { f.close() }
	mut hash := sha256.new()
	mut buf := []u8{len: 128 * 1024}
	for {
		n := f.read(mut buf) or {
			if err is os.Eof {
				break
			}
			return err
		}
		if n == 0 {
			break
		}
		hash.write(buf[..n])!
	}
	return hash.sum([]u8{}).hex()
}

fn reuse_snapshot(command []string, files []string) !string {
	mut cache := DigestCache{}
	return reuse_snapshot_cached(command, files, mut cache)
}

fn reuse_snapshot_cached(command []string, files []string, mut cache DigestCache) !string {
	timing := time.new_stopwatch()
	defer {
		trace_timing('hash ${files.len} build inputs', timing)
	}
	mut paths := files.clone()
	paths.sort()
	mut entries := command.clone()
	for i, path in paths {
		if i > 0 && path == paths[i - 1] {
			continue
		}
		entries << path
		entries << cache.digest(path)!
	}
	return sha256.hexhash(json2.encode(entries))
}

fn receipt_matches(path string, inputs string, binary string) bool {
	mut cache := DigestCache{}
	return receipt_matches_cached(path, inputs, binary, mut cache)
}

fn receipt_matches_cached(path string, inputs string, binary string, mut cache DigestCache) bool {
	if !os.is_executable(binary) || os.is_link(binary) || os.is_link(path) {
		return false
	}
	receipt := json2.decode[BuildReceipt](os.read_file(path) or { return false }) or {
		return false
	}
	return receipt.inputs == inputs && receipt.binary == (cache.digest(binary) or { return false })
}

// Probe with the same compiler, native toolchain and flags as the actual
// build. V resolves the dependency graph without specializing generics.
// Re-run the probe on each hit candidate, so new files, imports and embeds
// aren't invisible to the previous build's receipt.
fn (c &Ctx) reuse_inputs(o Opts, p Program, probe bool) !ReuseInputs {
	timing := time.new_stopwatch()
	defer {
		trace_timing('reuse_inputs total', timing)
	}
	base := c.reuse_base(o)!
	mut cache := load_digest_cache(c.cache_path('digests.txt'))
	defer {
		cache.save()
	}
	listing := time.new_stopwatch()
	known := c.watched_cached(base.v, base.args, p, mut cache)
	trace_timing('check the last file list', listing)
	watched := known or {
		if !probe {
			return ReuseInputs{
				v:       base.v
				pending: true
				base:    base
			}
		}
		c.watched_probe(base.v, base.args, p, mut cache)!
	}
	return ReuseInputs{
		v:   base.v
		key: c.reuse_key(base, p, watched, mut cache)!
	}
}

// pending_key is the key of a build whose file list is out of date. It runs
// while the compiler does, so every digest has to describe a file as it was
// before the compiler started: `cache` holds those of the last file list, and
// refuses a file that is not in it and has changed since.
fn (c &Ctx) pending_key(base ReuseBase, p Program, pinned DigestCache) PendingKey {
	timing := time.new_stopwatch()
	defer {
		trace_timing('file list alongside the compiler', timing)
	}
	mut cache := pinned
	defer {
		cache.save()
	}
	watched := c.watched_probe(base.v, base.args, p, mut cache) or {
		return PendingKey{
			reason: err.msg()
		}
	}
	key := c.reuse_key(base, p, watched, mut cache) or {
		return PendingKey{
			reason: err.msg()
		}
	}
	return PendingKey{
		key: key
	}
}

// pin_inputs reads the digests of the inputs that are known before a build:
// the toolchain files, the last file list and the sources beside it.
fn (c &Ctx) pin_inputs(base ReuseBase, p Program) DigestCache {
	timing := time.new_stopwatch()
	defer {
		trace_timing('pin known build inputs', timing)
	}
	mut cache := load_digest_cache(c.cache_path('digests.txt'))
	started := time.now().unix()
	last := c.watched_last(base.v, base.args, p)
	mut files := base.files.clone()
	files << reuse_metadata(last) or { []string{} }
	files << last
	// A new source usually appears in a directory that already has sources.
	own, _ := source_directories(last)
	root := c.root + os.path_separator
	for dir in own {
		if dir == c.root || dir.starts_with(root) {
			for name in os.ls(dir) or { []string{} } {
				if os.file_ext(name) == '.v' {
					files << os.join_path(dir, name)
				}
			}
		}
	}
	for path in files {
		cache.pin(path)
	}
	cache.pinned_at = started
	return cache
}

fn (c &Ctx) reuse_base(o Opts) !ReuseBase {
	timing := time.new_stopwatch()
	defer {
		trace_timing('toolchain and fixed inputs', timing)
	}
	c.require_project_pin()!
	if !o.has('--no-setup') && os.is_file(os.join_path(c.engine, '.gitmodules')) {
		if !c.submodules_settled()! {
			return error('engine submodules require setup')
		}
	}
	for name in ['VFLAGS', 'VOSARGS', 'CC', 'CFLAGS', 'LDFLAGS', 'SDKROOT', 'CPATH', 'C_INCLUDE_PATH',
		'CPLUS_INCLUDE_PATH', 'OBJC_INCLUDE_PATH', 'LIBRARY_PATH', 'PKG_CONFIG_PATH',
		'PKG_CONFIG_LIBDIR', 'DEVELOPER_DIR', 'TOOLCHAINS'] {
		if os.getenv(name) != '' {
			return error('custom build environment: ${name}')
		}
	}
	v := c.probe(['vvm', 'which', '--strict'])!
	tools := c.toolchain()!
	mut files := [v, '/usr/bin/clang', tools.clang, tools.ld,
		os.join_path(tools.sdk, 'SDKSettings.json'), os.join_path(c.root, '.v-version'),
		os.join_path(c.engine, '.v-version')]
	// Some C runtime helpers are emitted by the driver rather than imported
	// by the program. Include vlib's native files even if the probe omits them.
	files << os.walk_ext(os.join_path(os.dir(v), 'vlib'), '.c')
	files << os.walk_ext(os.join_path(os.dir(v), 'vlib'), '.h')
	for table in shader_tables {
		files << os.join_path(c.engine, table)
	}
	for patch in os.glob(os.join_path(c.engine, '.v-patches', '*.patch'))! {
		files << patch
	}
	for line in pin_lines(os.read_file(os.join_path(c.root, '.v-version'))!) {
		if line.starts_with('patch ') {
			path := line['patch '.len..].trim_space()
			files << if os.is_abs_path(path) { path } else { os.join_path(c.root, path) }
		}
	}
	// SDL is linked as a framework, not as a direct file argument.
	sdl_root := os.join_path(c.engine, 'vendor', 'bin', 'sdl3')
	mut frameworks := []string{}
	for version in os.ls(sdl_root)! {
		framework := os.join_path(sdl_root, version, 'macos', 'SDL3.framework', 'SDL3')
		if os.is_file(framework) {
			frameworks << framework
		}
	}
	if frameworks.len == 0 {
		return error('vendored SDL3 framework is missing')
	}
	files << frameworks
	return ReuseBase{
		v:     v
		sdk:   tools.sdk
		xcode: tools.xcode
		args:  reuse_compile_args(o)
		files: files
	}
}

// reuse_metadata lists the build metadata beside the sources in `watched`.
// It can change the meaning of an otherwise identical list of source paths
// (module roots, versions and project configuration).
fn reuse_metadata(watched []string) ![]string {
	mut dirs := map[string]bool{}
	for path in watched {
		if os.file_ext(path) in ['.v', '.vv', '.vsh'] {
			mut dir := os.dir(path)
			for dir != '' && dir !in dirs {
				dirs[dir] = true
				up := os.dir(dir)
				if up == dir {
					break
				}
				dir = up
			}
		}
	}
	mut files := []string{}
	for dir in dirs.keys() {
		for name in ['v.mod', '.vvmrc', '.v.mod.stop'] {
			path := os.join_path(dir, name)
			if os.is_file(path) {
				if name == '.vvmrc' {
					return error('alternate V selection is not supported for reuse')
				}
				files << path
			}
		}
	}
	return files
}

fn (c &Ctx) reuse_key(base ReuseBase, p Program, watched []string, mut cache DigestCache) !string {
	if !watched.any(os.file_ext(it) == '.v') {
		return error('dependency report contains no V sources')
	}
	engine_root := os.real_path(c.engine) + os.path_separator
	vlib_root := os.real_path(os.join_path(os.dir(base.v), 'vlib')) + os.path_separator
	for path in watched {
		if !os.is_abs_path(path) {
			return error('unrecognized dependency report')
		}
		if os.file_ext(path) in ['.v', '.vv', '.vsh'] {
			real := os.real_path(path)
			if !real.starts_with(engine_root) && !real.starts_with(vlib_root)
				&& uses_custom_build_inputs(os.read_file(path)!) {
				return error('custom build inputs are not supported for reuse: ${path}')
			}
		}
	}
	mut files := base.files.clone()
	files << reuse_metadata(watched)!
	files << watched
	mut identity := ['volery-desktop-reuse-v1', c.root, c.engine, p.path, base.sdk, base.xcode,
		...base.args]
	// Keep only the digest in the receipt, not the environment or paths.
	identity << reuse_environment(os.environ())
	return reuse_snapshot_cached(identity, files, mut cache)
}

// Variables that describe the shell session, not the build. Every command
// runs from the project root, so the caller's directory does not matter.
const session_env_names = ['_', 'PWD', 'OLDPWD', 'SHLVL', 'COLUMNS', 'LINES', 'WINDOWID',
	'SECURITYSESSIONID', 'SSH_AUTH_SOCK', 'SSH_CLIENT', 'SSH_CONNECTION', 'SSH_TTY', 'TMUX', 'TMUX_PANE',
	'STY', 'TERM_SESSION_ID', 'ITERM_SESSION_ID', 'SHELL_SESSION_ID', 'WT_SESSION',
	'VSCODE_IPC_HOOK_CLI', 'VSCODE_GIT_IPC_HANDLE', 'VOLERY_TIMINGS']

// reuse_environment lists the environment that is part of a build's identity:
// everything except the session variables, because a program can read any
// variable at compile time with `$env`.
fn reuse_environment(env map[string]string) []string {
	mut keys := env.keys().filter(it !in session_env_names)
	keys.sort()
	mut out := []string{cap: keys.len * 2}
	for key in keys {
		out << key
		out << env[key]
	}
	return out
}

fn uses_custom_build_inputs(source string) bool {
	// The watched-files report does not promise to resolve every native
	// library added by a game. Leave projects with custom C directives on
	// the ordinary build path. Embedded data is in the report and allowed.
	return source.split_into_lines().any(it.trim_space().starts_with('#'))
		|| source.contains('@BUILDDATE') || source.contains('@BUILDTIME')
		|| source.contains('@BUILD_TIMESTAMP')
}

fn (c &Ctx) probe(args []string) !string {
	code, output := c.capture(args)
	if code != 0 || output.trim_space() == '' {
		return error('could not verify ${args[0]} inputs')
	}
	return output.trim_space()
}

fn reuse_compile_args(o Opts) []string {
	// Use the Xcode launcher so clang resolves the active SDK for native
	// objects too. The underlying clang and SDK are fingerprinted above.
	// -parallel-cc compiles the C in units and keeps each unit's object by its
	// text, so after an edit of the program only the units that changed are
	// compiled again (3d_scene: C stage 1.8 s -> 0.5-0.7 s).
	mut args := ['-nocache', '-cc', '/usr/bin/clang', '-parallel-cc']
	if o.gl {
		args << ['-d', 'volery_gl']
	}
	return args
}

fn (c &Ctx) build_with_receipt(o Opts, p Program, exe string, inputs ReuseInputs) !int {
	// Stage each build under a unique name. Even if another build replaces
	// the public output, a receipt can only describe the binary we built.
	token := rand.uuid_v4()
	staged := '${exe}.${token}'
	stamp := '${exe}.receipt.json'
	staged_stamp := '${stamp}.${token}'
	defer {
		os.rm(staged) or {}
		os.rm(staged_stamp) or {}
	}
	// With an out-of-date file list, the compiler and the file list run
	// side by side. The inputs that are already known are read first.
	mut waiting := []thread PendingKey{}
	if inputs.pending {
		waiting << spawn c.pending_key(inputs.base, p, c.pin_inputs(inputs.base, p))
	}
	code := c.run([inputs.v, ...reuse_compile_args(o), '-o', c.rel(staged), c.rel(p.path)], RunOpts{
		timeout: setup_timeout
		env:     c.compiler_env({})
	})!
	mut key := inputs.key
	for found in waiting.wait() {
		key = found.key
		if found.key == '' && code == 0 {
			println('Reuse unavailable: ${found.reason}; the next build will not be reused')
		}
	}
	if code != 0 {
		return code
	}
	if key != '' {
		after := c.reuse_inputs(o, p, true) or { ReuseInputs{} }
		if after.key == key {
			if binary := file_digest(staged) {
				os.write_file(staged_stamp, json2.encode(BuildReceipt{key, binary})) or {}
			}
		} else {
			println('Build inputs changed during the build; the next build will not be reused')
		}
	}
	os.mv(staged, exe)!
	if os.is_file(staged_stamp) {
		os.mv(staged_stamp, stamp) or {}
	}
	return 0
}
