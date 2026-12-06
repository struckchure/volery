module main

import json2
import os
import rand

fn test_reuse_keys_cover_contents_and_resolved_file_set() ! {
	root := os.join_path(os.temp_dir(), 'volery-reuse-${rand.uuid_v4()}')
	os.mkdir(root)!
	defer { os.rmdir_all(root) or {} }
	source := os.join_path(root, 'main.v')
	native := os.join_path(root, 'lib.a')
	extra := os.join_path(root, 'extra.v')
	os.write_file(source, 'a')!
	os.write_file(native, 'b')!
	os.write_file(extra, 'c')!
	key := reuse_snapshot(['compiler', '-cc', 'clang'], [source, native])!
	assert reuse_snapshot(['compiler', '-cc', 'clang'], [native, source])! == key
	assert reuse_snapshot(['compiler', '-cc', 'clang'], [source, native, extra])! != key
	assert reuse_snapshot(['other-compiler', '-cc', 'clang'], [source, native])! != key
	assert reuse_snapshot(['compiler', '-cc', 'clang', '-g'], [source, native])! != key
	os.write_file(source, 'A')!
	assert reuse_snapshot(['compiler', '-cc', 'clang'], [source, native])! != key
	os.write_file(source, 'a')!
	os.write_file(native, 'B')!
	assert reuse_snapshot(['compiler', '-cc', 'clang'], [source, native])! != key
	os.rm(native)!
	if _ := reuse_snapshot(['compiler', '-cc', 'clang'], [source, native]) {
		return error('missing input was accepted')
	}
}

fn test_reuse_requires_a_matching_executable() ! {
	$if !windows {
		root := os.join_path(os.temp_dir(), 'volery-receipt-${rand.uuid_v4()}')
		os.mkdir(root)!
		defer { os.rmdir_all(root) or {} }
		bin := os.join_path(root, 'game')
		stamp := os.join_path(root, 'receipt.json')
		os.write_file(bin, 'binary')!
		os.chmod(bin, 0o755)!
		assert !receipt_matches(stamp, 'first', bin)
		os.write_file(stamp, json2.encode(BuildReceipt{'first', file_digest(bin)!}))!
		assert receipt_matches(stamp, 'first', bin)
		assert !receipt_matches(stamp, 'second', bin)
		os.chmod(bin, 0o644)!
		assert !receipt_matches(stamp, 'first', bin)
		os.chmod(bin, 0o755)!
		os.write_file(bin, 'changed')!
		assert !receipt_matches(stamp, 'first', bin)
		os.rm(bin)!
		assert !receipt_matches(stamp, 'first', bin)
	}
}

fn test_reuse_flags_are_desktop_development_only() ! {
	dev := parse_args(['build', '--reuse'])!
	validate_build_flags(dev, 'macos', false)!
	for target in ['linux', 'windows', 'ios', 'android', 'web'] {
		if _ := validate_build_flags(dev, target, false) {
			return error('reuse was accepted on ${target}')
		}
	}
	for args in [['build', '--reuse', '--release'], ['build', '--reuse', '--debug'],
		['run', '--reuse', '--no-build']] {
		if _ := validate_build_flags(parse_args(args)!, 'macos', args[0] == 'run') {
			return error('reuse was accepted with ${args}')
		}
	}
}

fn test_custom_build_inputs_fall_back() {
	assert uses_custom_build_inputs('module foo\n\t#flag -L /usr/local/lib')
	assert uses_custom_build_inputs('  #pkgconfig libfoo')
	assert uses_custom_build_inputs('println(@BUILD_TIMESTAMP)')
	assert !uses_custom_build_inputs("module main\n\$embed_file('data.bin')")
}
