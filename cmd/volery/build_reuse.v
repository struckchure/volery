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
	mut paths := files.clone()
	paths.sort()
	mut entries := command.clone()
	for i, path in paths {
		if i > 0 && path == paths[i - 1] {
			continue
		}
		entries << path
		entries << file_digest(path)!
	}
	return sha256.hexhash(json2.encode(entries))
}

fn receipt_matches(path string, inputs string, binary string) bool {
	if !os.is_executable(binary) || os.is_link(binary) || os.is_link(path) {
		return false
	}
	receipt := json2.decode[BuildReceipt](os.read_file(path) or { return false }) or {
		return false
	}
	return receipt.inputs == inputs && receipt.binary == (file_digest(binary) or { return false })
}

// Probe with the same compiler, native toolchain and flags as the actual
// build. V resolves the dependency graph without specializing generics.
// Re-run the probe on each hit candidate, so new files, imports and embeds
// aren't invisible to the previous build's receipt.
fn (c &Ctx) reuse_inputs(o Opts, p Program) !ReuseInputs {
	c.require_project_pin()!
	if !o.has('--no-setup') && os.is_file(os.join_path(c.engine, '.gitmodules')) {
		code, output := c.capture(['git', '-C', c.engine, 'submodule', 'status', '--recursive'])
		if code != 0 || missing_submodules(output, true)!.len != 0 {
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
	clang := c.probe(['/usr/bin/xcrun', '--sdk', 'macosx', '--find', 'clang'])!
	ld := c.probe(['/usr/bin/xcrun', '--sdk', 'macosx', '--find', 'ld'])!
	sdk := c.probe(['/usr/bin/xcrun', '--sdk', 'macosx', '--show-sdk-path'])!
	xcode := c.probe(['/usr/bin/xcodebuild', '-version'])!
	args := reuse_compile_args(o)
	// Resolve `volery.*` to this engine, as every other compile does.
	probe_code, probe_output := capture_in([v, ...args, '-print-watched-files', c.rel(p.path)],
		25 * time.second, c.root, c.compiler_env({}))
	if probe_code != 0 || probe_output.trim_space() == '' {
		return error('could not verify ${v} inputs')
	}
	report := probe_output.trim_space()
	mut files := [v, '/usr/bin/clang', clang, ld, os.join_path(sdk, 'SDKSettings.json'),
		os.join_path(c.root, '.v-version'), os.join_path(c.engine, '.v-version')]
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
	watched := report.split_into_lines()
	if !watched.any(os.file_ext(it) == '.v') {
		return error('dependency report contains no V sources')
	}
	mut dirs := map[string]bool{}
	engine_root := os.real_path(c.engine) + os.path_separator
	vlib_root := os.real_path(os.join_path(os.dir(v), 'vlib')) + os.path_separator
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
	// Build metadata can change the meaning of an otherwise identical list
	// of source paths (module roots, versions and project configuration).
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
	files << watched
	mut identity := ['volery-desktop-reuse-v1', c.root, c.engine, p.path, sdk, xcode, ...args]
	// Keep only the digest in the receipt, not the environment or paths.
	identity << reuse_environment(os.environ())
	return ReuseInputs{v, reuse_snapshot(identity, files)!}
}

// Variables that describe the shell session, not the build. Every command
// runs from the project root, so the caller's directory does not matter.
const session_env_names = ['_', 'PWD', 'OLDPWD', 'SHLVL', 'COLUMNS', 'LINES', 'WINDOWID',
	'SECURITYSESSIONID', 'SSH_AUTH_SOCK', 'SSH_CLIENT', 'SSH_CONNECTION', 'SSH_TTY', 'TMUX', 'TMUX_PANE',
	'STY', 'TERM_SESSION_ID', 'ITERM_SESSION_ID', 'SHELL_SESSION_ID', 'WT_SESSION',
	'VSCODE_IPC_HOOK_CLI', 'VSCODE_GIT_IPC_HANDLE']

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
	mut args := ['-nocache', '-cc', '/usr/bin/clang']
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
	code := c.run([inputs.v, ...reuse_compile_args(o), '-o', c.rel(staged), c.rel(p.path)], RunOpts{
		timeout: setup_timeout
		env:     c.compiler_env({})
	})!
	if code != 0 {
		return code
	}
	after := c.reuse_inputs(o, p) or { ReuseInputs{} }
	if after.key == inputs.key {
		if binary := file_digest(staged) {
			os.write_file(staged_stamp, json2.encode(BuildReceipt{inputs.key, binary})) or {}
		}
	}
	os.mv(staged, exe)!
	if os.is_file(staged_stamp) {
		os.mv(staged_stamp, stamp) or {}
	}
	return 0
}
