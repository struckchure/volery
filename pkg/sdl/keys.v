module sdl

import volery.pkg.input

// Scancode ↔ KeyCode table. SDL scancodes are USB HID usage ids; Bevy's
// KeyCode is the W3C `code` value. Unlisted scancodes are `unidentified`.
const scancode_pairs = [
	[u32(4), u32(input.KeyCode.key_a)],
	[u32(5), u32(input.KeyCode.key_b)],
	[u32(6), u32(input.KeyCode.key_c)],
	[u32(7), u32(input.KeyCode.key_d)],
	[u32(8), u32(input.KeyCode.key_e)],
	[u32(9), u32(input.KeyCode.key_f)],
	[u32(10), u32(input.KeyCode.key_g)],
	[u32(11), u32(input.KeyCode.key_h)],
	[u32(12), u32(input.KeyCode.key_i)],
	[u32(13), u32(input.KeyCode.key_j)],
	[u32(14), u32(input.KeyCode.key_k)],
	[u32(15), u32(input.KeyCode.key_l)],
	[u32(16), u32(input.KeyCode.key_m)],
	[u32(17), u32(input.KeyCode.key_n)],
	[u32(18), u32(input.KeyCode.key_o)],
	[u32(19), u32(input.KeyCode.key_p)],
	[u32(20), u32(input.KeyCode.key_q)],
	[u32(21), u32(input.KeyCode.key_r)],
	[u32(22), u32(input.KeyCode.key_s)],
	[u32(23), u32(input.KeyCode.key_t)],
	[u32(24), u32(input.KeyCode.key_u)],
	[u32(25), u32(input.KeyCode.key_v)],
	[u32(26), u32(input.KeyCode.key_w)],
	[u32(27), u32(input.KeyCode.key_x)],
	[u32(28), u32(input.KeyCode.key_y)],
	[u32(29), u32(input.KeyCode.key_z)],
	[u32(30), u32(input.KeyCode.digit1)],
	[u32(31), u32(input.KeyCode.digit2)],
	[u32(32), u32(input.KeyCode.digit3)],
	[u32(33), u32(input.KeyCode.digit4)],
	[u32(34), u32(input.KeyCode.digit5)],
	[u32(35), u32(input.KeyCode.digit6)],
	[u32(36), u32(input.KeyCode.digit7)],
	[u32(37), u32(input.KeyCode.digit8)],
	[u32(38), u32(input.KeyCode.digit9)],
	[u32(39), u32(input.KeyCode.digit0)],
	[u32(40), u32(input.KeyCode.enter)],
	[u32(41), u32(input.KeyCode.escape)],
	[u32(42), u32(input.KeyCode.backspace)],
	[u32(43), u32(input.KeyCode.tab)],
	[u32(44), u32(input.KeyCode.space)],
	[u32(45), u32(input.KeyCode.minus)],
	[u32(46), u32(input.KeyCode.equal)],
	[u32(47), u32(input.KeyCode.bracket_left)],
	[u32(48), u32(input.KeyCode.bracket_right)],
	[u32(49), u32(input.KeyCode.backslash)],
	[u32(51), u32(input.KeyCode.semicolon)],
	[u32(52), u32(input.KeyCode.quote)],
	[u32(53), u32(input.KeyCode.backquote)],
	[u32(54), u32(input.KeyCode.comma)],
	[u32(55), u32(input.KeyCode.period)],
	[u32(56), u32(input.KeyCode.slash)],
	[u32(57), u32(input.KeyCode.caps_lock)],
	[u32(58), u32(input.KeyCode.f1)],
	[u32(59), u32(input.KeyCode.f2)],
	[u32(60), u32(input.KeyCode.f3)],
	[u32(61), u32(input.KeyCode.f4)],
	[u32(62), u32(input.KeyCode.f5)],
	[u32(63), u32(input.KeyCode.f6)],
	[u32(64), u32(input.KeyCode.f7)],
	[u32(65), u32(input.KeyCode.f8)],
	[u32(66), u32(input.KeyCode.f9)],
	[u32(67), u32(input.KeyCode.f10)],
	[u32(68), u32(input.KeyCode.f11)],
	[u32(69), u32(input.KeyCode.f12)],
	[u32(70), u32(input.KeyCode.print_screen)],
	[u32(71), u32(input.KeyCode.scroll_lock)],
	[u32(72), u32(input.KeyCode.pause)],
	[u32(73), u32(input.KeyCode.insert)],
	[u32(74), u32(input.KeyCode.home)],
	[u32(75), u32(input.KeyCode.page_up)],
	[u32(76), u32(input.KeyCode.delete)],
	[u32(77), u32(input.KeyCode.end)],
	[u32(78), u32(input.KeyCode.page_down)],
	[u32(79), u32(input.KeyCode.arrow_right)],
	[u32(80), u32(input.KeyCode.arrow_left)],
	[u32(81), u32(input.KeyCode.arrow_down)],
	[u32(82), u32(input.KeyCode.arrow_up)],
	[u32(83), u32(input.KeyCode.num_lock)],
	[u32(84), u32(input.KeyCode.numpad_divide)],
	[u32(85), u32(input.KeyCode.numpad_multiply)],
	[u32(86), u32(input.KeyCode.numpad_subtract)],
	[u32(87), u32(input.KeyCode.numpad_add)],
	[u32(88), u32(input.KeyCode.numpad_enter)],
	[u32(89), u32(input.KeyCode.numpad1)],
	[u32(90), u32(input.KeyCode.numpad2)],
	[u32(91), u32(input.KeyCode.numpad3)],
	[u32(92), u32(input.KeyCode.numpad4)],
	[u32(93), u32(input.KeyCode.numpad5)],
	[u32(94), u32(input.KeyCode.numpad6)],
	[u32(95), u32(input.KeyCode.numpad7)],
	[u32(96), u32(input.KeyCode.numpad8)],
	[u32(97), u32(input.KeyCode.numpad9)],
	[u32(98), u32(input.KeyCode.numpad0)],
	[u32(99), u32(input.KeyCode.numpad_decimal)],
	[u32(100), u32(input.KeyCode.intl_backslash)],
	[u32(101), u32(input.KeyCode.context_menu)],
	[u32(102), u32(input.KeyCode.power)],
	[u32(103), u32(input.KeyCode.numpad_equal)],
	[u32(104), u32(input.KeyCode.f13)],
	[u32(105), u32(input.KeyCode.f14)],
	[u32(106), u32(input.KeyCode.f15)],
	[u32(107), u32(input.KeyCode.f16)],
	[u32(108), u32(input.KeyCode.f17)],
	[u32(109), u32(input.KeyCode.f18)],
	[u32(110), u32(input.KeyCode.f19)],
	[u32(111), u32(input.KeyCode.f20)],
	[u32(112), u32(input.KeyCode.f21)],
	[u32(113), u32(input.KeyCode.f22)],
	[u32(114), u32(input.KeyCode.f23)],
	[u32(115), u32(input.KeyCode.f24)],
	[u32(117), u32(input.KeyCode.help)],
	[u32(119), u32(input.KeyCode.@select)],
	[u32(120), u32(input.KeyCode.browser_stop)],
	[u32(121), u32(input.KeyCode.again)],
	[u32(122), u32(input.KeyCode.undo)],
	[u32(123), u32(input.KeyCode.cut)],
	[u32(124), u32(input.KeyCode.copy)],
	[u32(125), u32(input.KeyCode.paste)],
	[u32(126), u32(input.KeyCode.find)],
	[u32(127), u32(input.KeyCode.audio_volume_mute)],
	[u32(128), u32(input.KeyCode.audio_volume_up)],
	[u32(129), u32(input.KeyCode.audio_volume_down)],
	[u32(133), u32(input.KeyCode.numpad_comma)],
	[u32(135), u32(input.KeyCode.intl_ro)],
	[u32(136), u32(input.KeyCode.kana_mode)],
	[u32(137), u32(input.KeyCode.intl_yen)],
	[u32(138), u32(input.KeyCode.convert)],
	[u32(139), u32(input.KeyCode.non_convert)],
	[u32(144), u32(input.KeyCode.lang1)],
	[u32(145), u32(input.KeyCode.lang2)],
	[u32(146), u32(input.KeyCode.lang3)],
	[u32(147), u32(input.KeyCode.lang4)],
	[u32(148), u32(input.KeyCode.lang5)],
	[u32(224), u32(input.KeyCode.control_left)],
	[u32(225), u32(input.KeyCode.shift_left)],
	[u32(226), u32(input.KeyCode.alt_left)],
	[u32(227), u32(input.KeyCode.super_left)],
	[u32(228), u32(input.KeyCode.control_right)],
	[u32(229), u32(input.KeyCode.shift_right)],
	[u32(230), u32(input.KeyCode.alt_right)],
	[u32(231), u32(input.KeyCode.super_right)],
]

// key_code_from_scancode converts an SDL scancode to Bevy's `KeyCode`.
pub fn key_code_from_scancode(sc u32) input.KeyCode {
	for p in scancode_pairs {
		if p[0] == sc {
			return unsafe { input.KeyCode(u16(p[1])) }
		}
	}
	return .unidentified
}

// scancode_from_key_code converts a `KeyCode` to its SDL scancode; 0 when
// it has none.
pub fn scancode_from_key_code(k input.KeyCode) u32 {
	for p in scancode_pairs {
		if p[1] == u32(k) {
			return p[0]
		}
	}
	return 0
}

// sdlk_scancode_mask marks SDL keycodes of keys that type no character.
const sdlk_scancode_mask = u32(0x40000000)

// logical_key converts an SDL keycode (which SDL3 already shifts by the
// held modifiers) to Bevy's logical `Key`.
pub fn logical_key(keycode u32) input.Key {
	match keycode {
		0 {
			return input.Key{
				name: .unidentified
			}
		}
		0x0d { return input.Key.named(.enter) }
		0x09 { return input.Key.named(.tab) }
		0x08 { return input.Key.named(.backspace) }
		0x1b { return input.Key.named(.escape) }
		0x20 { return input.Key.named(.space) }
		0x7f { return input.Key.named(.delete) }
		else {}
	}
	if keycode & sdlk_scancode_mask == 0 {
		if keycode < 0x20 {
			return input.Key{
				name: .unidentified
			}
		}
		return input.Key.character(rune(keycode).str())
	}
	sc := keycode & ~sdlk_scancode_mask
	name := match sc {
		57 { input.NamedKey.caps_lock }
		58...69 { unsafe { input.NamedKey(u16(input.NamedKey.f1) + u16(sc - 58)) } }
		104...115 { unsafe { input.NamedKey(u16(input.NamedKey.f13) + u16(sc - 104)) } }
		70 { .print_screen }
		71 { .scroll_lock }
		72 { .pause }
		73 { .insert }
		74 { .home }
		75 { .page_up }
		77 { .end }
		78 { .page_down }
		79 { .arrow_right }
		80 { .arrow_left }
		81 { .arrow_down }
		82 { .arrow_up }
		83 { .num_lock }
		88 { .enter }
		101 { .context_menu }
		102 { .power }
		117 { .help }
		119 { .@select }
		121 { .again }
		122 { .undo }
		123 { .cut }
		124 { .copy }
		125 { .paste }
		126 { .find }
		127 { .audio_volume_mute }
		128 { .audio_volume_up }
		129 { .audio_volume_down }
		224, 228 { .control }
		225, 229 { .shift }
		226, 230 { .alt }
		227, 231 { .super }
		else { .unidentified }
	}
	return input.Key.named(name)
}

// key_text is the text a press types: the character, or a space.
pub fn key_text(k input.Key) ?string {
	return match k.name {
		.character { k.text }
		.space { ' ' }
		else { none }
	}
}

// us_keycode returns the SDL keycode a US layout gives `k` (shifted when
// `shift`), for scripted input; 0 for keys outside the table.
pub fn us_keycode(k input.KeyCode, shift bool) u32 {
	sc := scancode_from_key_code(k)
	if sc >= 4 && sc <= 29 {
		base := u32(`a`) + sc - 4
		return if shift { base - 32 } else { base }
	}
	plain := '1234567890'
	shifted := '!@#$%^&*()'
	if sc >= 30 && sc <= 39 {
		return u32(if shift { shifted[sc - 30] } else { plain[sc - 30] })
	}
	punct := {
		u32(45): [u32(`-`), `_`]
		46:      [u32(`=`), `+`]
		47:      [u32(`[`), `{`]
		48:      [u32(`]`), `}`]
		49:      [u32(`\\`), `|`]
		51:      [u32(`;`), `:`]
		52:      [u32(`'`), `"`]
		53:      [u32(`\``), `~`]
		54:      [u32(`,`), `<`]
		55:      [u32(`.`), `>`]
		56:      [u32(`/`), `?`]
	}
	if p := punct[sc] {
		return if shift { p[1] } else { p[0] }
	}
	match sc {
		40 { return 0x0d }
		41 { return 0x1b }
		42 { return 0x08 }
		43 { return 0x09 }
		44 { return 0x20 }
		76 { return 0x7f }
		else {}
	}
	return if sc == 0 { 0 } else { sc | sdlk_scancode_mask }
}
