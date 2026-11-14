module toolchain

import json2
import os
import time

fn project_root() string {
	return os.real_path(os.join_path(os.dir(@FILE), '..', '..'))
}

// All fixture writes stay in this checkout, not in the installed compiler tree.
fn fixture() !string {
	root := project_root()
	dir := os.join_path(root, '.cache', 'toolchain-tests',
		'${os.getpid()}-${time.now().unix_nano()}')
	os.mkdir_all(os.join_path(dir, 'tools', 'compiler-patches'))!
	for path in ['.v-version', '.v-toolchain.json', patch_path] {
		os.cp(os.join_path(root, path), os.join_path(dir, path))!
	}
	return dir
}

fn installed_support_snapshot(base string) !map[string]string {
	mut hashes := map[string]string{}
	for path in [gc_path, windows_gc_object, windows_atomic_object] {
		input := os.join_path(os.dir(base), path)
		hashes[path] = if os.is_file(input) { digest(input)! } else { '' }
	}
	return hashes
}

fn test_manifest_and_patch_are_exact() {
	root := project_root()
	assert read_manifest(root)! == digest(os.join_path(root, '.v-toolchain.json'))!
	assert digest(os.join_path(root, patch_path))! == approved_patch
	assert same_sources(source_hashes)
	assert !same_sources(map[string]string{})
	assert cache_key('windows-x86_64', 'gcc', 'manifest').len == 64
	assert cache_key('linux-x86_64', 'cc', 'manifest') != cache_key('linux-x86_64', 'clang', 'manifest')
	assert cache_key('linux-x86_64', 'cc', 'manifest') != cache_key('macos-arm64', 'cc', 'manifest')
	assert cache_key('linux-x86_64', 'cc', 'manifest') != cache_key('linux-x86_64', 'cc', 'changed')
}

fn test_environment_isolation_respects_platform_case_rules() {
	input := {
		'VFLAGS':                 '-gc none'
		'vflags':                 '-d injected'
		'Git_Dir':                '/unexpected'
		'PATH':                   '/normal'
		'gIt_CoNfIg_GlObAl':      '/unexpected/config'
		'git_config_nosystem':    '0'
		'Git_No_Replace_Objects': '0'
		'git_terminal_prompt':    '1'
		'v_macos_v3_no_fallback': '0'
	}
	windows := isolated_environment(input, true)
	assert windows == {
		'PATH': '/normal'
	}
	posix := isolated_environment(input, false)
	assert 'VFLAGS' !in posix
	assert posix['vflags'] == '-d injected'
	assert posix['Git_Dir'] == '/unexpected'
	assert posix['PATH'] == '/normal'
	assert input.len == 9
}

fn test_diagnostic_retention_is_bounded() {
	assert retain_output('a'.repeat(65530), 'b'.repeat(100)).len == 65536
	assert retain_output('a'.repeat(65536), 'more') == 'a'.repeat(65536)
	assert retain_output('', 'small') == 'small'
}

fn test_platform_and_literal_cc_rules() {
	assert normalized_machine('AMD64')! == 'x86_64'
	assert normalized_machine('ARM64')! == 'arm64'
	assert normalized_machine('aarch64')! == 'arm64'
	assert validate_cc(r'C:\Program Files\GCC\bin\gcc.exe', true)! == r'C:\Program Files\GCC\bin\gcc.exe'
	assert validate_cc('gcc', true)! == 'gcc'
	assert runtime_paths('linux-x86_64', 'cc') == [gc_path]
	assert runtime_paths('windows-x86_64', 'gcc') == [windows_gc_object]
	assert runtime_paths('windows-arm64', 'msvc') == [windows_gc_object, windows_atomic_object]
	assert runtime_paths('windows-x86_64', 'tinyc') == [gc_path]
	for invalid in ['gcc -O2', 'gcc&echo', 'gcc\ninjected', '-gcc'] {
		if _ := validate_cc(invalid, true) {
			assert false, 'invalid CC accepted: ${invalid}'
		}
	}
}

fn test_reject_patch_and_base_tamper_before_bootstrap() {
	root := fixture()!
	defer { os.rmdir_all(root) or {} }
	os.write_file(os.join_path(root, patch_path), 'not the approved patch\n')!
	if _ := read_manifest(root) {
		assert false, 'tampered patch accepted'
	}
	os.cp(os.join_path(project_root(), patch_path), os.join_path(root, patch_path))!
	os.write_file(os.join_path(root, '.v-version'), 'not-approved\n')!
	if _ := read_manifest(root) {
		assert false, 'mismatched base accepted'
	}
}

fn test_ignored_directory_inventory_expands_to_exact_owned_files() {
	root := fixture()!
	defer { os.rmdir_all(root) or {} }
	os.mkdir_all(os.join_path(root, 'thirdparty', 'tcc', 'lib'))!
	os.write_file(os.join_path(root, gc_path), 'owned runtime fixture')!
	check_untracked_entry(root, 'thirdparty/tcc/', [gc_path])!
	os.write_file(os.join_path(root, 'thirdparty', 'tcc', 'injected.v'),
		'module injected\n')!
	if _ := check_untracked_entry(root, 'thirdparty/tcc/', [gc_path]) {
		assert false, 'an allowed runtime archive must not authorize its directory'
	}
}

// DEFINITION ONLY until the lead grants a native/toolchain slot.
// Explicit opt-in prevents normal repository unit tests from fetching/building V.
fn test_isolated_build_cache_hit_binary_tamper_and_failure() {
	if os.getenv('VOLERY_TOOLCHAIN_INTEGRATION') != '1' {
		eprintln('skip toolchain integration (set VOLERY_TOOLCHAIN_INTEGRATION=1 only with a scheduler slot)')
		return
	}
	base := os.real_path(os.getenv('VOLERY_TOOLCHAIN_BASE_V'))
	assert os.is_file(base), 'VOLERY_TOOLCHAIN_BASE_V must identify the normal approved base executable'
	root := fixture()!
	defer { os.rmdir_all(root) or {} }
	base_hash := digest(base)!
	input_support := installed_support_snapshot(base)!
	binary := resolve(root, base)!
	receipt := os.join_path(os.dir(binary), 'receipt.json')
	receipt_hash := digest(receipt)!
	binary_hash := digest(binary)!
	// Cache-hit must not rebuild or rewrite its receipt.
	assert resolve(root, base)! == binary
	assert resolve(root, binary)! == binary
	assert digest(binary)! == binary_hash
	assert digest(receipt)! == receipt_hash
	assert digest(base)! == base_hash
	assert installed_support_snapshot(base)! == input_support
	// The isolated compiler must compile/run a normal GC-enabled program.
	hello := os.join_path(root, 'hello.v')
	os.write_file(hello, "fn main() { println('isolated-gc-ok') }\n")!
	log := os.join_path(root, 'integration.log')
	assert (command([binary, '-nocache', '-cc', compiler_cc()!, 'run', hello],
		root, log, 120)!).trim_space() == 'isolated-gc-ok'
	// Inventory includes ignored files as well as ordinary untracked sources.
	cache := os.dir(binary)
	for path in ['injected.v', '.cache/injected.v'] {
		injected := os.join_path(cache, path)
		os.mkdir_all(os.dir(injected))!
		os.write_file(injected, 'module main\n')!
		if _ := resolve(root, base) {
			assert false, 'untracked/ignored source injection accepted: ${path}'
		}
		os.rm(injected)!
	}
	// Even when called by the authorized patched compiler, never execute a
	// receipted bootstrap path whose digest is wrong.
	original_receipt := os.read_file(receipt)!
	r := json2.decode[Receipt](original_receipt)!
	sentinel := os.join_path(root, 'unexpected-bootstrap-execution')
	untrusted := os.join_path(root, 'untrusted-bootstrap')
	os.write_file(untrusted, '#!/bin/sh\nprintf executed > ${os.quoted_path(sentinel)}\n')!
	os.chmod(untrusted, 0o755)!
	bad := Receipt{
		...r
		bootstrap: untrusted
	}
	os.write_file(receipt, json2.encode(bad, prettify: true))!
	if _ := resolve(root, binary) {
		assert false, 'untrusted receipt bootstrap accepted'
	} else {
		assert err.msg().contains('bootstrap executable changed since receipt')
	}
	assert !os.exists(sentinel), 'receipt bootstrap executed before digest verification'
	os.write_file(receipt, original_receipt)!
	// Every platform-owned runtime file is verified before any version probe.
	for path, _ in r.runtime_support {
		support := os.join_path(cache, path)
		original := os.read_bytes(support)!
		os.chmod(support, 0o644)!
		os.write_file(support, 'tampered runtime support\n')!
		if _ := resolve(root, base) {
			assert false, 'runtime support tamper accepted: ${path}'
		}
		os.write_file(support, original.bytestr())!
		if path == gc_path {
			os.chmod(support, 0o444)!
		}
	}
	// No original-compiler fallback on a corrupt cache.
	os.write_file(binary, 'tampered binary\n')!
	if _ := resolve(root, base) {
		assert false, 'binary tamper accepted'
	}
	// Invalid CC forces a bounded failure in a distinct identity; no receipt
	// can authorize its partial build, and a retry must reject that directory.
	failed_root := fixture()!
	defer { os.rmdir_all(failed_root) or {} }
	old_cc := os.getenv_opt('CC')
	defer {
		if value := old_cc {
			os.setenv('CC', value, true)
		} else {
			os.unsetenv('CC')
		}
	}
	os.setenv('CC', '/volery-toolchain-test-missing-cc', true)
	if _ := resolve(failed_root, base) {
		assert false, 'missing C compiler unexpectedly built V'
	}
	failed_cache := os.join_path(failed_root, '.cache', 'toolchains', 'v',
		cache_key(platform_id()!, compiler_cc()!, read_manifest(failed_root)!))
	assert !os.exists(os.join_path(failed_cache, 'receipt.json'))
	if _ := resolve(failed_root, base) {
		assert false, 'partial build accepted'
	}
	assert digest(base)! == base_hash
	assert installed_support_snapshot(base)! == input_support
}
