// The only compiler adoption boundary. No environment marker authorizes a compiler.
module toolchain

import crypto.sha256
import json2
import os
import time

#include "@DIR/cancel.h"

fn C.volery_toolchain_cancel_set(int)
fn C.volery_toolchain_cancel_get() int
fn C.volery_toolchain_forward(int, int)

fn cancel_signal(signal os.Signal) {
	C.volery_toolchain_cancel_set(int(signal))
}

const approved_base = '49692e6f06996d96628682c156ac9aa5748f382b'
const approved_patch = 'ee4cd75a8d02fcbdbd1e2fca142b082c9d7bcc91a1565aeccd0e20f06242cf62'
const patch_path = 'tools/compiler-patches/49692e6f-generic-fixes.patch'
const gc_path = 'thirdparty/tcc/lib/libgc.a'
const windows_gc_object = 'thirdparty/libgc/gc.o'
const windows_atomic_object = 'thirdparty/libatomic_ops/atomic_ops.o'
const source_hashes = {
	'vlib/v/transform/monomorphize.v': '3ed8035c43a7f1b31a5871da0e2dbfff5fb10f3941587a6f7297db8afb3e6a7d'
	'vlib/v/transform/fn.v':           '9db3d59f769542a0595fd32ae28da304a4805c56c5a2f8a5cbeb1bc9fcb6599b'
	'vlib/v/types/checker_tail.v':     '493c94d3674e1575f8505b19f3e52f4a62acc33f38857213b6be5d686b3cec0a'
	'vlib/v/markused/markused.v':      '0d7ade12ab6884a5a6200c128578c154f5ff20cc766a4cfc536b325a74ec3221'
}

struct Manifest {
	schema          int
	repository      string
	base_commit     string
	patch           string
	patch_sha256    string
	patched_sources map[string]string
}

struct Receipt {
	schema           int
	manifest_sha256  string
	base_commit      string
	patch_sha256     string
	patched_sources  map[string]string
	bootstrap        string
	bootstrap_sha256 string
	binary_sha256    string
	runtime_support  map[string]string
	platform         string
	cc               string
	flags            []string
}

// digest returns the SHA256 of a file's complete byte contents.
pub fn digest(path string) !string {
	return sha256.sum256(os.read_bytes(path)!).hex()
}

fn require(ok bool, message string) ! {
	if !ok {
		return error(message)
	}
}

fn same_sources(actual map[string]string) bool {
	if actual.len != source_hashes.len {
		return false
	}
	for path, expected in source_hashes {
		if actual[path] != expected {
			return false
		}
	}
	return true
}

fn read_manifest(root string) !string {
	text := os.read_file(os.join_path(root, '.v-toolchain.json'))!
	m := json2.decode[Manifest](text)!
	require(m.schema == 1 && m.repository == 'https://github.com/vlang/v'
		&& m.base_commit == approved_base && m.patch == patch_path
		&& m.patch_sha256 == approved_patch && same_sources(m.patched_sources),
		'unsupported .v-toolchain.json; compiler approval must be explicit')!
	require((os.read_file(os.join_path(root, '.v-version'))!).trim_space() == approved_base,
		'.v-version must remain the approved base')!
	require(digest(os.join_path(root, patch_path))! == approved_patch,
		'tracked compiler patch SHA256 mismatch')!
	return sha256.hexhash(text)
}

fn compiler_cc() !string {
	value := os.getenv_opt('CC') or { if os.user_os() == 'windows' { 'gcc' } else { 'cc' } }
	return validate_cc(value, os.user_os() == 'windows')
}

fn validate_cc(value string, windows bool) !string {
	// One literal executable argument, never flags, shell syntax or a command line.
	require(value != '' && !value.starts_with('-') && value == value.trim_space(),
		'CC must be one executable argument (default: cc)')!
	for c in value.bytes() {
		require((c >= `a` && c <= `z`) || (c >= `A` && c <= `Z`) || (c >= `0` && c <= `9`)
			|| c in [`/`, `.`, `_`, `-`, `+`] || (windows && c in [`:`, `\\`, ` `]),
			'CC must be a literal executable path, without shell syntax or control characters')!
	}
	if value.contains(' ') {
		require(windows && (value.starts_with('\\\\') || (value.len > 2 && value[1] == `:`
			&& value[2] in [`\\`, `/`])),
			'CC containing spaces must be an absolute Windows executable path, not command-line flags')!
	}
	return value
}

fn normalized_machine(value string) !string {
	machine := value.to_lower()
	if machine in ['amd64', 'x86_64'] {
		return 'x86_64'
	}
	if machine in ['arm64', 'aarch64'] {
		return 'arm64'
	}
	return error('unsupported V bootstrap architecture: ${value}')
}

fn platform_id() !string {
	name := os.user_os()
	require(name in ['macos', 'linux', 'windows'], 'unsupported V bootstrap OS: ${name}')!
	// os.uname on Windows shells out to cmd for unrelated version fields.
	// Use its same architecture input without creating an unbounded subprocess.
	raw_machine := if name == 'windows' {
		os.getenv('PROCESSOR_ARCHITECTURE')
	} else {
		os.uname().machine
	}
	machine := normalized_machine(raw_machine)!
	return '${name}-${machine}'
}

fn binary_name() string {
	return if os.user_os() == 'windows' { 'v_patched.exe' } else { 'v_patched' }
}

fn runtime_paths(platform string, cc string) []string {
	if !platform.starts_with('windows-') {
		return [gc_path]
	}
	compiler := cc.replace('\\', '/').all_after_last('/').to_lower().trim_string_right('.exe')
	if compiler in ['tinyc', 'tcc'] {
		return [gc_path]
	}
	if compiler in ['msvc', 'cl'] {
		return [windows_gc_object, windows_atomic_object]
	}
	return [windows_gc_object]
}

fn cache_key(platform string, cc string, manifest_hash string) string {
	// Keep checkout paths short on Windows; full identities remain in the receipt.
	identity := 'base=${approved_base}\npatch=${approved_patch}\nplatform=${platform}\ncc=${cc}\nflags=-nocache,-cc\nmanifest=${manifest_hash}'
	return sha256.hexhash(identity)
}

fn isolated_environment(input map[string]string, windows bool) map[string]string {
	mut env := input.clone()
	for key, _ in input {
		name := if windows { key.to_upper() } else { key }
		if name in ['GIT_DIR', 'GIT_WORK_TREE', 'GIT_INDEX_FILE', 'GIT_OBJECT_DIRECTORY',
			'GIT_ALTERNATE_OBJECT_DIRECTORIES', 'GIT_CONFIG', 'GIT_CONFIG_COUNT',
			'GIT_CONFIG_PARAMETERS', 'GIT_SSH', 'GIT_SSH_COMMAND', 'GIT_PROXY_COMMAND', 'VFLAGS',
			'VEXE', 'VROOT', 'GIT_CONFIG_GLOBAL', 'GIT_CONFIG_NOSYSTEM', 'GIT_NO_REPLACE_OBJECTS',
			'GIT_TERMINAL_PROMPT', 'V_MACOS_V3_NO_FALLBACK'] {
			env.delete(key)
		}
	}
	return env
}

fn retain_output(output string, block string) string {
	remaining := 65536 - output.len
	if remaining <= 0 {
		return output
	}
	length := if block.len < remaining { block.len } else { remaining }
	return output + block[..length]
}

fn taskkill_path() !string {
	system := os.getenv('SystemRoot')
	require(system != '' && os.is_abs_path(system), 'Windows bootstrap requires absolute SystemRoot for taskkill')!
	path := os.real_path(os.join_path(system, 'System32', 'taskkill.exe'))
	require(os.is_file(path), 'Windows process-tree cleanup prerequisite missing: ${path}')!
	return path
}

// Do not use Process.signal_pgkill on Windows: it terminates only the parent
// after CtrlBreak. taskkill is passed literal argv and has its own bounded wait.
fn terminate_tree(mut p os.Process, log string) ! {
	defer {
		if p.is_alive() {
			p.signal_kill()
		}
		p.wait()
	}
	$if windows {
		if p.pid > 0 {
			mut file := os.open_append(log)!
			defer { file.close() }
			path := taskkill_path()!
			mut killer := os.new_process(path)
			killer.set_args(['/PID', p.pid.str(), '/T', '/F'])
			file.writeln('\nargv: ${path} /PID ${p.pid} /T /F')!
			killer.set_redirect_stdio_merged()
			killer.run()
			defer {
				if killer.is_alive() {
					killer.signal_kill()
					killer.wait()
				}
				killer.close()
			}
			start := time.now()
			for {
				block := killer.stdout_read()
				if block != '' {
					file.write_string(block)!
				}
				if !killer.is_alive() {
					break
				}
				if time.since(start) > 10 * time.second {
					killer.signal_kill()
					killer.wait()
					p.signal_kill()
					p.wait()
					return error('Windows taskkill timed out after 10s; tree cleanup incomplete; see ${log}')
				}
				time.sleep(10 * time.millisecond)
			}
			killer.wait()
			for {
				require(time.since(start) <= 10 * time.second, 'Windows taskkill output drain timed out; see ${log}')!
				block := killer.stdout_read()
				if block == '' {
					break
				}
				file.write_string(block)!
			}
			if killer.code != 0 {
				return error('Windows taskkill failed (${killer.code}); tree cleanup incomplete; see ${log}')
			}
		}
	} $else {
		C.volery_toolchain_forward(p.pid, 9)
	}
}

// Literal argv, bounded runtime, process-group cancellation, and a persistent log.
// Pipes are drained while the child runs so verbose compiler output cannot deadlock.
fn command(args []string, cwd string, log string, seconds int) !string {
	require(C.volery_toolchain_cancel_get() == 0, 'toolchain cancelled before child launch; see ${log}')!
	$if windows {
		taskkill_path()!
	}
	mut file := os.open_append(log)!
	defer { file.close() }
	file.writeln('\nargv: ${args}\ncwd: ${cwd}')!
	mut p := os.new_process(args[0])
	p.set_args(args[1..])
	p.set_work_folder(cwd)
	mut env := isolated_environment(os.environ(), os.user_os() == 'windows')
	env['GIT_TERMINAL_PROMPT'] = '0'
	env['GIT_CONFIG_NOSYSTEM'] = '1'
	env['GIT_CONFIG_GLOBAL'] = git_devnull
	env['GIT_NO_REPLACE_OBJECTS'] = '1'
	env['V_MACOS_V3_NO_FALLBACK'] = '1'
	p.set_environment(env)
	p.use_pgroup = true
	p.set_redirect_stdio_merged()
	p.run()
	mut cleaned := false
	mut finished := false
	defer {
		if !cleaned && (!finished || C.volery_toolchain_cancel_get() != 0) {
			terminate_tree(mut p, log) or { eprintln('FAIL toolchain cleanup: ${err}') }
		}
		p.close()
	}
	start := time.now()
	mut output := ''
	mut truncated := false
	for {
		signal := C.volery_toolchain_cancel_get()
		if signal != 0 {
			C.volery_toolchain_forward(p.pid, signal)
			cleaned = true
			terminate_tree(mut p, log)!
			return error('toolchain cancelled by signal ${signal}; see ${log}')
		}
		block := p.stdout_read()
		if block != '' {
			file.write_string(block)!
			truncated = truncated || output.len + block.len > 65536
			output = retain_output(output, block)
		}
		if time.since(start) > seconds * time.second {
			cleaned = true
			terminate_tree(mut p, log)!
			return error('toolchain command timed out after ${seconds}s; see ${log}')
		}
		if !p.is_alive() {
			break
		}
		time.sleep(10 * time.millisecond)
	}
	p.wait()
	// Nonblocking drain: a descendant holding the pipe cannot cause an unbounded wait.
	for {
		require(C.volery_toolchain_cancel_get() == 0, 'toolchain cancelled during output drain; see ${log}')!
		require(time.since(start) <= seconds * time.second, 'toolchain output drain timed out; see ${log}')!
		block := p.stdout_read()
		if block == '' {
			break
		}
		file.write_string(block)!
		truncated = truncated || output.len + block.len > 65536
		output = retain_output(output, block)
	}
	finished = true
	require(p.code == 0, 'toolchain command failed (${p.code}): ${args}; see ${log}\n${output}')!
	if truncated {
		// Parsed Git/version output must not appear complete after truncation.
		// Build callers ignore successful output; their full stream stays logged.
		return '[toolchain output exceeded 64 KiB; see ${log}]'
	}
	return output
}

// git_devnull is the null device as git spells it on every platform: Git for
// Windows maps `/dev/null` to NUL itself, but cannot open `\\.\nul`
// (os.path_devnull there), which failed `git init` in Windows CI.
const git_devnull = '/dev/null'

fn git(args []string, cwd string, log string) !string {
	mut argv := ['git', '-c', 'core.hooksPath=${git_devnull}', '-c', 'core.fsmonitor=false', '-c',
		'core.attributesFile=${git_devnull}', '-c', 'core.longpaths=true']
	argv << args
	return command(argv, cwd, log, 180)
}

fn check_base(bootstrap string, cwd string, log string) ! {
	require(os.is_abs_path(bootstrap) && os.is_file(bootstrap), 'bootstrap executable missing: ${bootstrap}')!
	version := (command([bootstrap, 'version'], cwd, log, 30)!).trim_space()
	hash := version.all_after_last(' ')
	require(version.starts_with('V ') && hash.len >= 7 && approved_base.starts_with(hash),
		'unsupported bootstrap V: ${version}; expected ${approved_base}')!
}

fn check_untracked_entry(cache string, relative string, allowed []string) ! {
	path := relative.trim_right('/')
	require(path != '' && !os.is_abs_path(path) && '..' !in path.split('/'),
		'invalid compiler inventory path: ${relative}')!
	full := os.join_path(cache, path)
	require(!os.is_link(full), 'isolated compiler has an unexpected symlink: ${path}')!
	if os.is_dir(full) {
		// Git collapses wholly ignored directories. Expand them to exact files;
		// an allowlisted GC archive must not authorize its containing directory.
		for name in os.ls(full)! {
			check_untracked_entry(cache, '${path}/${name}', allowed)!
		}
		return
	}
	require(path in allowed,
		'isolated compiler has unexpected untracked/ignored file: ${path}')!
}

fn check_sources(cache string, allowed []string, log string) ! {
	head := (git(['rev-parse', 'HEAD'], cache, log)!).trim_space()
	require(head == approved_base, 'isolated compiler HEAD is not the approved base')!
	// Compare against HEAD, not the index; staged changes cannot hide modifications.
	changed := (git(['diff', '--no-ext-diff', '--name-only', 'HEAD', '--'], cache, log)!).trim_space()
	mut names := changed.split_into_lines()
	names.sort()
	mut expected := source_hashes.keys()
	expected.sort()
	require(names == expected, 'isolated compiler tracked diff must contain only the approved two files')!
	// A staged tree is never part of this bootstrap protocol.
	git(['diff', '--cached', '--quiet', '--exit-code'], cache, log)!
	for path, hash in source_hashes {
		require(digest(os.join_path(cache, path))! == hash, 'isolated source hash mismatch: ${path}')!
	}
	// No exclusions: unlike --exclude-standard this includes ignored files.
	inventory := git(['ls-files', '--others', '-z'], cache, log)!
	for path in inventory.split('\x00') {
		if path != '' {
			check_untracked_entry(cache, path, allowed)!
		}
	}
}

fn validate(cache string, manifest_hash string, platform string, cc string, caller string, log string) !Receipt {
	r := json2.decode[Receipt](os.read_file(os.join_path(cache, 'receipt.json'))!)!
	require(r.schema == 1 && r.manifest_sha256 == manifest_hash && r.base_commit == approved_base
		&& r.patch_sha256 == approved_patch && same_sources(r.patched_sources)
		&& r.platform == platform && r.cc == cc && r.flags == ['-nocache', '-cc', cc],
		'compiler receipt does not match the approved manifest/platform/CC')!
	binary := os.join_path(cache, binary_name())
	require(r.bootstrap == os.real_path(r.bootstrap) && binary == os.real_path(binary)
		&& (caller == r.bootstrap || caller == binary),
		'checker caller is neither the canonical receipted bootstrap nor patched compiler')!
	require(digest(r.bootstrap)! == r.bootstrap_sha256, 'bootstrap executable changed since receipt')!
	expected_runtime := runtime_paths(platform, cc)
	require(r.runtime_support.len == expected_runtime.len, 'runtime receipt has unexpected owned-file count')!
	for path in expected_runtime {
		require(path in r.runtime_support, 'runtime receipt missing expected owned file: ${path}')!
	}
	mut allowed := [binary_name(), 'receipt.json']
	allowed << expected_runtime
	check_sources(cache, allowed, log)!
	require(digest(binary)! == r.binary_sha256, 'patched binary SHA256 mismatch')!
	for path, hash in r.runtime_support {
		require(digest(os.join_path(cache, path))! == hash, 'runtime support SHA256 mismatch: ${path}')!
	}
	if gc_path in expected_runtime {
		require(digest(os.join_path(os.dir(r.bootstrap), gc_path))! == r.runtime_support[gc_path],
			'bootstrap runtime GC archive changed since receipt')!
	}
	// Execute only the known caller and verified binary, never an arbitrary
	// receipt path. Authorization and every digest check precede execution.
	check_base(caller, cache, log)!
	if caller != binary {
		check_base(binary, cache, log)!
	}
	return r
}

// resolve returns only a fully validated absolute compiler path. Existing invalid
// caches are errors, not permission to rebuild or fall back to the installed V.
pub fn resolve(root string, current string) !string {
	C.volery_toolchain_cancel_set(0)
	previous_int := os.signal_opt(.int, cancel_signal)!
	defer { os.signal_opt(.int, previous_int) or {} }
	previous_term := os.signal_opt(.term, cancel_signal)!
	defer { os.signal_opt(.term, previous_term) or {} }
	manifest_hash := read_manifest(root)!
	platform := platform_id()!
	cc := compiler_cc()!
	parent := os.join_path(root, '.cache', 'toolchains', 'v')
	os.mkdir_all(parent)!
	cache := os.join_path(parent, cache_key(platform, cc, manifest_hash))
	log := os.join_path(parent, 'operation-${os.getpid()}-${time.now().unix_nano()}.log')
	binary := os.join_path(cache, binary_name())
	caller := os.real_path(current)
	if os.exists(cache) {
		validate(cache, manifest_hash, platform, cc, caller, log)!
		return os.real_path(binary)
	}
	// No waiting on stale locks; the owner/scheduler must resolve them.
	lock_dir := cache + '.lock'
	os.mkdir(lock_dir) or { return error('compiler bootstrap locked at ${lock_dir}; no wait/retry: ${err}') }
	defer { os.rmdir(lock_dir) or {} }
	require(!os.exists(cache), 'compiler cache appeared while taking lock; rerun explicitly')!
	check_base(caller, root, log)!
	bootstrap_hash := digest(caller)!
	expected_runtime := runtime_paths(platform, cc)
	archive := os.join_path(os.dir(caller), gc_path)
	mut copied_runtime := []string{}
	mut archive_hash := ''
	if gc_path in expected_runtime {
		require(os.is_file(archive),
			'bootstrap runtime support missing: ${archive}; install the normal base V platform libgc archive first')!
		archive_hash = digest(archive)!
		copied_runtime << gc_path
	}
	// Build at the final path: V embeds @VMODROOT, so relocating a built
	// checkout is unsafe. Receipt-last publication is deliberately fail-closed:
	// partial directories are rejected, never reused/repaired automatically.
	os.mkdir(cache)!
	git(['init', '--quiet', cache], root, log)!
	git(['fetch', '--quiet', '--no-tags', '--depth=1', 'https://github.com/vlang/v', approved_base], cache, log)!
	git(['checkout', '--quiet', '--detach', approved_base], cache, log)!
	require((git(['rev-parse', 'HEAD'], cache, log)!).trim_space() == approved_base, 'fetched wrong compiler base')!
	git(['apply', '--check', os.join_path(root, patch_path)], cache, log)!
	git(['apply', os.join_path(root, patch_path)], cache, log)!
	check_sources(cache, []string{}, log)!
	if gc_path in expected_runtime {
		target_gc := os.join_path(cache, gc_path)
		os.mkdir_all(os.dir(target_gc))!
		os.cp(archive, target_gc)!
		os.chmod(target_gc, 0o444)!
		require(digest(target_gc)! == archive_hash, 'GC archive copy hash mismatch')!
	}
	check_sources(cache, copied_runtime, log)!
	// cmd/v builds without GC itself; do not change GC semantics for programs.
	command([caller, '-nocache', '-cc', cc, '-o', binary, os.join_path(cache, 'cmd', 'v')], cache, log, 900)!
	require(digest(caller)! == bootstrap_hash, 'bootstrap changed during build')!
	binary_hash := digest(binary)!
	mut allowed := [binary_name()]
	allowed << copied_runtime
	check_sources(cache, allowed, log)!
	if platform.starts_with('windows-') {
		// Generate only the platform-owned GC objects from this pinned checkout.
		// Source/output live outside the compiler tree, so the inventory stays exact.
		probe := os.join_path(parent, 'probe-${os.getpid()}-${time.now().unix_nano()}')
		os.mkdir(probe)!
		source := os.join_path(probe, 'main.v')
		os.write_file(source, 'fn main() { values := [1, 2, 3]; println(values) }\n')!
		command([binary, '-nocache', '-cc', cc, '-o', os.join_path(probe, 'runtime_probe.exe'),
			source], probe, log, 900)!
		require(digest(binary)! == binary_hash, 'patched binary changed during runtime priming')!
	}
	allowed = [binary_name()]
	allowed << expected_runtime
	check_sources(cache, allowed, log)!
	mut runtime_hashes := map[string]string{}
	for path in expected_runtime {
		runtime_hashes[path] = digest(os.join_path(cache, path))!
	}
	if gc_path in expected_runtime {
		require(runtime_hashes[gc_path] == archive_hash, 'runtime GC archive changed during build')!
	}
	r := Receipt{
		schema:           1
		manifest_sha256:  manifest_hash
		base_commit:      approved_base
		patch_sha256:     approved_patch
		patched_sources:  source_hashes
		bootstrap:        caller
		bootstrap_sha256: bootstrap_hash
		binary_sha256:    binary_hash
		runtime_support:  runtime_hashes
		platform:         platform
		cc:               cc
		flags:            ['-nocache', '-cc', cc]
	}
	os.write_file(os.join_path(cache, 'receipt.json'), json2.encode(r, prettify: true))!
	validate(cache, manifest_hash, platform, cc, caller, log)!
	return os.real_path(binary)
}
