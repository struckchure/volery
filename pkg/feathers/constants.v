module feathers

import volery.pkg.text
import volery.pkg.ui

// Non-themable constants of the Feathers look and feel, ported from Bevy 0.20
// `bevy_feathers/src/constants.rs`. Bevy's `fonts`, `icons` and `size`
// submodules are name prefixes. Bevy embeds the fonts and icons
// (`embedded://bevy_feathers/...`); Volery ships them under
// `assets/feathers/` and the paths are asset paths.

// fonts_regular is the default regular font path.
pub const fonts_regular = 'feathers/fonts/FiraSans-Regular.ttf'
// fonts_italic is the regular italic font path.
pub const fonts_italic = 'feathers/fonts/FiraSans-Italic.ttf'
// fonts_bold is the bold font path.
pub const fonts_bold = 'feathers/fonts/FiraSans-Bold.ttf'
// fonts_bold_italic is the bold italic font path.
pub const fonts_bold_italic = 'feathers/fonts/FiraSans-BoldItalic.ttf'
// fonts_mono is the monospace font path.
pub const fonts_mono = 'feathers/fonts/FiraMono-Medium.ttf'
// fonts_symbols is Bevy's embedded NotoSansSymbols2 subset (U+1F7D5).
pub const fonts_symbols = 'feathers/fonts/NotoSansSymbols2-U+1F7D5.ttf'

// icons_chevron_down is a downward-pointing chevron.
pub const icons_chevron_down = 'feathers/icons/chevron-down.png'
// icons_chevron_right is a right-pointing chevron.
pub const icons_chevron_right = 'feathers/icons/chevron-right.png'
// icons_x is a diagonal cross.
pub const icons_x = 'feathers/icons/x.png'

// size_row_height is the common row size for buttons, sliders, spinners.
pub const size_row_height = ui.px(24)
// size_checkbox_size is the width and height of a checkbox.
pub const size_checkbox_size = ui.px(18)
// size_header_height is the height of pane headers.
pub const size_header_height = ui.px(30)
// size_radio_size is the width and height of a radio button.
pub const size_radio_size = ui.px(18)
// size_toggle_width is the width of a toggle switch.
pub const size_toggle_width = ui.px(32)
// size_toggle_height is the height of a toggle switch.
pub const size_toggle_height = ui.px(18)
// size_header_font is the font size of dialog titles.
pub const size_header_font = text.FontSize.px(16)
// size_medium_font is the regular font size, used for most captions.
pub const size_medium_font = text.FontSize.px(14)
// size_compact_font is slightly smaller, used for text inputs.
pub const size_compact_font = text.FontSize.px(13)
// size_small_font is the small font size.
pub const size_small_font = text.FontSize.px(12)
// size_extra_small_font is the extra-small font size.
pub const size_extra_small_font = text.FontSize.px(11)
