#!/usr/bin/env -S v run

// Resolve/bootstrap only, without running repository gates.
import os
import volery.tools.toolchain

root := os.real_path(os.join_path(os.dir(@FILE), '..'))
compiler := toolchain.resolve(root, @VEXE) or {
	eprintln('FAIL toolchain: ${err}')
	exit(1)
}
println(compiler)
