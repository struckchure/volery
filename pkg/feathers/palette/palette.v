module palette

import volery.pkg.color

// The Feathers standard color palette, ported from Bevy 0.20
// `bevy_feathers/src/palette.rs`.

// transparent: transparent
pub const transparent = color.oklcha(0.0, 0.0, 0.0, 0.0)
// black: #000000
pub const black = color.oklcha(0.0, 0.0, 0.0, 1.0)
// gray_0: #1F1F24 - window background
pub const gray_0 = color.oklcha(0.2414, 0.0095, 285.67, 1.0)
// gray_1: #2A2A2E - pane background
pub const gray_1 = color.oklcha(0.2866, 0.0072, 285.93, 1.0)
// gray_2: #36373B - item background
pub const gray_2 = color.oklcha(0.3373, 0.0071, 274.77, 1.0)
// gray_3: #46474D - item background (active)
pub const gray_3 = color.oklcha(0.3992, 0.0101, 278.38, 1.0)
// warm_gray_1: #414142 - border
pub const warm_gray_1 = color.oklcha(0.3757, 0.0017, 286.32, 1.0)
// light_gray_1: #B1B1B2 - bright label text
pub const light_gray_1 = color.oklcha(0.7607, 0.0014, 286.37, 1.0)
// light_gray_2: #838385 - dim label text
pub const light_gray_2 = color.oklcha(0.6106, 0.003, 286.31, 1.0)
// light_gray_mix: #c0c3cf - mix with background to produce text fill
pub const light_gray_mix = color.oklcha(0.8185, 0.0171, 274.77, 1.0)
// white: #FFFFFF - button label text
pub const white = color.oklcha(1.0, 0.000000059604645, 90.0, 1.0)
// accent: #206EC9 - call-to-action and selection color
pub const accent = color.oklcha(0.542, 0.1594, 255.4, 1.0)
// x_axis: #AB4051 - for X-axis inputs and drag handles
pub const x_axis = color.oklcha(0.5232, 0.1404, 13.84, 1.0)
// y_axis: #5D8D0A - for Y-axis inputs and drag handles
pub const y_axis = color.oklcha(0.5866, 0.1543, 129.84, 1.0)
// z_axis: #2160A3 - for Z-axis inputs and drag handles
pub const z_axis = color.oklcha(0.4847, 0.1249, 253.08, 1.0)
// w_axis: #e0ded7 - for Alpha color channel and W-axis inputs and drag handles
pub const w_axis = color.oklcha(0.9, 0.01, 95.0, 1.0)
