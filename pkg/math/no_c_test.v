// Roadmap Principle 7: `volery.pkg.math` is pure V. No engine file in math/
// calls C, includes a C header or links a C library; only `_test.v` files
// (as references) and testdata/ may.
module math

import os

fn test_math_calls_no_c() {
	root := os.dir(@FILE)
	mut offenders := []string{}
	for path in os.walk_ext(root, '.v') {
		rel := path.replace(root + '/', '')
		if rel.ends_with('_test.v') || rel.starts_with('testdata/') || rel.contains('/testdata/')
			|| rel.starts_with('bench/') {
			continue
		}
		for i, line in os.read_lines(path) or { []string{} } {
			code := line.all_before('//')
			t := code.trim_space()
			// `#flag -ffp-contract=off` is a compiler setting, not C code; a
			// `#flag` that links a library or adds an include path is.
			links_c := t.starts_with('#flag') && (t.contains(' -l') || t.contains(' -I')
				|| t.contains('-framework'))
			if code.contains('C.') || t.starts_with('#include') || links_c {
				offenders << '${rel}:${i + 1}: ${line.trim_space()}'
			}
		}
	}
	assert offenders.len == 0, 'C in volery.pkg.math:\n${offenders.join('\n')}'
}
