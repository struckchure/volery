// skeleton: checks the repository layout: `volery.pkg.*` modules resolve inside
// the repo, and so do vlib modules whose names Volery also uses.
import math
import time
import volery

fn main() {
	println('volery ${volery.version}')
	println('math.sqrt(16) = ${math.sqrt(16.0)}')
	println('time.now ok: ${time.now().year >= 2026}')
}
