module shader

import os
import time

// The fake compiler keeps the composed source as the vertex stage; a
// source containing BROKEN fails to compile.
fn fake_compile(source string, dialect Dialect, name string) ![]ShaderVariant {
	if source.contains('BROKEN') {
		return error('${name}: syntax error')
	}
	return [ShaderVariant{
		program: 'p'
		dialect: dialect
		vertex:  StageFunc{
			source: source
		}
	}]
}

struct Clock {
mut:
	t i64
}

// write writes `text` with a modification time later than every earlier
// write (file times have one-second resolution).
fn write(mut c Clock, path string, text string) {
	os.mkdir_all(os.dir(path)) or {}
	os.write_file(path, text) or { panic(err) }
	c.t++
	os.utime(path, c.t, c.t) or {}
}

fn test_reload_changed() {
	root := os.join_path(os.temp_dir(), 'volery_shader_reload_${os.getpid()}')
	os.rmdir_all(root) or {}
	defer {
		os.rmdir_all(root) or {}
	}
	mut clock := Clock{time.now().unix()}
	write(mut clock, os.join_path(root, 'src', 'lib', 'common.glsl'), 'float k() { return 1.0; }\n')
	write(mut clock, os.join_path(root, 'src', 'main.glsl'), 'import lib::common::k;\nvoid main() { float a = k(); }\n')
	write(mut clock, os.join_path(root, 'src', 'other.glsl'), 'void main() { }\n')
	t := VariantTable.from_sources([SourceDir{os.join_path(root, 'src'), 'embedded://'}], os.join_path(root,
		'cache'), VariantCompiler{'fake-1', fake_compile})
	main := t.get('main', .glsl410, [])!
	assert main.vertex.source.contains('return 1.0')
	t.get('other', .glsl410, [])!
	assert t.reload_changed().changed.len == 0

	// Editing the imported module recompiles `main` only.
	write(mut clock, os.join_path(root, 'src', 'lib', 'common.glsl'), 'float k() { return 2.0; }\n')
	r := t.reload_changed()
	assert r.errors.len == 0
	assert r.changed.map(it.module) == ['main']
	assert t.get('main', .glsl410, [])!.vertex.source.contains('return 2.0')

	// A broken edit keeps the last good variant and reports the error.
	write(mut clock, os.join_path(root, 'src', 'main.glsl'), 'import lib::common::k;\nvoid main() { BROKEN }\n')
	bad := t.reload_changed()
	assert bad.changed.len == 0 && bad.errors.len == 1
	assert bad.errors[0].contains('syntax error')
	assert t.get('main', .glsl410, [])!.vertex.source.contains('return 2.0')
}
