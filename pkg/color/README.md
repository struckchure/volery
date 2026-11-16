# volery.pkg.color

Bevy 0.20's `bevy_color`: colour spaces, conversions along Bevy's routes and colour operations. Spec: [Phase 1](../docs/phases/phase-01-foundation-libraries.md) §3.6.

```sh
V_MACOS_V3_NO_FALLBACK=1 v -W test color
V_MACOS_V3_NO_FALLBACK=1 v -W -d volery_scalar_math test color   # pure-V sqrt/powf, no assembly
```

`v test color` includes the palette submodules (`color/palettes/*`). `tools/check.vsh` builds these tests with cc (`cc_test_dirs`), which links the palette tests the way programs link `volery.pkg.color`.

| Path | What |
|---|---|
| `common.v` | Module doc; Rust's `f32::max` / `min` / `clamp` / `as u8` rules, `to_radians` / `to_degrees`, u8 packing, `lerp_hue` |
| `srgba.v` | `Srgba`, the sRGB transfer function, hex parsing and formatting (`HexColorError`) |
| `linear_rgba.v` | `LinearRgba` |
| `hsx.v` | `Hsla`, `Hsva`, `Hwba` |
| `xyza.v` | `Xyza` |
| `lab.v` | `Laba`, `Lcha`; Lab ↔ Xyza and Lch ↔ Lab |
| `oklab.v` | `Oklaba`, `Oklcha`; Oklab ↔ LinearRgba and Oklch ↔ Oklab |
| `okhsx.v` | `Okhsla`, `Okhsva`, `Okhwba`; Okhsl / Okhsv ↔ Oklab and Okhwb ↔ Okhsv |
| `okcolor_convert.v` | Bevy's `okcolor_convert.rs`: Ottosson's Okhsl / Okhsv algorithms with Bevy's patches, and Bevy's copy of musl's `cbrtf` |
| `routes.v` | Every conversion T12b adds that goes through another space, generated from Bevy's `From` impls |
| `color.v` | The `Color` sum type |
| `range.v` | `ColorRange[T]` (Bevy's `ColorRange` for `Range<T>`) |
| `gradient.v` | `ColorCurve[T]`, a `curve.Curve[T]` through evenly spaced colours on `curve.EvenCore`, and `EvenCoreError` (an alias of `curve.EvenCoreError`) |
| `primaries.v` | `Chromaticity`, `RgbPrimaries` (BT.709, BT.2020, Display P3, ACEScg) and `matrix_to` |
| `reference_colors.v` | Bevy's `test_colors.rs` fixture (test builds only) and `assert_approx_eq` |
| `palettes/basic/` | `volery.pkg.color.palettes.basic`: Bevy's 16 CSS1 colours (`basic.red`, …) |
| `palettes/css/` | `volery.pkg.color.palettes.css`: Bevy's 132 CSS4 / X11 colours, plus the 15 `basic` colours css.rs re-exports |
| `palettes/tailwind/` | `volery.pkg.color.palettes.tailwind`: Bevy's 242 Tailwind 3.4.1 colours (`tailwind.amber_50`, …) |

## Conventions

- **Structs with Bevy's field names** (`red`, `green`, `blue`, `alpha`; `hue`, `saturation`, `lightness`; …), all `f32`, in Bevy's order. `LinearRgba` is 16 bytes, red first, as Bevy's `#[repr(C)]` struct.
- **Constructors are module-level functions named `<type>_<fn>`**, as glam's are in `volery.pkg.math`: `srgba_new(r, g, b, a)` (Bevy's `Srgba::new`), `srgba_rgb(r, g, b)`, `srgba_rgb_u8`, `srgba_rgba_u8`, `srgba_hex`, `hsla_hsl`, `hsva_hsv`, `hwba_hwb`, `xyza_xyz`, `laba_lab`, `lcha_lch`, `oklaba_lab`, `oklcha_lch`, `okhsla_hsl`, `okhsva_hsv`, `okhwba_hwb`, `<type>_sequential_dispersed`, `<type>_gray`, `<type>_from_f32_array`, `<type>_from_u8_array`, `<type>_from_vec4`, …
  - Unlike `math.vec3(…)`, `Srgba::new` is `srgba_new`, not `srgba`: the bare names (`srgb`, `srgba`, `hsl`, `linear_rgb`, `oklch`, …) are the `Color` sum type's constructors, which Bevy code calls far more often (`Color::srgb(1.0, 0.0, 0.0)` is `color.srgb(1.0, 0.0, 0.0)`).
- **Constants are module-level, `<type>_<name>`**: `srgba_black`, `srgba_none`, `srgba_white`, `srgba_red`, `linear_rgba_nan`, `xyza_d65_white`, `laba_cie_epsilon` / `laba_cie_kappa`, `<type>_black` / `<type>_white` (Bevy's `Gray::BLACK` / `WHITE`), `<type>_zero` (`VectorSpace::ZERO`) for the component-wise vector spaces, and `color_white` / `color_black` / `color_none` (Bevy's `Color::WHITE` / `BLACK` / `NONE`).
- **Traits become methods** with Bevy's names:
  - `Luminance`: `luminance`, `with_luminance`, `darker`, `lighter`.
  - `Mix`: `mix`, `mix_assign`. `Gray::gray` is `<type>_gray(lightness)`.
  - `Alpha`: `with_alpha`, `alpha()`, `set_alpha`, `is_fully_transparent`, `is_fully_opaque`. V allows a method with a field's name, so `c.alpha` and `c.alpha()` both work.
  - `Hue`: `with_hue`, `hue()`, `set_hue`, `rotate_hue`. `Saturation`: `with_saturation`, `saturation()`, `set_saturation`.
  - `EuclideanDistance`: `distance`, `distance_squared` (alpha ignored).
  - `ColorToComponents`: `to_f32_array`, `to_f32_array_no_alpha`, `to_vec4` (`math.Vec4`), `to_vec3`; the `from_*` half is module-level.
  - `ColorToPacked`: `to_u8_array`, `to_u8_array_no_alpha`; `from_*` module-level.
  - `impl_componentwise_vector_space!` (`Srgba`, `LinearRgba`, `Xyza`, `Laba`, `Oklaba`, `Okhsla`): `+`, `-`, `neg()`, `mul_scalar`, `div_scalar`, and `interpolate_stable` (`StableInterpolate` through `VectorSpace::lerp`: `a * (1 - t) + b * t`).
  - Each type has exactly the traits Bevy implements for it: `Hue` on the hue spaces (`Hsla`, `Hsva`, `Hwba`, `Lcha`, `Oklcha`, `Okhsla`, `Okhsva`, `Okhwba`), `Saturation` on `Hsla`, `Hsva`, `Okhsla`, `Okhsva`, `Luminance` on all but `Hsva`, `Hwba`, `Okhsva`, `Okhwba`, `EuclideanDistance` on `Srgba`, `LinearRgba`, `Oklaba`, `Oklcha` (Oklcha's includes the hue component, as Bevy's).
- **Conversions are `to_<space>()` methods along Bevy's routes**, so a conversion does exactly the arithmetic Bevy's `From` chain does, in the same order, and rounds the same way:

  | Space | Defined directly against | Every other space goes through |
  |---|---|---|
  | `Srgba` | `LinearRgba` (transfer function), `Hwba` (Smith's HWB) | `LinearRgba` for `Xyza`; `Hwba` for `Hsva`, `Hsla` |
  | `LinearRgba` | `Srgba`, `Xyza` (Lindbloom's D65 matrices) | `Srgba` for `Hwba`, `Hsva`, `Hsla` |
  | `Hwba` | `Srgba`, `Hsva` | `Srgba` for `LinearRgba`, `Xyza` |
  | `Hsva` | `Hwba`, `Hsla` | `Hwba` for everything else |
  | `Hsla` | `Hsva` | `Hsva` for everything else |
  | `Xyza` | `LinearRgba` | `LinearRgba` for `Srgba`, then on from there |
  | `Laba` | `Xyza` (Lindbloom), `Lcha` (polar form) | `Xyza` for the RGB, hue and Oklab spaces; `Oklaba` for `Oklcha`, `Okhsla`, `Okhsva`; `Okhsva` for `Okhwba` |
  | `Lcha` | `Laba` | `Laba` for `Srgba`, `LinearRgba`, `Xyza`; `Hsva` for `Hsla`; `Hwba` for `Hsva`; `Srgba` for `Hwba`; `LinearRgba` for `Oklaba`; `Oklaba` for `Oklcha`, `Okhsla`, `Okhsva`; `Okhsva` for `Okhwba` |
  | `Oklaba` | `LinearRgba` (Ottosson's matrices), `Oklcha`, `Okhsla`, `Okhsva` | `Xyza` for `Laba`; `Okhsva` for `Okhwba`; `LinearRgba` for everything else |
  | `Oklcha` | `Oklaba` | `Okhsva` for `Okhwba`; `Oklaba` for everything else |
  | `Okhsla` | `Oklaba` (Ottosson's Okhsl) | `Okhsva` for `Okhwba`; `Oklaba` for everything else |
  | `Okhsva` | `Oklaba` (Ottosson's Okhsv), `Okhwba` | `Oklaba` for everything else |
  | `Okhwba` | `Okhsva` | `Okhsva` for everything else |

  From the six T12a spaces: `Laba` through `Xyza`; `Lcha` through `Laba` from `Srgba`, `LinearRgba` and `Xyza`, and from the hue spaces along their own route toward `Srgba` (`Hsla` → `Hsva` → `Hwba` → `Srgba`); `Oklaba` through `LinearRgba`; `Oklcha`, `Okhsla`, `Okhsva` through `Oklaba`; `Okhwba` through `Okhsva`.

  The table follows Bevy's 156 `From` impls between the 13 spaces exactly: each impl is either direct or `X::from(value).into()` through one space, and `to_<space>()` does the same, so a conversion such as `Hsla` → `Lcha` (via `Hsva` → `Hwba` → `Srgba` → `Xyza` → `Laba`) does Bevy's arithmetic step for step. The test files check that each direct call equals its explicit chain bit for bit. Each type also has its own `to_<space>()`, returning the colour unchanged. `routes.v` is generated from Bevy's sources (the intermediate space of every impl that names one), and cites the Bevy file of each.
- **Bevy's numeric details:** sRGB's transfer function passes values ≤ 0 through unchanged (`srgba_gamma_function`, `srgba_gamma_function_inverse`); `with_luminance` does not clamp (Bevy PR 25394); packing to u8 is `round(clamp(v, 0, 1) * 255)` with Rust's saturating `as u8`; `f32::max` / `min` ignore a NaN operand and `f32::clamp` keeps it, as in Rust. Maths goes through `volery.pkg.math.ops` and `volery.pkg.math.libm` (`powf`, `fmodf`, `rem_euclid`, `sqrt`); no C.

## T12a: `Srgba`, `LinearRgba`, `Hsla`, `Hsva`, `Hwba`, `Xyza`

Bevy 0.20 `bevy_color/src/srgba.rs`, `linear_rgba.rs`, `hsla.rs`, `hsva.rs`, `hwba.rs`, `xyza.rs`, `test_colors.rs`; `color_ops.rs` for the trait methods these types implement.

- **API coverage:** every public item of the six types: constructors, constants, `with_*`, `Luminance`, `Mix`, `Gray`, `Alpha`, `Hue`, `Saturation`, `EuclideanDistance`, `ColorToComponents`, `ColorToPacked`, the component-wise vector space, `StableInterpolate`, the `From` conversions among these six, `Srgba::hex` / `to_hex` / `rgb_u8` / `rgba_u8` / `gamma_function(_inverse)`, `LinearRgba::as_u32`, `Hsla::sequential_dispersed`, `HexColorError`.
- **Hex:** `srgba_hex` returns `!Srgba` with a `HexColorError` whose `kind` is `.parse`, `.length` or `.char`, and whose `msg()` is Bevy's message. It reproduces Rust's `from_str_radix`, so a leading `+` is accepted (`"+ff"`) as in Bevy. `.char` exists for parity; neither Bevy nor `srgba_hex` produces it.
- **Fixture:** `reference_colors.v` is `test_colors.rs` converted by script, values verbatim, 20 colours. It compiles to an empty list outside test builds (`$if test`), as Bevy's is `#[cfg(test)]`. The filename avoids V's reserved `test_` prefix for a non-test module.
- **Tests:** Bevy's 19 for these files, with the same names (prefixed `hsla_` / `hsva_` / `hwba_` where three files' tests share `hsx_test.v`) and cited lines:

  | Bevy file | Tests | V file |
  |---|---|---|
  | `srgba.rs` | 4 | `srgba_test.v` |
  | `linear_rgba.rs` | 4 | `linear_rgba_test.v` |
  | `hsla.rs` | 5 | `hsx_test.v` |
  | `hsva.rs` | 2 | `hsx_test.v` |
  | `hwba.rs` | 2 | `hsx_test.v` |
  | `xyza.rs` | 2 | `xyza_test.v` |

  `interpolate.rs`'s `test_color_stable_interpolate` and `color_ops.rs`'s `test_gray` are in `ops_test.v` whole since T13a. Our own: the routes (each conversion equals its explicit chain bit for bit), the transfer function's pass-through of values ≤ 0, u8 packing and NaN, `to_hex`, the `+` hex prefix, `as_u32`, `LinearRgba`'s layout, the fixture's linear values against the transfer function, and HWB's sector switch for out-of-range and NaN hues.

## T12b: `Laba`, `Lcha`, `Oklaba`, `Oklcha`, `Okhsla`, `Okhsva`, `Okhwba` and `Color`

Bevy 0.20 `bevy_color/src/laba.rs`, `lcha.rs`, `oklaba.rs`, `oklcha.rs`, `okhsla.rs`, `okhsva.rs`, `okhwba.rs`, `okcolor_convert.rs`, `color.rs`.

- **API coverage:** every public item of the seven types: constructors, constants (`Laba::CIE_EPSILON` / `CIE_KAPPA` as `laba_cie_epsilon` / `laba_cie_kappa`, exact f32 divisions as in Rust), `with_*`, `sequential_dispersed` (`Lcha`, `Oklcha`, `Okhsla`), and the traits each implements (Conventions above); all 156 conversions among the 13 spaces. `Color`: every constructor (`srgb`, `srgba`, `srgb_from_array`, `srgb_u8`, `srgba_u8`, `srgb_u32`, `srgba_u32`, `linear_rgb(a)`, `hsl(a)`, `hsv(a)`, `hwb(a)`, `lab(a)`, `lch(a)`, `oklab(a)`, `oklch(a)`, `xyz(a)`, `okhsl(a)`, `okhsv(a)`, `okhwb(a)`), `WHITE` / `BLACK` / `NONE`, `to_linear`, `From<Color>` for every space (`to_<space>()`), `Alpha`, `Luminance`, `Hue` (with `rotate_hue`), `Saturation`, `Mix`, `EuclideanDistance` and `TryStableInterpolate` (`try_interpolate_stable`, failing with `math.MismatchedUnitsError`).
- **`Color` is a V sum type** of the 13 structs. Wrapping a space is a cast, `Color(srgba_rgb(1, 0, 0))` (Bevy's derived `From`); `match` and `is` work on it as on any sum type. Its luminance, hue, saturation and distance go through the space Bevy's `color.rs` picks per variant: Oklch (`ChosenColorSpace`) for luminance of HSV / HWB / Okhsv / Okhwb, for hue of sRGB / linear / Lab / Oklab / XYZ, and for distance of everything but sRGB, linear, Oklab and Oklch; HSL for saturation of the spaces without one (Okhsv for Okhwb). Results stay in the variant's space, as Bevy's `*x = …into()` does.
- **Bit-for-bit details:** Rust's `f32::to_radians` / `to_degrees` factors (`0x3c8efa35`, `0x42652ee1`) in `to_radians` / `to_degrees`; Oklab's cube root is Bevy's own copy of musl's `cbrtf` (`libm_cbrtf`, "to fix precision issue on Windows CI"), which `oklab_test.v` checks against `volery.pkg.math.libm.cbrtf` over a sweep of every exponent (identical); Lab's cube root is `ops::cbrt` as in Bevy. Bevy's patches to Ottosson's `ok_color.h` are kept: two Halley steps instead of one, and no NaN for pure black and white.
- **Tests:** Bevy's 24 for these files, with the same names (prefixed per space where files share a test file) and cited lines:

  | Bevy file | Tests | V file |
  |---|---|---|
  | `laba.rs` | 2 | `lab_test.v` |
  | `lcha.rs` | 3 | `lab_test.v` |
  | `oklaba.rs` | 3 | `oklab_test.v` |
  | `oklcha.rs` | 3 | `oklab_test.v` |
  | `okhsla.rs` | 4 | `okhsx_test.v` |
  | `okhsva.rs` | 4 | `okhsx_test.v` |
  | `okhwba.rs` | 5 | `okhsx_test.v` |

  (`interpolate.rs` and `color_ops.rs`'s `test_gray` cover these types too; they are in `ops_test.v`, T13a.) Our own: the routes (bit-for-bit chains), the CIE constants, Bevy's `cbrtf` against libm's, each type's traits, and in `color_test.v` the fixture round trip of every colour through all 13 spaces (sRGB → space → sRGB and the fixture's stored value → sRGB, both within 0.001) and `Color`'s constructors, conversions, alpha, luminance, hue, saturation, mix, distance and `try_interpolate_stable`. `color.rs` has no tests of its own.

## T13a: operations, ranges, gradients, primaries

Bevy 0.20 `bevy_color/src/color_ops.rs`, `color_difference.rs`, `color_range.rs`, `color_gradient.rs`, `interpolate.rs`, `primaries.rs`.

- **Operations:** Bevy's colour traits (`Luminance`, `Mix`, `Gray`, `Alpha`, `Hue`, `Saturation`, `EuclideanDistance`, `StableInterpolate`) are methods on each type from T12a and T12b (Conventions above); T13a ports their tests and checks the rules the spec names: `mix` works in the space of the colour it is called on (also for `Color`, which converts the other colour first), hue spaces mix along the shortest arc (`lerp_hue`), `rotate_hue` wraps with `rem_euclid`, and `with_luminance` does not clamp (PR 25394). `Srgba::with_luminance` passes its target through the sRGB transfer function before scaling in linear space, exactly as Bevy's does (`srgba.rs:244`), so `srgba.with_luminance(x).luminance()` is `gamma(x)`, not `x`; the test pins this.
- **`ColorRange[T]`:** Bevy implements its `ColorRange` trait for `Range<T>`; here it is a struct, `color_range(start, end)`, with `at(factor)` mixing in the colours' space with the factor clamped to [0, 1] (NaN kept, as Rust's `clamp`). Any type with `mix` works, `Color` included.
- **`ColorCurve[T]`:** `color_curve(colors)!` (Bevy's `ColorCurve::new`) over [0, n - 1]; it satisfies `curve.Curve[T]`, so `curve.sample`, `curve.map` and the other `curve` functions apply, and it also has `sample_clamped` as a method. Like Bevy's, it is built on the curve module's `EvenCore` (since T11b), and `EvenCoreError` / `EvenCoreErrorKind` are aliases of `curve.EvenCoreError` / `curve.EvenCoreErrorKind` (`.not_enough_samples` with the count, `.unbounded_domain`, Bevy's messages), as Bevy's `bevy_color` uses `bevy_curve`'s.
- **Primaries:** `Chromaticity` (`chromaticity_new`, `chromaticity_d65`, `chromaticity_d60`, `to_xyza`) and `RgbPrimaries` (`rgb_primaries_bt709`, `_bt2020`, `_display_p3`, `_aces_cg`, `matrix_to`), with Bevy's arithmetic: the RGB-to-XYZ matrices are derived in f64 (`math.DMat3`, Lindbloom's method) and `matrix_to` rounds to `math.Mat3` once. `rgb_to_xyz_dmat3` stays private, as in Bevy.
- **Tests:** Bevy's, with the same names and cited lines:

  | Bevy file | Tests | V file |
  |---|---|---|
  | `color_ops.rs` | 3 (`test_rotate_hue`, `test_hue_wrap`, `test_gray`) | `ops_test.v` |
  | `interpolate.rs` | 1 (`test_color_stable_interpolate`) | `ops_test.v` |
  | `color_range.rs` | 1 (`test_color_range`) | `range_test.v` |
  | `color_gradient.rs` | 1 (`test_color_curve`) | `gradient_test.v` |
  | `primaries.rs` | 5 | `primaries_test.v` |

  T12a and T12b had ported `test_gray` and `test_color_stable_interpolate` in parts, one per type file; they are now one test each in `ops_test.v`, as in Bevy. Since T13b the tests use `basic.red`, `basic.blue`, `basic.lime` and `basic.white`, as Bevy's do. Our own: `Srgba`'s `Gray` and `Xyza`'s D65 white, `with_luminance` without clamping in every space with `Luminance`, `mix`'s shortest arc and space for hue types and `Color`, `ColorRange` of `Color` and of a hue space, `ColorCurve`'s errors, messages, clamping and exact samples, and the primaries' constants and identity matrices.
- **Divergences:** `Chromaticity{}` and `RgbPrimaries{}` are all zeros (Bevy's `Default` is D65 and BT.709; use the constants). `Alpha` for `f32` (Bevy implements it on the scalar) is not provided: V cannot add methods to `f32` outside vlib. `ColorCurve`'s reflection and serde are not provided.

## T13b: palettes and hex

Bevy 0.20 `bevy_color/src/palettes/basic.rs`, `css.rs`, `tailwind.rs`; hex is in `srgba.v` (T12a).

- **Palettes are submodules, one per Bevy module:** `import volery.pkg.color.palettes.css` then `css.alice_blue`, as Bevy's `palettes::css::ALICE_BLUE`. Names are Bevy's in snake case (`AMBER_50` is `amber_50`); each is an `Srgba` with Bevy's literal values, and a comment gives its hex. The todo listed `color/palettes/css.v` and so on; V needs a directory per module, so they are `color/palettes/css/css.v`.
- **Counts, checked by script against Bevy's sources:** `basic` 16, `css` 132 of its own plus the 15 `basic` colours css.rs re-exports with `pub use crate::palettes::basic::*` (V has no re-export, so css defines `black = basic.black` and so on; css's own `aqua` shadows basic's, with the same value, as in Bevy), `tailwind` 242.
- **Exact values:** Rust parses each f32 literal directly, V through f64. The script checked every literal with exact decimal arithmetic: none rounds differently, so every constant has Bevy's bits. The generated tests (`palettes/*/*_test.v`) assert each constant's four components bit for bit, that `to_hex()` gives its documented hex, and for `basic` and `tailwind` (bytes / 255) that `srgba_hex` of that hex gives the constant back exactly. The generator is not committed; the tests carry its output.
- **Hex:** `srgba_hex` and `to_hex` with `HexColorError` arrived in T12a with Bevy's `hex_color` test (`srgba.rs`), which is Bevy's whole hex API, so there is no separate `hex.v`.
- **Link fix found by the palette tests:** they are the first tests that import `volery.pkg.color` as a module. Built with cc they failed to link: `primaries.v` called the generic `Mat3T[f64].as_mat3`, which `volery.pkg.math` never instantiates itself, so the instance was in neither cached object (the module-cache bug in `math/README.md`). `matrix_to` now converts with `dmat3_to_mat3`, glam's element-wise cast written out. The default tcc build did not show it, so `color` is now in `check.vsh`'s `cc_test_dirs`.
- **Tests:** palettes have no Bevy tests; with them all 54 `bevy_color` tests pass (T12a 19, T12b 24, T13a 11), plus ours.

## Divergences

- **Zero values:** a V zero value is all zeros (`Srgba{}` is transparent black). Bevy's `Default` is white for `Srgba`, `LinearRgba` and `Hsla` / `Hsva` (`(0, 0, 1, 1)`), black for `Hwba` (`(0, 0, 1, 1)`) and `Xyza` (`(0, 0, 0, 1)`), `(1, 0, 0, 1)` for `Laba`, `Lcha`, `Oklaba`, `Oklcha` (white, but `Lcha`'s and `Oklcha`'s hue differ from `lcha_white` / `oklcha_white`), `(0, 0, 1, 1)` for `Okhsla` / `Okhsva` (white) and `Okhwba` (black); use the named constants. `Color`'s zero value is an all-zero `Srgba`; Bevy's `Default` is `color_white` (linear white).
- **Operators:** `c * s`, `s * c` and `c / s` are `mul_scalar` / `div_scalar`; unary `-` is `neg()`; `+=` and `-=` work through V's operators.
- **`set_alpha`, `set_hue`, `set_saturation` on `Color`** replace the whole value (`c = c.with_alpha(a)`), with the same result as Bevy's in-place update.
- **Not provided:** `Debug` formatting (V's default `str()` is used), `Reflect`, `serde`, `bytemuck`, `encase` (`LinearRgba` is plain 16-byte data, so it can be copied to a GPU buffer as is), `wgpu_types::Color` conversion, the `StandardColor` marker trait and Rust's tuple conversions.
- **`HexColorError::Parse`** carries Rust's `ParseIntError`; ours carries no detail beyond the kind.
