#!/usr/bin/env -S v run

// luts.vsh decodes Bevy's tonemapping LUTs (KTX2, zstd supercompressed)
// into raw 3D texture files the engine embeds with `$embed_file` (spec
// §3.7). It is a one-off tool: run it again only when the LUTs change.
//
//   v run tools/luts.vsh
//
// Reads .ref/bevy/crates/bevy_core_pipeline/src/tonemapping/luts/*.ktx2 and
// the area-light LTC tables (.ref/bevy/crates/bevy_pbr/src/ltc/ltc.ktx2, a
// 64x64 two-layer 2D array) and SMAA's area and search textures
// (.ref/bevy/crates/bevy_anti_alias/src/smaa/SMAA{Area,Search}LUT.ktx2,
// plain 2D, MIT) and writes assets/luts/<name>.lut. KTX2 support proper stays in Phase 13;
// the zstd step runs the `zstd` command-line tool (a dev tool, not engine
// code).
//
// Output format (little-endian):
//
//   0  'VLUT'
//   4  u32 width
//   8  u32 height
//   12 u32 depth (3D textures), layer count (2D arrays) or 1 (2D textures)
//   16 u32 Vulkan format (9 R8_UNORM, 16 R8G8_UNORM, 97 R16G16B16A16_SFLOAT,
//          123 E5B9G9R9_UFLOAT_PACK32)
//   20 level 0 texels, tightly packed (x fastest, then y, then z)
import os
import encoding.binary

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))
const src_dir = os.join_path(root, '.ref', 'bevy', 'crates', 'bevy_core_pipeline', 'src',
	'tonemapping', 'luts')
const ltc_src = os.join_path(root, '.ref', 'bevy', 'crates', 'bevy_pbr', 'src', 'ltc', 'ltc.ktx2')
const smaa_dir = os.join_path(root, '.ref', 'bevy', 'crates', 'bevy_anti_alias', 'src', 'smaa')
const out_dir = os.join_path(root, 'assets', 'luts')

const ktx2_id = [u8(0xab), 0x4b, 0x54, 0x58, 0x20, 0x32, 0x30, 0xbb, 0x0d, 0x0a, 0x1a, 0x0a]

struct Lut {
	src string
	out string
}

const luts = [
	Lut{'tony_mc_mapface.ktx2', 'tony_mc_mapface.lut'},
	Lut{'AgX-default_contrast.ktx2', 'agx.lut'},
	Lut{'Blender_-11_12.ktx2', 'blender_filmic.lut'},
	Lut{'ltc.ktx2', 'ltc.lut'},
	Lut{'SMAAAreaLUT.ktx2', 'smaa_area.lut'},
	Lut{'SMAASearchLUT.ktx2', 'smaa_search.lut'},
]

fn bytes_per_texel(vk_format u32) !int {
	return match vk_format {
		9 { 1 } // VK_FORMAT_R8_UNORM
		16 { 2 } // VK_FORMAT_R8G8_UNORM
		97 { 8 } // VK_FORMAT_R16G16B16A16_SFLOAT
		123 { 4 } // VK_FORMAT_E5B9G9R9_UFLOAT_PACK32
		else { error('unsupported vkFormat ${vk_format}') }
	}
}

fn zstd_decode(data []u8, expected int) ![]u8 {
	tmp := os.join_path(os.temp_dir(), 'volery_lut_${os.getpid()}')
	os.write_file_array(tmp + '.zst', data)!
	defer {
		os.rm(tmp + '.zst') or {}
		os.rm(tmp) or {}
	}
	res := os.exec(['zstd', '-d', '-q', '-f', tmp + '.zst', '-o', tmp])
	if res.exit_code != 0 {
		return error('zstd failed: ${res.output}')
	}
	out := os.read_bytes(tmp)!
	if out.len != expected {
		return error('zstd gave ${out.len} bytes, the level index says ${expected}')
	}
	return out
}

fn decode(path string) ![]u8 {
	b := os.read_bytes(path)!
	if b.len < 104 || b[..12] != ktx2_id {
		return error('${path}: not a KTX2 file')
	}
	u := fn [b] (off int) u32 {
		return binary.little_endian_u32(b[off..off + 4])
	}
	u64at := fn [b] (off int) u64 {
		return binary.little_endian_u64(b[off..off + 8])
	}
	vk_format := u(12)
	width, height, depth := u(20), u(24), u(28)
	layers, faces, levels, scheme := u(32), u(36), u(40), u(44)
	// A single 3D texture, a 2D array (depth 0) or a plain 2D texture (depth
	// and layers 0): the layers take depth's place in the output.
	if faces != 1 || (depth != 0 && layers > 1) {
		return error('${path}: neither a single 3D texture, a 2D array nor a 2D texture')
	}
	slices := if depth != 0 {
		depth
	} else if layers > 1 {
		layers
	} else {
		u32(1)
	}
	if levels > 1 {
		eprintln('${path}: ${levels} levels, keeping level 0')
	}
	bpt := bytes_per_texel(vk_format)!
	expected := int(width * height * slices) * bpt
	// The level index starts at 80: byteOffset, byteLength,
	// uncompressedByteLength (u64 each) per level.
	off := int(u64at(80))
	len := int(u64at(88))
	ulen := int(u64at(96))
	if ulen != expected {
		return error('${path}: level 0 is ${ulen} bytes, expected ${expected}')
	}
	raw := b[off..off + len]
	texels := match scheme {
		0 { raw.clone() }
		2 { zstd_decode(raw, ulen)! }
		else { return error('${path}: supercompression scheme ${scheme} unsupported') }
	}
	mut out := []u8{cap: 20 + texels.len}
	out << 'VLUT'.bytes()
	for v in [width, height, slices, vk_format] {
		mut w := []u8{len: 4}
		binary.little_endian_put_u32(mut w, v)
		out << w
	}
	out << texels
	println('${os.file_name(path)}: ${width}x${height}x${slices}, vkFormat ${vk_format}, ${out.len} bytes')
	return out
}

os.mkdir_all(out_dir)!
for l in luts {
	src := if l.src == 'ltc.ktx2' {
		ltc_src
	} else if l.src.starts_with('SMAA') {
		os.join_path(smaa_dir, l.src)
	} else {
		os.join_path(src_dir, l.src)
	}
	data := decode(src) or {
		eprintln('luts: ${err}')
		exit(1)
	}
	os.write_file_array(os.join_path(out_dir, l.out), data)!
}
