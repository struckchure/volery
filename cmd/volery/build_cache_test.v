module main

import os
import rand
import time

fn cache_test_dir(name string) !string {
	root := os.join_path(os.temp_dir(), 'volery-${name}-${rand.uuid_v4()}')
	os.mkdir(root)!
	return root
}

fn test_digest_cache_follows_the_file() ! {
	root := cache_test_dir('digests')!
	defer { os.rmdir_all(root) or {} }
	file := os.join_path(root, 'main.v')
	store := os.join_path(root, 'cache', 'digests.txt')
	os.write_file(file, 'one')!
	mut cache := load_digest_cache(store)
	assert cache.digest(file)! == file_digest(file)!
	// A file that changed this recently is hashed every time.
	assert file !in cache.entries
	if _ := cache.digest(os.join_path(root, 'missing.v')) {
		return error('a missing file has a digest')
	}
	time.sleep(2100 * time.millisecond)
	first := cache.digest(file)!
	assert file in cache.entries
	cache.save()
	mut loaded := load_digest_cache(store)
	assert loaded.entries[file].digest == first
	assert loaded.digest(file)! == first
	assert !loaded.dirty
	// The same size, other content.
	os.write_file(file, 'two')!
	second := loaded.digest(file)!
	assert second != first
	assert second == file_digest(file)!
	assert file !in loaded.entries
	assert reuse_snapshot_cached(['v'], [file], mut loaded)! == reuse_snapshot(['v'], [
		file,
	])!
}

fn test_source_directories_keep_sources_and_their_ancestors() {
	sep := os.path_separator
	root := os.join_path(os.temp_dir(), 'game')
	watched := [os.join_path(root, 'src', 'main.v'), os.join_path(root, 'src', 'ui', 'menu.v'),
		os.join_path(root, 'assets', 'logo.png')]
	own, all := source_directories(watched)
	assert own == [os.join_path(root, 'src'), os.join_path(root, 'src', 'ui')]
	assert root in all
	assert os.join_path(root, 'src') in all
	assert os.join_path(root, 'assets') !in all
	assert all.all(!it.ends_with(sep) || it == sep)
}

fn submodule_test_state(root string) string {
	mut state := []string{}
	submodule_state(root, mut state)
	return state.join('\n')
}

fn test_submodule_state_follows_checkouts_and_recorded_commits() ! {
	root := cache_test_dir('submodules')!
	defer { os.rmdir_all(root) or {} }
	assert submodule_test_state(root) == ''
	os.write_file(os.join_path(root, '.gitmodules'), '[submodule "vendor/a"]\n\tpath = vendor/a\n\turl = https://example.invalid/a\n[submodule "vendor/b"]\n\tpath = vendor/b\n')!
	assert submodule_test_state(root).contains('no repository')
	os.mkdir_all(os.join_path(root, '.git', 'modules', 'a', 'refs', 'heads'))!
	os.write_file(os.join_path(root, '.git', 'index'), 'index')!
	os.mkdir_all(os.join_path(root, 'vendor', 'a'))!
	os.mkdir_all(os.join_path(root, 'vendor', 'b'))!
	missing := submodule_test_state(root)
	assert missing.count('not checked out') == 2
	// `vendor/a` is checked out, with its repository inside the parent's.
	os.write_file(os.join_path(root, 'vendor', 'a', '.git'), 'gitdir: ../../.git/modules/a\n')!
	head := os.join_path(root, '.git', 'modules', 'a', 'HEAD')
	os.write_file(head, '1111111111111111111111111111111111111111\n')!
	detached := submodule_test_state(root)
	assert detached != missing
	assert detached.count('not checked out') == 1
	assert submodule_test_state(root) == detached
	os.write_file(head, '2222222222222222222222222222222222222222\n')!
	moved := submodule_test_state(root)
	assert moved != detached
	// On a branch, the commit is in the branch's file.
	os.write_file(head, 'ref: refs/heads/main\n')!
	branch := os.join_path(root, '.git', 'modules', 'a', 'refs', 'heads', 'main')
	os.write_file(branch, '3333333333333333333333333333333333333333\n')!
	on_branch := submodule_test_state(root)
	os.write_file(branch, '4444444444444444444444444444444444444444\n')!
	assert submodule_test_state(root) != on_branch
	// A commit recorded by the parent changes its index.
	before := submodule_test_state(root)
	os.write_file(os.join_path(root, '.git', 'index'), 'a longer index')!
	assert submodule_test_state(root) != before
	// A nested submodule is part of the state.
	nested := submodule_test_state(root)
	os.write_file(os.join_path(root, 'vendor', 'a', '.gitmodules'), '[submodule "deep"]\n\tpath = deep\n')!
	assert submodule_test_state(root) != nested
}

fn test_watched_state_follows_files_and_directories() ! {
	root := cache_test_dir('watched')!
	defer { os.rmdir_all(root) or {} }
	src := os.join_path(root, 'src')
	os.mkdir(src)!
	source := os.join_path(src, 'main.v')
	compiler := os.join_path(root, 'v')
	os.write_file(source, 'module main')!
	os.write_file(compiler, 'compiler')!
	ctx := Ctx{.project, root, os.join_path(root, 'volery'), 'macos', false}
	mut cache := DigestCache{}
	state := ctx.watched_state(['id'], compiler, [source], mut cache)!
	assert ctx.watched_state(['id'], compiler, [source], mut cache)! == state
	assert ctx.watched_state(['other'], compiler, [source], mut cache)! != state
	// A changed source can import something else.
	os.write_file(source, 'module main\n\nimport os')!
	changed := ctx.watched_state(['id'], compiler, [source], mut cache)!
	assert changed != state
	// A new file joins the module, and a new directory can shadow a module.
	os.write_file(os.join_path(src, 'extra.v'), 'module main')!
	with_file := ctx.watched_state(['id'], compiler, [source], mut cache)!
	assert with_file != changed
	os.mkdir(os.join_path(root, 'modules'))!
	with_dir := ctx.watched_state(['id'], compiler, [source], mut cache)!
	assert with_dir != with_file
	os.write_file(os.join_path(root, 'v.mod'), 'Module {}')!
	with_mod := ctx.watched_state(['id'], compiler, [source], mut cache)!
	assert with_mod != with_dir
	os.write_file(compiler, 'another compiler')!
	assert ctx.watched_state(['id'], compiler, [source], mut cache)! != with_mod
	os.rm(source)!
	if _ := ctx.watched_state(['id'], compiler, [source], mut cache) {
		return error('a removed source was accepted')
	}
}

fn test_pinned_digests_describe_files_before_the_build() {
	dir := os.join_path(os.vtmp_dir(), 'volery_pin_${os.getpid()}')
	os.mkdir_all(dir)!
	defer {
		os.rmdir_all(dir) or {}
	}
	known := os.join_path(dir, 'known.v')
	late := os.join_path(dir, 'late.v')
	old := os.join_path(dir, 'old.v')
	os.write_file(known, 'module main\n')!
	os.write_file(old, 'module main\n')!
	mut cache := DigestCache{}
	before := cache.digest(known)!
	cache.pin(known)
	// File times count whole seconds: let `old` be older than the build.
	time.sleep(1100 * time.millisecond)
	cache.pinned_at = time.now().unix()
	os.write_file(known, 'module main\n\nconst changed = 1\n')!
	os.write_file(late, 'module main\n')!
	// A pinned file keeps the digest that it had before the build.
	assert cache.digest(known)! == before
	// A file that is not pinned and changed since then has no usable digest.
	if _ := cache.digest(late) {
		assert false, 'a file created after the build started was accepted'
	}
	// A file that is not pinned and is older than the build is read as usual.
	assert cache.digest(old)! == before
	mut plain := DigestCache{}
	assert plain.digest(known)! != before
}

fn test_toolchain_state_follows_the_answers() {
	dir := os.join_path(os.vtmp_dir(), 'volery_toolchain_${os.getpid()}')
	os.mkdir_all(os.join_path(dir, 'sdk'))!
	defer {
		os.rmdir_all(dir) or {}
	}
	clang := os.join_path(dir, 'clang')
	os.write_file(clang, 'one')!
	tools := Toolchain{clang, os.join_path(dir, 'ld'), os.join_path(dir, 'sdk'), 'Xcode 1'}
	state := toolchain_state(tools)
	assert toolchain_state(tools) == state
	assert toolchain_state(Toolchain{
		...tools
		xcode: 'Xcode 2'
	}) != state
	os.write_file(clang, 'another compiler')!
	assert toolchain_state(tools) != state
}
