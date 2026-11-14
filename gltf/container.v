module gltf

import encoding.base64
import x.json2

fn le32(b []u8, p int) u32 {
	return u32(b[p]) | u32(b[p + 1]) << 8 | u32(b[p + 2]) << 16 | u32(b[p + 3]) << 24
}

fn document(bytes []u8) !(map[string]json2.Any, []u8) {
	mut json_bytes := bytes.clone()
	mut bin := []u8{}
	if bytes.len >= 4 && bytes[..4].bytestr() == 'glTF' {
		if bytes.len < 20 || le32(bytes, 4) != 2 || u64(le32(bytes, 8)) != u64(bytes.len) {
			return error('gltf: invalid GLB header')
		}
		mut pos := 12
		mut chunk := 0
		mut seen_bin := false
		for pos < bytes.len {
			if bytes.len - pos < 8 {
				return error('gltf: truncated GLB chunk header')
			}
			length := u64(le32(bytes, pos))
			kind := le32(bytes, pos + 4)
			pos += 8
			if length % 4 != 0 || length > u64(bytes.len - pos) {
				return error('gltf: invalid GLB chunk length')
			}
			data := bytes[pos..pos + int(length)]
			if chunk == 0 {
				if kind != 0x4e4f534a {
					return error('gltf: first GLB chunk must be JSON')
				}
				json_bytes = data.clone()
			} else if kind == 0x4e4f534a {
				return error('gltf: duplicate GLB JSON chunk')
			} else if kind == 0x004e4942 {
				if seen_bin || chunk != 1 {
					return error('gltf: GLB BIN must be second and unique')
				}
				seen_bin = true
				bin = data.clone()
			}
			// Unknown GLB chunk types are skipped as required by glTF 2.0.
			pos += int(length)
			chunk++
		}
	}
	value := json2.decode[json2.Any](json_bytes.bytestr())!
	return object(value)!, bin
}

fn resource(uri string, resources map[string][]u8) ![]u8 {
	if !uri.starts_with('data:') {
		return resources[uri] or { return error('gltf: missing resource `${uri}`') }
	}
	comma := uri.index(',') or { return error('gltf: malformed data URI') }
	header := uri[5..comma]
	body := uri[comma + 1..]
	if header.ends_with(';base64') {
		if body.len % 4 != 0 {
			return error('gltf: invalid base64 length')
		}
		mut padding := false
		mut pads := 0
		for i, c in body.bytes() {
			if c == `=` {
				padding = true
				pads++
				if i < body.len - 2 || pads > 2 {
					return error('gltf: invalid base64 padding')
				}
			} else if padding || !((c >= `A` && c <= `Z`) || (c >= `a` && c <= `z`)
				|| (c >= `0` && c <= `9`) || c == `+` || c == `/`) {
				return error('gltf: invalid base64 character')
			}
		}
		return base64.decode(body)
	}
	return percent_decode(body)
}

fn hex(c u8) !u8 {
	return match c {
		`0`...`9` { c - `0` }
		`a`...`f` { c - `a` + 10 }
		`A`...`F` { c - `A` + 10 }
		else { return error('gltf: invalid URI escape') }
	}
}

fn percent_decode(s string) ![]u8 {
	mut out := []u8{cap: s.len}
	mut i := 0
	for i < s.len {
		if s[i] == `%` {
			if i + 2 >= s.len {
				return error('gltf: truncated URI escape')
			}
			out << (hex(s[i + 1])! << 4) | hex(s[i + 2])!
			i += 3
		} else {
			out << s[i]
			i++
		}
	}
	return out
}

fn local_uri(uri string) !string {
	s := percent_decode(uri)!.bytestr()
	if s == '' || s.starts_with('/') || s.contains('\\') || s.contains(':')
		|| s.contains('?') || s.contains('#') || s.contains('\x00') {
		return error('gltf: resource URI must be a relative local path')
	}
	for part in s.split('/') {
		if part == '..' {
			return error('gltf: resource traversal is not allowed')
		}
	}
	return s
}
