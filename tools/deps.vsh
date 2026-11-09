#!/usr/bin/env -S v run

// deps.vsh fetches pinned external tools into .cache/ and checks their
// sha256. Today that is sokol-shdc, the shader compiler matching the
// vendored sokol (thirdparty/sokol/PIN).
//
//   v run tools/deps.vsh            # the binary for this machine
//   v run tools/deps.vsh --all      # every platform (CI, Docker, Windows)
//   v run tools/deps.vsh --path     # fetch if needed, print the host binary's path
//
// A file already present with the right hash is not downloaded again.
import os
import crypto.sha256

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))

// sokol-tools-bin commit: the last build before the sokol pin (f3a4229,
// 2026-11-08). Each hash was checked against the git blob at this commit.
const shdc_commit = 'f32f75b0809f08e7cf9f5f456bc16b3f3576e981'

struct Binary {
	platform string // directory in sokol-tools-bin/bin
	file     string
	sha256   string
}

const shdc_binaries = [
	Binary{'osx_arm64', 'sokol-shdc', '2a807d62dffcc67a50a6ab51df57cde2fc8b23a3daf6207177d79e00fbd4086b'},
	Binary{'osx', 'sokol-shdc', '67e5c841a4ca58488e6592560dd8795c7b232a8805d2350ca346028541716252'},
	Binary{'linux', 'sokol-shdc', 'f227db5b282dcaa8085796ba83cda217d3114cf34913ca6ba4b0103f25ccc779'},
	Binary{'linux_arm64', 'sokol-shdc', 'c31155b7d340cd561b6fac8d8580c2377abd9140b25d7403c085cb1e700cea14'},
	Binary{'win32', 'sokol-shdc.exe', 'e727f4d2fe0e7ee595f16f68188e7350009ca2e35bf2eeeedea93278bf74d4e4'},
]

fn host_platform() string {
	$if macos {
		$if arm64 {
			return 'osx_arm64'
		}
		return 'osx'
	} $else $if linux {
		$if arm64 {
			return 'linux_arm64'
		}
		return 'linux'
	} $else $if windows {
		return 'win32'
	}
	eprintln('deps: no sokol-shdc build for this platform')
	exit(1)
}

fn local_path(b Binary) string {
	return os.join_path(root, '.cache', 'sokol-shdc', shdc_commit[..8], b.platform, b.file)
}

fn hash_of(path string) !string {
	return sha256.sum(os.read_bytes(path)!).hex()
}

// fetch downloads `b` unless a copy with the right hash is present.
fn fetch(b Binary) !string {
	path := local_path(b)
	if os.exists(path) && hash_of(path)! == b.sha256 {
		return path
	}
	os.mkdir_all(os.dir(path))!
	url := 'https://raw.githubusercontent.com/floooh/sokol-tools-bin/${shdc_commit}/bin/${b.platform}/${b.file}'
	tmp := path + '.part'
	res := os.exec(['curl', '-fsSL', '--retry', '3', '-o', tmp, url])
	if res.exit_code != 0 {
		os.rm(tmp) or {}
		return error('download failed: ${url}\n${res.output}')
	}
	got := hash_of(tmp)!
	if got != b.sha256 {
		os.rm(tmp)!
		return error('sha256 mismatch for ${b.platform}/${b.file}: got ${got}, want ${b.sha256}')
	}
	os.mv(tmp, path)!
	$if !windows {
		os.chmod(path, 0o755)!
	}
	return path
}

fn main() {
	all := '--all' in os.args
	host := host_platform()
	mut host_path := ''
	for b in shdc_binaries {
		if !all && b.platform != host {
			continue
		}
		path := fetch(b) or {
			eprintln('deps: ${err}')
			exit(1)
		}
		if b.platform == host {
			host_path = path
		}
		if '--path' !in os.args {
			println('ok   sokol-shdc ${b.platform}: ${path.replace(root + '/', '')}')
		}
	}
	if '--path' in os.args {
		println(host_path)
	}
}
