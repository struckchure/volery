module basic

import volery.pkg.color

// Every constant of Bevy's palettes/basic.rs (16), checked against the exact f32
// bits of Bevy's literals (Rust parses each straight to f32; a script
// generated these from Bevy's source with exact decimal rounding).
// Each constant's documented hex is what `to_hex` gives (Bevy's packing,
// `round(clamp(v, 0, 1) * 255)`).
// The values are bytes / 255, so the hex parses back to the same bits.
fn check(c color.Srgba, hex string, r u32, g u32, b u32, a u32) {
	assert [c.red, c.green, c.blue, c.alpha].map(fn (x f32) u32 {
		return unsafe { *(&u32(&x)) }
	}) == [r, g, b, a]
	assert c.to_hex() == hex
	assert color.srgba_hex(hex) or { panic(err) } == c
}

fn test_basic_constants_match_bevy() {
	check(aqua, '#00FFFF', 0x00000000, 0x3f800000, 0x3f800000, 0x3f800000)
	check(black, '#000000', 0x00000000, 0x00000000, 0x00000000, 0x3f800000)
	check(blue, '#0000FF', 0x00000000, 0x00000000, 0x3f800000, 0x3f800000)
	check(fuchsia, '#FF00FF', 0x3f800000, 0x00000000, 0x3f800000, 0x3f800000)
	check(gray, '#808080', 0x3f008081, 0x3f008081, 0x3f008081, 0x3f800000)
	check(green, '#008000', 0x00000000, 0x3f008081, 0x00000000, 0x3f800000)
	check(lime, '#00FF00', 0x00000000, 0x3f800000, 0x00000000, 0x3f800000)
	check(maroon, '#800000', 0x3f008081, 0x00000000, 0x00000000, 0x3f800000)
	check(navy, '#000080', 0x00000000, 0x00000000, 0x3f008081, 0x3f800000)
	check(olive, '#808000', 0x3f008081, 0x3f008081, 0x00000000, 0x3f800000)
	check(purple, '#800080', 0x3f008081, 0x00000000, 0x3f008081, 0x3f800000)
	check(red, '#FF0000', 0x3f800000, 0x00000000, 0x00000000, 0x3f800000)
	check(silver, '#C0C0C0', 0x3f40c0c1, 0x3f40c0c1, 0x3f40c0c1, 0x3f800000)
	check(teal, '#008080', 0x00000000, 0x3f008081, 0x3f008081, 0x3f800000)
	check(white, '#FFFFFF', 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000)
	check(yellow, '#FFFF00', 0x3f800000, 0x3f800000, 0x00000000, 0x3f800000)
}
