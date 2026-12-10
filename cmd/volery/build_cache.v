module main

import crypto.sha256
import os
import time

// The build cache keeps what the reuse check would otherwise work out again on
// every build: file digests, the compiler's list of watched files, and the
// results of the submodule and dependency checks. Each entry is stored with
// the state it was derived from and is used only while that state is the same.
// Nothing here decides that a build is up to date: the receipt still does.

const build_cache_dir = '.volery-cache'

fn (c &Ctx) cache_path(name string) string {
	return os.join_path(c.root, 'build', build_cache_dir, name)
}

fn write_cache_file(path string, content string) {
	os.mkdir_all(os.dir(path)) or { return }
	staged := '${path}.${os.getpid()}'
	os.write_file(staged, content) or { return }
	os.mv(staged, path) or { os.rm(staged) or {} }
}

// stat_signature identifies the content of a file without reading it.
fn stat_signature(path string) string {
	st := os.stat(path) or { return 'missing' }
	return '${st.size}:${st.mtime}:${st.ctime}:${st.inode}'
}

struct DigestEntry {
	signature string
	digest    string
}

// DigestCache remembers the digest of a file for as long as its size, times
// and inode stay the same.
struct DigestCache {
	path string
mut:
	entries map[string]DigestEntry
	dirty   bool
	// Digests read before a build started. Once `pinned_at` is set, they are
	// the only answer for their files, and any other file has to be older.
	pinned    map[string]string
	pinned_at i64
}

fn load_digest_cache(path string) DigestCache {
	mut cache := DigestCache{
		path: path
	}
	if path == '' {
		return cache
	}
	for line in os.read_lines(path) or { return cache } {
		parts := line.split_nth('\t', 3)
		if parts.len == 3 {
			cache.entries[parts[2]] = DigestEntry{parts[0], parts[1]}
		}
	}
	return cache
}

fn (mut d DigestCache) digest(path string) !string {
	if !os.is_file(path) {
		return error('not a file: ${path}')
	}
	if d.pinned_at != 0 {
		if digest := d.pinned[path] {
			return digest
		}
	}
	st := os.stat(path)!
	if d.pinned_at != 0 && (st.mtime >= d.pinned_at || st.ctime >= d.pinned_at) {
		return error('${path} changed while the build started')
	}
	signature := '${st.size}:${st.mtime}:${st.ctime}:${st.inode}'
	if entry := d.entries[path] {
		if entry.signature == signature {
			return entry.digest
		}
	}
	digest := file_digest(path)!
	// File times have a resolution of one second. A file that changed that
	// recently could change again without changing its signature, so its
	// digest is not kept.
	changed := if st.mtime > st.ctime { st.mtime } else { st.ctime }
	if time.now().unix() - changed >= 2 {
		d.entries[path] = DigestEntry{signature, digest}
		d.dirty = true
	} else if path in d.entries {
		d.entries.delete(path)
		d.dirty = true
	}
	return digest
}

fn (mut d DigestCache) pin(path string) {
	if digest := d.digest(path) {
		d.pinned[path] = digest
	}
}

fn (mut d DigestCache) save() {
	if d.path == '' || !d.dirty {
		return
	}
	mut lines := []string{cap: d.entries.len}
	for path, entry in d.entries {
		if !path.contains('\n') {
			lines << '${entry.signature}\t${entry.digest}\t${path}'
		}
	}
	write_cache_file(d.path, lines.join('\n') + '\n')
	d.dirty = false
}

// source_directories returns the directories of the V sources in `watched`,
// and those directories with all their ancestors.
fn source_directories(watched []string) ([]string, []string) {
	mut own := map[string]bool{}
	mut all := map[string]bool{}
	for path in watched {
		if os.file_ext(path) !in ['.v', '.vv', '.vsh'] {
			continue
		}
		mut dir := os.dir(path)
		own[dir] = true
		for dir != '' && dir !in all {
			all[dir] = true
			up := os.dir(dir)
			if up == dir {
				break
			}
			dir = up
		}
	}
	mut own_dirs := own.keys()
	own_dirs.sort()
	mut all_dirs := all.keys()
	all_dirs.sort()
	return own_dirs, all_dirs
}

// watched_state describes everything that the compiler's list of watched
// files was derived from: the compiler, the files themselves (their imports
// decide the rest of the list), the entries of the directories searched for
// modules, and the build metadata next to them.
fn (c &Ctx) watched_state(identity []string, v string, watched []string, mut cache DigestCache) !string {
	mut entries := identity.clone()
	entries << cache.digest(v)!
	mut files := watched.clone()
	files.sort()
	for path in files {
		entries << path
		entries << cache.digest(path)!
	}
	own, all := source_directories(watched)
	root := c.root + os.path_separator
	for dir in all {
		entries << dir
		for name in ['v.mod', '.vvmrc', '.v.mod.stop'] {
			entries << if os.is_file(os.join_path(dir, name)) { '1' } else { '0' }
		}
		// A new file can join a module, and a new directory can be found first
		// for an import, without any watched file changing.
		if dir in own || dir == c.root || dir.starts_with(root) {
			mut names := os.ls(dir)!
			names.sort()
			entries << names.join('\x01')
		}
	}
	for dir in os.vmodules_paths() {
		mut names := os.ls(dir) or { []string{} }
		names.sort()
		entries << dir
		entries << names.join('\x01')
	}
	return sha256.hexhash(entries.join('\x00'))
}

fn (c &Ctx) watched_identity(v string, args []string, p Program) []string {
	mut identity := ['volery-watched-v1', v, c.root, c.engine, p.path, ...args]
	identity << reuse_environment(os.environ())
	return identity
}

fn (c &Ctx) watched_report(identity []string) string {
	return c.cache_path('watched-${sha256.hexhash(identity.join('\x00'))[..16]}.txt')
}

// watched_last is the file list of the last build, which may be out of date.
fn (c &Ctx) watched_last(v string, args []string, p Program) []string {
	lines := os.read_lines(c.watched_report(c.watched_identity(v, args, p))) or {
		return []string{}
	}
	return if lines.len > 1 { lines[1..] } else { []string{} }
}

// watched_cached is the file list of the last build, if its state is
// unchanged: it is then what the compiler would report now.
fn (c &Ctx) watched_cached(v string, args []string, p Program, mut cache DigestCache) ?[]string {
	identity := c.watched_identity(v, args, p)
	lines := os.read_lines(c.watched_report(identity)) or { return none }
	if lines.len < 2 {
		return none
	}
	state := c.watched_state(identity, v, lines[1..], mut cache) or { return none }
	return if state == lines[0] { lines[1..] } else { none }
}

// watched_probe asks the compiler for its `-print-watched-files` report for
// `p` and keeps it for the next build.
fn (c &Ctx) watched_probe(v string, args []string, p Program, mut cache DigestCache) ![]string {
	identity := c.watched_identity(v, args, p)
	// Resolve `volery.*` to this engine, as every other compile does.
	probe_code, probe_output := capture_in([v, ...args, '-print-watched-files', c.rel(p.path)],
		25 * time.second, c.root, c.compiler_env({}))
	if probe_code != 0 || probe_output.trim_space() == '' {
		return error('could not verify ${v} inputs')
	}
	watched := probe_output.trim_space().split_into_lines()
	if watched.all(os.is_abs_path(it) && !it.contains('\n')) {
		if state := c.watched_state(identity, v, watched, mut cache) {
			write_cache_file(c.watched_report(identity), state + '\n' + watched.join('\n') + '\n')
		}
	}
	return watched
}

// Toolchain is what Xcode's launchers resolve for a macOS build.
struct Toolchain {
	clang string
	ld    string
	sdk   string
	xcode string
}

// toolchain_state is what the launchers' answers depend on: the selected
// developer directory, the installed Xcode and tools, and the answers' files.
fn toolchain_state(t Toolchain) string {
	selected := os.real_path('/var/db/xcode_select_link')
	mut state := ['volery-toolchain-v1', selected, t.clang, t.ld, t.sdk, os.real_path(t.sdk), t.xcode]
	for path in [selected, os.join_path(os.dir(selected), 'version.plist'),
		os.join_path(os.dir(selected), 'Info.plist'), '/Applications/Xcode.app',
		'/Library/Developer/CommandLineTools', '/usr/bin/xcrun', '/usr/bin/xcodebuild', t.clang,
		t.ld, os.real_path(t.sdk), os.join_path(t.sdk, 'SDKSettings.json')] {
		state << stat_signature(path)
	}
	return sha256.hexhash(state.join('\x00'))
}

// toolchain asks Xcode's launchers for the compiler, linker, SDK and Xcode
// version, or uses their last answers while the installation is unchanged.
fn (c &Ctx) toolchain() !Toolchain {
	file := c.cache_path('toolchain.txt')
	if lines := os.read_lines(file) {
		if lines.len > 4 {
			found := Toolchain{lines[1], lines[2], lines[3], lines[4..].join('\n')}
			if toolchain_state(found) == lines[0] {
				return found
			}
		}
	}
	found := Toolchain{
		clang: c.probe(['/usr/bin/xcrun', '--sdk', 'macosx', '--find', 'clang'])!
		ld:    c.probe(['/usr/bin/xcrun', '--sdk', 'macosx', '--find', 'ld'])!
		sdk:   c.probe(['/usr/bin/xcrun', '--sdk', 'macosx', '--show-sdk-path'])!
		xcode: c.probe(['/usr/bin/xcodebuild', '-version'])!
	}
	if !'${found.clang}${found.ld}${found.sdk}'.contains('\n') {
		write_cache_file(file, [toolchain_state(found), found.clang, found.ld, found.sdk, found.xcode].join('\n') +
			'\n')
	}
	return found
}

// git_dir is the repository directory of the work tree at `path`.
fn git_dir(path string) ?string {
	dotgit := os.join_path(path, '.git')
	if os.is_dir(dotgit) {
		return dotgit
	}
	content := os.read_file(dotgit) or { return none }
	if !content.starts_with('gitdir:') {
		return none
	}
	target := content['gitdir:'.len..].trim_space()
	return if os.is_abs_path(target) { target } else { os.join_path(path, target) }
}

// submodule_state lists what `git submodule status --recursive` reads for the
// work tree at `root`: the recorded commits (its index) and, for each
// submodule, whether it is checked out and at which commit.
fn submodule_state(root string, mut out []string) {
	modules := os.read_file(os.join_path(root, '.gitmodules')) or { return }
	dir := git_dir(root) or {
		out << 'no repository: ${root}'
		return
	}
	out << sha256.hexhash(modules)
	out << stat_signature(os.join_path(dir, 'index'))
	for line in modules.split_into_lines() {
		parts := line.split_nth('=', 2)
		if parts.len != 2 || parts[0].trim_space() != 'path' {
			continue
		}
		path := os.join_path(root, parts[1].trim_space())
		out << path
		sub := git_dir(path) or {
			out << 'not checked out'
			continue
		}
		head := os.read_file(os.join_path(sub, 'HEAD')) or { '' }
		out << head
		if head.starts_with('ref:') {
			ref := head['ref:'.len..].trim_space()
			out << os.read_file(os.join_path(sub, ref)) or {
				stat_signature(os.join_path(sub, 'packed-refs'))
			}
		}
		submodule_state(path, mut out)
	}
}

// submodules_settled reports whether every engine submodule except SDL's
// source is checked out at its recorded commit. git is asked only when the
// state differs from the one that it last accepted.
fn (c &Ctx) submodules_settled() !bool {
	mut state := ['volery-submodules-v1', c.engine]
	submodule_state(c.engine, mut state)
	key := sha256.hexhash(state.join('\x00'))
	stamp := c.cache_path('submodules.ok')
	if (os.read_file(stamp) or { '' }) == key {
		return true
	}
	code, output := c.capture(['git', '-C', c.engine, 'submodule', 'status', '--recursive'])
	if code != 0 || missing_submodules(output, true)!.len != 0 {
		return false
	}
	write_cache_file(stamp, key)
	return true
}

// dependency_state is what the check of the prebuilt native libraries for
// `slice` reads: the tool, the recorded submodule commits and the libraries.
fn (c &Ctx) dependency_state(slice string) string {
	mut state := ['volery-dependencies-v1', c.engine, slice]
	submodule_state(c.engine, mut state)
	for dir in [os.join_path(c.engine, 'tools'), os.join_path(c.engine, 'vendor', 'bin')] {
		mut files := []string{}
		os.walk(dir, fn [mut files] (path string) {
			files << path
		})
		files.sort()
		for path in files {
			state << path
			state << stat_signature(path)
		}
	}
	return sha256.hexhash(state.join('\x00'))
}
