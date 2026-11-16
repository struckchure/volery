module input

import volery.pkg.ecs

// ButtonState is whether a button is down (Bevy's `ButtonState`).
pub enum ButtonState {
	pressed
	released
}

// is_pressed reports whether the state is `pressed`.
pub fn (s ButtonState) is_pressed() bool {
	return s == .pressed
}

// str gives Bevy's name: `Pressed` or `Released`.
pub fn (s ButtonState) str() string {
	return if s == .pressed { 'Pressed' } else { 'Released' }
}

// KeyCode is a key's physical location (Bevy's `KeyCode`, the W3C UI
// Events code values): the same key whatever the keyboard layout. Bevy's
// `Unidentified(NativeKeyCode)` is `unidentified` here. `str()` gives
// Bevy's variant name.
pub enum KeyCode as u16 {
	unidentified
	backquote
	backslash
	bracket_left
	bracket_right
	comma
	digit0
	digit1
	digit2
	digit3
	digit4
	digit5
	digit6
	digit7
	digit8
	digit9
	equal
	intl_backslash
	intl_ro
	intl_yen
	key_a
	key_b
	key_c
	key_d
	key_e
	key_f
	key_g
	key_h
	key_i
	key_j
	key_k
	key_l
	key_m
	key_n
	key_o
	key_p
	key_q
	key_r
	key_s
	key_t
	key_u
	key_v
	key_w
	key_x
	key_y
	key_z
	minus
	period
	quote
	semicolon
	slash
	alt_left
	alt_right
	backspace
	caps_lock
	context_menu
	control_left
	control_right
	enter
	super_left
	super_right
	shift_left
	shift_right
	space
	tab
	convert
	kana_mode
	lang1
	lang2
	lang3
	lang4
	lang5
	non_convert
	delete
	end
	help
	home
	insert
	page_down
	page_up
	arrow_down
	arrow_left
	arrow_right
	arrow_up
	num_lock
	numpad0
	numpad1
	numpad2
	numpad3
	numpad4
	numpad5
	numpad6
	numpad7
	numpad8
	numpad9
	numpad_add
	numpad_backspace
	numpad_clear
	numpad_clear_entry
	numpad_comma
	numpad_decimal
	numpad_divide
	numpad_enter
	numpad_equal
	numpad_hash
	numpad_memory_add
	numpad_memory_clear
	numpad_memory_recall
	numpad_memory_store
	numpad_memory_subtract
	numpad_multiply
	numpad_paren_left
	numpad_paren_right
	numpad_star
	numpad_subtract
	escape
	@fn
	fn_lock
	print_screen
	scroll_lock
	pause
	browser_back
	browser_favorites
	browser_forward
	browser_home
	browser_refresh
	browser_search
	browser_stop
	eject
	launch_app1
	launch_app2
	launch_mail
	media_play_pause
	media_select
	media_stop
	media_track_next
	media_track_previous
	power
	sleep
	audio_volume_down
	audio_volume_mute
	audio_volume_up
	wake_up
	meta
	hyper
	turbo
	abort
	resume
	suspend
	again
	copy
	cut
	find
	open
	paste
	props
	@select
	undo
	hiragana
	katakana
	f1
	f2
	f3
	f4
	f5
	f6
	f7
	f8
	f9
	f10
	f11
	f12
	f13
	f14
	f15
	f16
	f17
	f18
	f19
	f20
	f21
	f22
	f23
	f24
	f25
	f26
	f27
	f28
	f29
	f30
	f31
	f32
	f33
	f34
	f35
}

const key_code_names = [
	'Unidentified',
	'Backquote',
	'Backslash',
	'BracketLeft',
	'BracketRight',
	'Comma',
	'Digit0',
	'Digit1',
	'Digit2',
	'Digit3',
	'Digit4',
	'Digit5',
	'Digit6',
	'Digit7',
	'Digit8',
	'Digit9',
	'Equal',
	'IntlBackslash',
	'IntlRo',
	'IntlYen',
	'KeyA',
	'KeyB',
	'KeyC',
	'KeyD',
	'KeyE',
	'KeyF',
	'KeyG',
	'KeyH',
	'KeyI',
	'KeyJ',
	'KeyK',
	'KeyL',
	'KeyM',
	'KeyN',
	'KeyO',
	'KeyP',
	'KeyQ',
	'KeyR',
	'KeyS',
	'KeyT',
	'KeyU',
	'KeyV',
	'KeyW',
	'KeyX',
	'KeyY',
	'KeyZ',
	'Minus',
	'Period',
	'Quote',
	'Semicolon',
	'Slash',
	'AltLeft',
	'AltRight',
	'Backspace',
	'CapsLock',
	'ContextMenu',
	'ControlLeft',
	'ControlRight',
	'Enter',
	'SuperLeft',
	'SuperRight',
	'ShiftLeft',
	'ShiftRight',
	'Space',
	'Tab',
	'Convert',
	'KanaMode',
	'Lang1',
	'Lang2',
	'Lang3',
	'Lang4',
	'Lang5',
	'NonConvert',
	'Delete',
	'End',
	'Help',
	'Home',
	'Insert',
	'PageDown',
	'PageUp',
	'ArrowDown',
	'ArrowLeft',
	'ArrowRight',
	'ArrowUp',
	'NumLock',
	'Numpad0',
	'Numpad1',
	'Numpad2',
	'Numpad3',
	'Numpad4',
	'Numpad5',
	'Numpad6',
	'Numpad7',
	'Numpad8',
	'Numpad9',
	'NumpadAdd',
	'NumpadBackspace',
	'NumpadClear',
	'NumpadClearEntry',
	'NumpadComma',
	'NumpadDecimal',
	'NumpadDivide',
	'NumpadEnter',
	'NumpadEqual',
	'NumpadHash',
	'NumpadMemoryAdd',
	'NumpadMemoryClear',
	'NumpadMemoryRecall',
	'NumpadMemoryStore',
	'NumpadMemorySubtract',
	'NumpadMultiply',
	'NumpadParenLeft',
	'NumpadParenRight',
	'NumpadStar',
	'NumpadSubtract',
	'Escape',
	'Fn',
	'FnLock',
	'PrintScreen',
	'ScrollLock',
	'Pause',
	'BrowserBack',
	'BrowserFavorites',
	'BrowserForward',
	'BrowserHome',
	'BrowserRefresh',
	'BrowserSearch',
	'BrowserStop',
	'Eject',
	'LaunchApp1',
	'LaunchApp2',
	'LaunchMail',
	'MediaPlayPause',
	'MediaSelect',
	'MediaStop',
	'MediaTrackNext',
	'MediaTrackPrevious',
	'Power',
	'Sleep',
	'AudioVolumeDown',
	'AudioVolumeMute',
	'AudioVolumeUp',
	'WakeUp',
	'Meta',
	'Hyper',
	'Turbo',
	'Abort',
	'Resume',
	'Suspend',
	'Again',
	'Copy',
	'Cut',
	'Find',
	'Open',
	'Paste',
	'Props',
	'Select',
	'Undo',
	'Hiragana',
	'Katakana',
	'F1',
	'F2',
	'F3',
	'F4',
	'F5',
	'F6',
	'F7',
	'F8',
	'F9',
	'F10',
	'F11',
	'F12',
	'F13',
	'F14',
	'F15',
	'F16',
	'F17',
	'F18',
	'F19',
	'F20',
	'F21',
	'F22',
	'F23',
	'F24',
	'F25',
	'F26',
	'F27',
	'F28',
	'F29',
	'F30',
	'F31',
	'F32',
	'F33',
	'F34',
	'F35',
]

// str gives Bevy's variant name (`KeyA`, `ShiftLeft`).
pub fn (k KeyCode) str() string {
	i := int(k)
	return if i < key_code_names.len { key_code_names[i] } else { 'Unidentified' }
}

// NamedKey is the kind of a logical `Key`: `character` for keys that type
// text, `unidentified` and `dead`, or one of the named keys (Bevy's `Key`
// variants other than `Character`, a practical subset of winit's list).
pub enum NamedKey as u16 {
	character
	unidentified
	dead
	alt
	alt_graph
	caps_lock
	control
	@fn
	fn_lock
	num_lock
	scroll_lock
	shift
	symbol
	symbol_lock
	meta
	hyper
	super
	enter
	tab
	space
	arrow_down
	arrow_left
	arrow_right
	arrow_up
	end
	home
	page_down
	page_up
	backspace
	clear
	copy
	cut
	delete
	insert
	paste
	redo
	undo
	again
	cancel
	context_menu
	escape
	execute
	find
	help
	pause
	play
	props
	@select
	zoom_in
	zoom_out
	print_screen
	power
	audio_volume_down
	audio_volume_up
	audio_volume_mute
	media_play_pause
	media_stop
	media_track_next
	media_track_previous
	browser_back
	browser_forward
	browser_home
	browser_refresh
	browser_search
	browser_stop
	f1
	f2
	f3
	f4
	f5
	f6
	f7
	f8
	f9
	f10
	f11
	f12
	f13
	f14
	f15
	f16
	f17
	f18
	f19
	f20
	f21
	f22
	f23
	f24
}

const named_key_names = ['Character', 'Unidentified', 'Dead', 'Alt', 'AltGraph', 'CapsLock', 'Control',
	'Fn', 'FnLock', 'NumLock', 'ScrollLock', 'Shift', 'Symbol', 'SymbolLock', 'Meta', 'Hyper',
	'Super', 'Enter', 'Tab', 'Space', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'ArrowUp', 'End',
	'Home', 'PageDown', 'PageUp', 'Backspace', 'Clear', 'Copy', 'Cut', 'Delete', 'Insert', 'Paste',
	'Redo', 'Undo', 'Again', 'Cancel', 'ContextMenu', 'Escape', 'Execute', 'Find', 'Help', 'Pause',
	'Play', 'Props', 'Select', 'ZoomIn', 'ZoomOut', 'PrintScreen', 'Power', 'AudioVolumeDown',
	'AudioVolumeUp', 'AudioVolumeMute', 'MediaPlayPause', 'MediaStop', 'MediaTrackNext',
	'MediaTrackPrevious', 'BrowserBack', 'BrowserForward', 'BrowserHome', 'BrowserRefresh',
	'BrowserSearch', 'BrowserStop', 'F1', 'F2', 'F3', 'F4', 'F5', 'F6', 'F7', 'F8', 'F9', 'F10',
	'F11', 'F12', 'F13', 'F14', 'F15', 'F16', 'F17', 'F18', 'F19', 'F20', 'F21', 'F22', 'F23',
	'F24']

// str gives Bevy's variant name (`Enter`, `ArrowLeft`).
pub fn (n NamedKey) str() string {
	i := int(n)
	return if i < named_key_names.len { named_key_names[i] } else { 'Unidentified' }
}

// Key is a key's logical meaning under the current layout and modifiers
// (Bevy's `Key`): the text it types (`Key.character('a')`) or a named key
// (`Key.named(.enter)`). Bevy's `Key` is an enum with a string payload; a
// struct keeps `==` cheap and works in `ButtonInput[Key]`.
pub struct Key {
pub:
	name NamedKey // `.character` for text keys
	text string   // the typed text for `.character`, the dead key's char for `.dead`
}

// Key.character returns the key that types `text` (Bevy's
// `Key::Character`).
pub fn Key.character(text string) Key {
	return Key{
		name: .character
		text: text
	}
}

// Key.named returns a named key (Bevy's `Key::Enter` and the others).
pub fn Key.named(name NamedKey) Key {
	return Key{
		name: name
	}
}

// is_character reports whether the key types text.
pub fn (k Key) is_character() bool {
	return k.name == .character
}

// str prints like Bevy's `Debug`: `Character("a")`, `Enter`.
pub fn (k Key) str() string {
	return match k.name {
		.character { 'Character("${k.text}")' }
		.unidentified { 'Unidentified(Unidentified)' }
		.dead {
			if k.text == '' { 'Dead(None)' } else { "Dead(Some('${k.text}'))" }
		}
		else { k.name.str() }
	}
}

// KeyboardInput is a key press or release (Bevy's `KeyboardInput`).
pub struct KeyboardInput {
pub:
	key_code    KeyCode // the physical key
	logical_key Key     // its meaning under the layout and modifiers
	state       ButtonState
	text        ?string // the text the press types, if any
	repeat      bool    // an OS key repeat
	window      ecs.Entity
}

// str prints like Bevy's `Debug`.
pub fn (k KeyboardInput) str() string {
	text := if t := k.text { 'Some("${t}")' } else { 'None' }
	return 'KeyboardInput { key_code: ${k.key_code}, logical_key: ${k.logical_key}, state: ${k.state}, text: ${text}, repeat: ${k.repeat}, window: ${k.window} }'
}

// KeyboardFocusLost is sent when no window has keyboard focus any more
// (Bevy's `KeyboardFocusLost`); the keyboard system releases every key.
pub struct KeyboardFocusLost {}

// KeyboardInputSystem updates `ButtonInput[KeyCode]` and `ButtonInput[Key]`
// from `KeyboardInput` messages (Bevy's `keyboard_input_system`), and
// releases every key on `KeyboardFocusLost`.
pub struct KeyboardInputSystem {
mut:
	codes  ecs.ResMut[ButtonInput[KeyCode]]
	keys   ecs.ResMut[ButtonInput[Key]]
	inputs ecs.MessageReader[KeyboardInput]
	lost   ecs.MessageReader[KeyboardFocusLost]
}

// run applies the frame's keyboard messages.
pub fn (mut s KeyboardInputSystem) run() ! {
	// bypass: clearing must not mark the resources changed.
	mut codes := s.codes.bypass()
	mut keys := s.keys.bypass()
	codes.clear()
	keys.clear()
	msgs := s.inputs.read()
	if msgs.len > 0 {
		codes = s.codes.get_mut()
		keys = s.keys.get_mut()
	}
	for m in msgs {
		if m.state == .pressed {
			codes.press(m.key_code)
			keys.press(m.logical_key)
		} else {
			codes.release(m.key_code)
			keys.release(m.logical_key)
		}
	}
	if !s.lost.is_empty() {
		codes = s.codes.get_mut()
		codes.release_all()
		s.lost.clear()
	}
}
