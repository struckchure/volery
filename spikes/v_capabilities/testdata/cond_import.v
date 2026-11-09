// Default-on features are opt-out flags around conditional imports.
$if !volery_no_b64 ? {
	import encoding.base64
}

fn main() {
	$if !volery_no_b64 ? {
		println(base64.encode_str('hi'))
	} $else {
		println('b64 off')
	}
}
