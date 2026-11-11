# volery.color

Bevy 0.20's `bevy_color`: colour spaces, conversions along Bevy's routes and colour operations. Spec: [Phase 1](../docs/phases/phase-01-foundation-libraries.md) §3.6.

```sh
V_MACOS_V3_NO_FALLBACK=1 v -W test color
V_MACOS_V3_NO_FALLBACK=1 v -W -d volery_scalar_math test color   # pure-V sqrt/powf, no assembly
```

| Path | What |
|---|---|
| `common.v` | Module doc; Rust's `f32::max` / `min` / `clamp` / `as u8` rules, u8 packing, `lerp_hue` |
| `srgba.v` | `Srgba`, the sRGB transfer function, hex parsing and formatting (`HexColorError`) |
| `linear_rgba.v` | `LinearRgba` |
| `hsx.v` | `Hsla`, `Hsva`, `Hwba` |
| `xyza.v` | `Xyza` |
| `test_colors.v` | Bevy's `test_colors.rs` fixture (test builds only) and `assert_approx_eq` |

## Conventions

- **Structs with Bevy's field names** (`red`, `green`, `blue`, `alpha`; `hue`, `saturation`, `lightness`; …), all `f32`, in Bevy's order. `LinearRgba` is 16 bytes, red first, as Bevy's `#[repr(C)]` struct.
- **Constructors are module-level functions named `<type>_<fn>`**, as glam's are in `volery.math`: `srgba_new(r, g, b, a)` (Bevy's `Srgba::new`), `srgba_rgb(r, g, b)`, `srgba_rgb_u8`, `srgba_rgba_u8`, `srgba_hex`, `hsla_hsl`, `hsva_hsv`, `hwba_hwb`, `xyza_xyz`, `hsla_sequential_dispersed`, `<type>_gray`, `<type>_from_f32_array`, `<type>_from_u8_array`, `<type>_from_vec4`, …
  - Unlike `math.vec3(…)`, `Srgba::new` is `srgba_new`, not `srgba`: the bare names (`srgb`, `srgba`, `hsl`, `linear_rgb`, …) are kept for the `Color` sum type's constructors (T12b), which Bevy code calls far more often (`Color::srgb(1.0, 0.0, 0.0)`).
- **Constants are module-level, `<type>_<name>`**: `srgba_black`, `srgba_none`, `srgba_white`, `srgba_red`, `linear_rgba_nan`, `xyza_d65_white`, `hsla_black` / `hsla_white` (Bevy's `Gray::BLACK` / `WHITE`), and `<type>_zero` (`VectorSpace::ZERO`) for the component-wise vector spaces.
- **Traits become methods** with Bevy's names:
  - `Luminance`: `luminance`, `with_luminance`, `darker`, `lighter`.
  - `Mix`: `mix`, `mix_assign`. `Gray::gray` is `<type>_gray(lightness)`.
  - `Alpha`: `with_alpha`, `alpha()`, `set_alpha`, `is_fully_transparent`, `is_fully_opaque`. V allows a method with a field's name, so `c.alpha` and `c.alpha()` both work.
  - `Hue`: `with_hue`, `hue()`, `set_hue`, `rotate_hue`. `Saturation`: `with_saturation`, `saturation()`, `set_saturation`.
  - `EuclideanDistance`: `distance`, `distance_squared` (alpha ignored).
  - `ColorToComponents`: `to_f32_array`, `to_f32_array_no_alpha`, `to_vec4` (`math.Vec4`), `to_vec3`; the `from_*` half is module-level.
  - `ColorToPacked`: `to_u8_array`, `to_u8_array_no_alpha`; `from_*` module-level.
  - `impl_componentwise_vector_space!` (`Srgba`, `LinearRgba`, `Xyza`): `+`, `-`, `neg()`, `mul_scalar`, `div_scalar`, and `interpolate_stable` (`StableInterpolate` through `VectorSpace::lerp`: `a * (1 - t) + b * t`).
- **Conversions are `to_<space>()` methods along Bevy's routes**, so a conversion does exactly the arithmetic Bevy's `From` chain does, in the same order, and rounds the same way:

  | Space | Defined directly against | Every other space goes through |
  |---|---|---|
  | `Srgba` | `LinearRgba` (transfer function), `Hwba` (Smith's HWB) | `LinearRgba` for `Xyza`; `Hwba` for `Hsva`, `Hsla` |
  | `LinearRgba` | `Srgba`, `Xyza` (Lindbloom's D65 matrices) | `Srgba` for `Hwba`, `Hsva`, `Hsla` |
  | `Hwba` | `Srgba`, `Hsva` | `Srgba` for `LinearRgba`, `Xyza` |
  | `Hsva` | `Hwba`, `Hsla` | `Hwba` for everything else |
  | `Hsla` | `Hsva` | `Hsva` for everything else |
  | `Xyza` | `LinearRgba` | `LinearRgba` for `Srgba`, then on from there |

  `hsx_test.v` and `xyza_test.v` check that each direct call equals its explicit chain bit for bit. Each type also has its own `to_<space>()`, returning the colour unchanged. T12b adds the Lab, LCH and Ok* routes.
- **Bevy's numeric details:** sRGB's transfer function passes values ≤ 0 through unchanged (`srgba_gamma_function`, `srgba_gamma_function_inverse`); `with_luminance` does not clamp (Bevy PR 25394); packing to u8 is `round(clamp(v, 0, 1) * 255)` with Rust's saturating `as u8`; `f32::max` / `min` ignore a NaN operand and `f32::clamp` keeps it, as in Rust. Maths goes through `volery.math.ops` and `volery.math.libm` (`powf`, `fmodf`, `rem_euclid`, `sqrt`); no C.

## T12a: `Srgba`, `LinearRgba`, `Hsla`, `Hsva`, `Hwba`, `Xyza`

Bevy 0.20 `bevy_color/src/srgba.rs`, `linear_rgba.rs`, `hsla.rs`, `hsva.rs`, `hwba.rs`, `xyza.rs`, `test_colors.rs`; `color_ops.rs` for the trait methods these types implement.

- **API coverage:** every public item of the six types: constructors, constants, `with_*`, `Luminance`, `Mix`, `Gray`, `Alpha`, `Hue`, `Saturation`, `EuclideanDistance`, `ColorToComponents`, `ColorToPacked`, the component-wise vector space, `StableInterpolate`, the `From` conversions among these six, `Srgba::hex` / `to_hex` / `rgb_u8` / `rgba_u8` / `gamma_function(_inverse)`, `LinearRgba::as_u32`, `Hsla::sequential_dispersed`, `HexColorError`.
- **Hex:** `srgba_hex` returns `!Srgba` with a `HexColorError` whose `kind` is `.parse`, `.length` or `.char`, and whose `msg()` is Bevy's message. It reproduces Rust's `from_str_radix`, so a leading `+` is accepted (`"+ff"`) as in Bevy. `.char` exists for parity; neither Bevy nor `srgba_hex` produces it.
- **Fixture:** `test_colors.v` is `test_colors.rs` converted by script, values verbatim, 20 colours. It compiles to an empty list outside test builds (`$if test`), as Bevy's is `#[cfg(test)]`. The spaces T12b adds (`lab`, `lch`, `oklab`, `oklch`, `okhsl`, `okhsv`, `okhwb`) are `[4]f32` until their types exist.
- **Tests:** Bevy's 19 for these files, with the same names (prefixed `hsla_` / `hsva_` / `hwba_` where three files' tests share `hsx_test.v`) and cited lines:

  | Bevy file | Tests | V file |
  |---|---|---|
  | `srgba.rs` | 4 | `srgba_test.v` |
  | `linear_rgba.rs` | 4 | `linear_rgba_test.v` |
  | `hsla.rs` | 5 | `hsx_test.v` |
  | `hsva.rs` | 2 | `hsx_test.v` |
  | `hwba.rs` | 2 | `hsx_test.v` |
  | `xyza.rs` | 2 | `xyza_test.v` |

  Also the `Srgba`, `LinearRgba` and `Xyza` parts of `interpolate.rs`'s `test_color_stable_interpolate` and the matching cases of `color_ops.rs`'s `test_gray` (the rest of both come with T12b and T13a), and our own: the routes (each conversion equals its explicit chain bit for bit), the transfer function's pass-through of values ≤ 0, u8 packing and NaN, `to_hex`, the `+` hex prefix, `as_u32`, `LinearRgba`'s layout, the fixture's linear values against the transfer function, and HWB's sector switch for out-of-range and NaN hues.

## Divergences

- **Zero values:** a V zero value is all zeros (`Srgba{}` is transparent black). Bevy's `Default` is white for `Srgba`, `LinearRgba` and `Hsla` / `Hsva` (`(0, 0, 1, 1)`), black for `Hwba` (`(0, 0, 1, 1)`) and `Xyza` (`(0, 0, 0, 1)`); use the named constants.
- **Operators:** `c * s`, `s * c` and `c / s` are `mul_scalar` / `div_scalar`; unary `-` is `neg()`; `+=` and `-=` work through V's operators.
- **Not provided:** `Debug` formatting (V's default `str()` is used), `Reflect`, `serde`, `bytemuck`, `encase` (`LinearRgba` is plain 16-byte data, so it can be copied to a GPU buffer as is), `wgpu_types::Color` conversion, the `StandardColor` marker trait and Rust's tuple conversions.
- **`HexColorError::Parse`** carries Rust's `ParseIntError`; ours carries no detail beyond the kind.
