module feathers

import math as fmath
import strconv

// The values, limits and units of the Feathers number input, ported from
// Bevy 0.20 `bevy_feathers/src/controls/number_input.rs` (the widget itself
// is in number_input.v).
//
// Differences from Bevy: the `NumberInputValue` and `NumberInputRange` enums
// with payloads are structs with a `NumberFormat` kind (`NumberInputValue.f32(v)`
// for `NumberInputValue::F32(v)`, `NumberInputRange.f32(start, end)` for
// `NumberInputRange::F32(start..=end)`); the `UnitsFormat` trait is an
// interface whose methods are prefixed (`units_id`, `format_units`,
// `parse_units`: common interface method names cost compiler memory), and
// Bevy's `StandardUnitKind` trait with its blanket `UnitsFormat` impl is a
// `StandardUnitKind` struct (the unit table and indexes) implementing
// `UnitsFormat`. Numbers are formatted and parsed as Rust's `Display` and
// `str::parse` do.

// NumberFormat says what format of numbers is edited; it selects the type
// of the emitted `ValueChange` (Bevy's `NumberFormat`).
pub enum NumberFormat {
	f32 // a 32-bit float (the default)
	f64 // a 64-bit float
	i32 // a 32-bit integer
	i64 // a 64-bit integer
}

// NumberInputValue is a number in one of the `NumberFormat`s (Bevy's
// `NumberInputValue` enum). As a component on a `FeathersNumberInput` it is
// the displayed value: insert a new one to change it. The default is
// `NumberInputValue.f32(0)`.
pub struct NumberInputValue {
pub:
	format NumberFormat
	// float_value holds an `f32` or `f64` value (an `f32` converts exactly).
	float_value f64
	// int_value holds an `i32` or `i64` value.
	int_value i64
}

// NumberInputValue.f32 is Bevy's `NumberInputValue::F32`.
pub fn NumberInputValue.f32(v f32) NumberInputValue {
	return NumberInputValue{
		format:      .f32
		float_value: f64(v)
	}
}

// NumberInputValue.f64 is Bevy's `NumberInputValue::F64`.
pub fn NumberInputValue.f64(v f64) NumberInputValue {
	return NumberInputValue{
		format:      .f64
		float_value: v
	}
}

// NumberInputValue.i32 is Bevy's `NumberInputValue::I32`.
pub fn NumberInputValue.i32(v i32) NumberInputValue {
	return NumberInputValue{
		format:    .i32
		int_value: i64(v)
	}
}

// NumberInputValue.i64 is Bevy's `NumberInputValue::I64`.
pub fn NumberInputValue.i64(v i64) NumberInputValue {
	return NumberInputValue{
		format:    .i64
		int_value: v
	}
}

// as_f32 returns an `f32` value (other formats are converted).
pub fn (v NumberInputValue) as_f32() f32 {
	return f32(v.as_f64())
}

// as_f64 returns the value as an `f64` (Bevy's `as_f64`).
pub fn (v NumberInputValue) as_f64() f64 {
	return match v.format {
		.f32, .f64 { v.float_value }
		.i32, .i64 { f64(v.int_value) }
	}
}

// as_i32 returns an `i32` value (floats are truncated).
pub fn (v NumberInputValue) as_i32() i32 {
	return i32(v.as_i64())
}

// as_i64 returns an `i64` value (floats are truncated).
pub fn (v NumberInputValue) as_i64() i64 {
	return match v.format {
		.f32, .f64 { i64(v.float_value) }
		.i32, .i64 { v.int_value }
	}
}

// str formats the value as Rust's `Display` does: "1", "0.5", "-3" (Bevy's
// `impl Display for NumberInputValue`).
pub fn (v NumberInputValue) str() string {
	return match v.format {
		.f32 { display_f32_value(f32(v.float_value)) }
		.f64 { display_f64_value(v.float_value) }
		.i32, .i64 { v.int_value.str() }
	}
}

// NumberInputValue.parse_from parses `value` in format `fmt`, as Rust's
// `str::parse` does (Bevy's `parse_from`).
pub fn NumberInputValue.parse_from(value string, fmt NumberFormat) !NumberInputValue {
	return match fmt {
		.f32 {
			f := parse_rust_float(value) or {
				return error("Could not parse '${value}' as f32")
			}
			NumberInputValue.f32(f32(f))
		}
		.f64 {
			f := parse_rust_float(value) or {
				return error("Could not parse '${value}' as f64")
			}
			NumberInputValue.f64(f)
		}
		.i32 {
			i := parse_rust_int(value, 32) or {
				return error("Could not parse '${value}' as i32")
			}
			NumberInputValue.i32(i32(i))
		}
		.i64 {
			i := parse_rust_int(value, 64) or {
				return error("Could not parse '${value}' as i64")
			}
			NumberInputValue.i64(i)
		}
	}
}

// offset_by adds `delta` (in value units), keeping the format; integers
// add the rounded delta, saturating (Bevy's `offset_by`).
pub fn (v NumberInputValue) offset_by(delta f64) NumberInputValue {
	return match v.format {
		.f32 { NumberInputValue.f32(f32(v.float_value) + f32(delta)) }
		.f64 { NumberInputValue.f64(v.float_value + delta) }
		.i32 {
			NumberInputValue.i32(i32(saturating_add_i64(v.int_value, f64_to_int_saturating(fmath.round(delta), 32), 32)))
		}
		.i64 {
			NumberInputValue.i64(saturating_add_i64(v.int_value, f64_to_int_saturating(fmath.round(delta), 64), 64))
		}
	}
}

// scale_by multiplies by `scale`, keeping the format; integers are rounded
// (Bevy's `scale_by`).
pub fn (v NumberInputValue) scale_by(scale f64) NumberInputValue {
	return match v.format {
		.f32 { NumberInputValue.f32(f32(v.float_value * scale)) }
		.f64 { NumberInputValue.f64(v.float_value * scale) }
		.i32 {
			NumberInputValue.i32(i32(f64_to_int_saturating(fmath.round(f64(v.int_value) * scale), 32)))
		}
		.i64 {
			NumberInputValue.i64(f64_to_int_saturating(fmath.round(f64(v.int_value) * scale), 64))
		}
	}
}

// NumberInputRange is an inclusive range of numbers in one format (Bevy's
// `NumberInputRange` enum of `RangeInclusive`s). The default is
// `NumberInputRange.f32(0, 0)`.
pub struct NumberInputRange {
pub:
	start NumberInputValue
	end   NumberInputValue
}

// NumberInputRange.f32 is Bevy's `NumberInputRange::F32(start..=end)`.
pub fn NumberInputRange.f32(start f32, end f32) NumberInputRange {
	return NumberInputRange{NumberInputValue.f32(start), NumberInputValue.f32(end)}
}

// NumberInputRange.f64 is Bevy's `NumberInputRange::F64(start..=end)`.
pub fn NumberInputRange.f64(start f64, end f64) NumberInputRange {
	return NumberInputRange{NumberInputValue.f64(start), NumberInputValue.f64(end)}
}

// NumberInputRange.i32 is Bevy's `NumberInputRange::I32(start..=end)`.
pub fn NumberInputRange.i32(start i32, end i32) NumberInputRange {
	return NumberInputRange{NumberInputValue.i32(start), NumberInputValue.i32(end)}
}

// NumberInputRange.i64 is Bevy's `NumberInputRange::I64(start..=end)`.
pub fn NumberInputRange.i64(start i64, end i64) NumberInputRange {
	return NumberInputRange{NumberInputValue.i64(start), NumberInputValue.i64(end)}
}

// format returns the range's number format.
pub fn (r NumberInputRange) format() NumberFormat {
	return r.start.format
}

fn (r NumberInputRange) mismatch(n NumberInputValue) bool {
	if r.start.format != n.format {
		feathers_log.warn_once('Number input range type mismatch: ${r.start.format} ${n.format}')
		return true
	}
	return false
}

// clamp clamps `n` to the range; a value of another format is returned
// unchanged, with a warning (Bevy's `clamp`).
pub fn (r NumberInputRange) clamp(n NumberInputValue) NumberInputValue {
	if r.mismatch(n) {
		return n
	}
	return match n.format {
		.f32 {
			NumberInputValue.f32(clamp_f32(f32(n.float_value), f32(r.start.float_value),
				f32(r.end.float_value)))
		}
		.f64 {
			NumberInputValue.f64(clamp_f64(n.float_value, r.start.float_value, r.end.float_value))
		}
		.i32, .i64 {
			lo := r.start.int_value
			hi := r.end.int_value
			NumberInputValue{
				format:    n.format
				int_value: if n.int_value < lo {
					lo
				} else if n.int_value > hi {
					hi
				} else {
					n.int_value
				}
			}
		}
	}
}

// wrap wraps `n` into the range (Euclidean remainder from the start); a
// value of another format is returned unchanged, with a warning (Bevy's
// `wrap`). An empty integer range returns the start (Rust panics on the
// division by zero).
pub fn (r NumberInputRange) wrap(n NumberInputValue) NumberInputValue {
	if r.mismatch(n) {
		return n
	}
	return match n.format {
		.f32 {
			start := f32(r.start.float_value)
			span := f32(r.end.float_value) - start
			NumberInputValue.f32(start + rem_euclid_f32(f32(n.float_value) - start, span))
		}
		.f64 {
			start := r.start.float_value
			span := r.end.float_value - start
			NumberInputValue.f64(start + rem_euclid_f64(n.float_value - start, span))
		}
		.i32, .i64 {
			start := r.start.int_value
			span := r.end.int_value - start
			if span == 0 {
				NumberInputValue{
					format:    n.format
					int_value: start
				}
			} else {
				mut m := (n.int_value - start) % span
				if m < 0 {
					m += if span < 0 { -span } else { span }
				}
				NumberInputValue{
					format:    n.format
					int_value: start + m
				}
			}
		}
	}
}

// thumb_position returns the position of `value` between the range's ends,
// 0 to 1 (0.5 for an empty range or another format) (Bevy's
// `thumb_position`).
pub fn (r NumberInputRange) thumb_position(value NumberInputValue) f32 {
	if r.mismatch(value) {
		return 0.5
	}
	return match value.format {
		.f32 {
			start := f32(r.start.float_value)
			end := f32(r.end.float_value)
			if end > start { (f32(value.float_value) - start) / (end - start) } else { f32(0.5) }
		}
		.f64 {
			start := r.start.float_value
			end := r.end.float_value
			if end > start { f32((value.float_value - start) / (end - start)) } else { f32(0.5) }
		}
		.i32, .i64 {
			start := r.start.int_value
			end := r.end.int_value
			if end > start {
				f32(value.int_value - start) / f32(end - start)
			} else {
				f32(0.5)
			}
		}
	}
}

// span returns `end - start` as an `f64`.
fn (r NumberInputRange) span() f64 {
	return r.end.as_f64() - r.start.as_f64()
}

// is_at_limit_min reports whether `value` is at or below the range's start
// (Bevy's `is_at_limit_min`).
fn is_at_limit_min(value NumberInputValue, r NumberInputRange) bool {
	if value.format != r.start.format {
		return false
	}
	return match value.format {
		.f32, .f64 { value.float_value <= r.start.float_value }
		.i32, .i64 { value.int_value <= r.start.int_value }
	}
}

// is_at_limit_max reports whether `value` is at or above the range's end
// (Bevy's `is_at_limit_max`).
fn is_at_limit_max(value NumberInputValue, r NumberInputRange) bool {
	if value.format != r.end.format {
		return false
	}
	return match value.format {
		.f32, .f64 { value.float_value >= r.end.float_value }
		.i32, .i64 { value.int_value >= r.end.int_value }
	}
}

// SoftLimit is the range of values reachable by dragging; typing can go
// beyond it (Bevy's `SoftLimit`).
pub struct SoftLimit {
pub:
	range NumberInputRange
}

// SoftLimit.f32 is Bevy's `SoftLimit::f32(start..=end)`.
pub fn SoftLimit.f32(start f32, end f32) SoftLimit {
	return SoftLimit{NumberInputRange.f32(start, end)}
}

// SoftLimit.f64 is Bevy's `SoftLimit::f64(start..=end)`.
pub fn SoftLimit.f64(start f64, end f64) SoftLimit {
	return SoftLimit{NumberInputRange.f64(start, end)}
}

// SoftLimit.i32 is Bevy's `SoftLimit::i32(start..=end)`.
pub fn SoftLimit.i32(start i32, end i32) SoftLimit {
	return SoftLimit{NumberInputRange.i32(start, end)}
}

// SoftLimit.i64 is Bevy's `SoftLimit::i64(start..=end)`.
pub fn SoftLimit.i64(start i64, end i64) SoftLimit {
	return SoftLimit{NumberInputRange.i64(start, end)}
}

// HardLimit is an absolute constraint on the value: values outside it are
// clamped (Bevy's `HardLimit`; similar to `SliderRange`, which only holds
// `f32`s).
pub struct HardLimit {
pub:
	range NumberInputRange
}

// HardLimit.f32 is Bevy's `HardLimit::f32(start..=end)`.
pub fn HardLimit.f32(start f32, end f32) HardLimit {
	return HardLimit{NumberInputRange.f32(start, end)}
}

// HardLimit.f64 is Bevy's `HardLimit::f64(start..=end)`.
pub fn HardLimit.f64(start f64, end f64) HardLimit {
	return HardLimit{NumberInputRange.f64(start, end)}
}

// HardLimit.i32 is Bevy's `HardLimit::i32(start..=end)`.
pub fn HardLimit.i32(start i32, end i32) HardLimit {
	return HardLimit{NumberInputRange.i32(start, end)}
}

// HardLimit.i64 is Bevy's `HardLimit::i64(start..=end)`.
pub fn HardLimit.i64(start i64, end i64) HardLimit {
	return HardLimit{NumberInputRange.i64(start, end)}
}

// NumberInputPrecision rounds the value while dragging, to `digits` decimal
// places (2: hundredths; -3: thousands); it also hints the drag speed when
// there is no soft limit or step. Typed values are not rounded (Bevy's
// `NumberInputPrecision`, default 2).
pub struct NumberInputPrecision {
pub:
	digits int = 2
}

fn (p NumberInputPrecision) round_f32(value f32) f32 {
	factor := f32(fmath.pow(10.0, f64(p.digits)))
	return f32(fmath.round(f64(value * factor))) / factor
}

fn (p NumberInputPrecision) round_f64(value f64) f64 {
	factor := fmath.pow(10.0, f64(p.digits))
	return fmath.round(value * factor) / factor
}

// round rounds a float value; integers are left as they are (Bevy's
// `round`).
pub fn (p NumberInputPrecision) round(value NumberInputValue) NumberInputValue {
	return match value.format {
		.f32 { NumberInputValue.f32(p.round_f32(f32(value.float_value))) }
		.f64 { NumberInputValue.f64(p.round_f64(value.float_value)) }
		// Decimal-place rounding only affects integers at negative precision
		// (round to 10/100/...); left as identity for now.
		.i32, .i64 { value }
	}
}

// NumberInputStep is the step size for incrementing and decrementing; it
// also sets the drag speed when there is no soft limit (Bevy's
// `NumberInputStep`, default 1).
pub struct NumberInputStep {
pub:
	step f64 = 1.0
}

// NumberInputWrap says whether the value wraps around the `HardLimit`
// (Bevy's `NumberInputWrap`).
pub enum NumberInputWrap {
	no_wrap // the default
	wrap
}

// NumberInputUnits names the `UnitsFormat` (registered in `UnitsRegistry`)
// of the quantity being edited, such as `length_meters` or `angle_degrees`
// (Bevy's `NumberInputUnits`).
pub struct NumberInputUnits {
pub:
	id string
}

// NumberInputUnits.new returns the units of a registered format (Bevy's
// `NumberInputUnits::new`).
pub fn NumberInputUnits.new(format UnitsFormat) NumberInputUnits {
	return NumberInputUnits{format.units_id()}
}

// NumberInputUnits.new_static returns the units with id `text` (Bevy's
// `new_static`).
pub fn NumberInputUnits.new_static(text string) NumberInputUnits {
	return NumberInputUnits{text}
}

// NumberInputUnits.new_inline returns the units with id `text` (Bevy's
// `new_inline`).
pub fn NumberInputUnits.new_inline(text string) NumberInputUnits {
	return NumberInputUnits{text}
}

// UnitsFormat is a kind of units (metres, seconds, degrees …) used to
// display and parse number input values; the value itself is always in the
// canonical units. Register it in `UnitsRegistry` before use (Bevy's
// `UnitsFormat` trait).
pub interface UnitsFormat {
	// units_id is the unique id, `<dimension>_<preferred_display_unit>`
	// such as `length_meters` (Bevy's `id`).
	units_id() string
	// format_units formats the value with units; `editing` may pick an
	// easier-to-type suffix (Bevy's `format`).
	format_units(value NumberInputValue, editing bool) string
	// parse_units parses a value, converting a units suffix to the
	// canonical units (Bevy's `parse`).
	parse_units(value string, fmt NumberFormat) !NumberInputValue
}

// Dimensionless is the default "no units" format: plain numbers (Bevy's
// `Dimensionless`).
pub struct Dimensionless {}

// units_id returns `none`.
pub fn (d Dimensionless) units_id() string {
	return 'none'
}

// format_units formats the bare number.
pub fn (d Dimensionless) format_units(value NumberInputValue, editing bool) string {
	return value.str()
}

// parse_units parses a bare number.
pub fn (d Dimensionless) parse_units(value string, fmt NumberFormat) !NumberInputValue {
	return NumberInputValue.parse_from(value, fmt)
}

// StandardUnitItem is one unit of a `StandardUnitKind` (Bevy's
// `StandardUnitItem`).
pub struct StandardUnitItem {
pub:
	suffixes []string // e.g. ['km']; the first is canonical
	scale    f64      // multiplies a value in this unit to get the base unit
}

// StandardUnitKind is a flat table of units with scale factors, such as
// metres and kilometres, implementing `UnitsFormat` (Bevy's
// `StandardUnitKind` trait and its blanket `UnitsFormat` impl).
pub struct StandardUnitKind {
pub:
	// id is the lookup key stored in `NumberInputUnits` (Bevy's `ID`).
	id string
	// units is the table of units.
	units []StandardUnitItem
	// canonical_index is the unit of the value itself (in `ValueChange`).
	canonical_index int
	// display_index is the unit shown (for angles: degrees, not radians).
	display_index int
	// editing_index is the unit while editing, when the display suffix is
	// hard to type (such as °).
	editing_index int
}

// units_id returns `id`.
pub fn (k StandardUnitKind) units_id() string {
	return k.id
}

// format_units converts the value to the display (or editing) unit and
// appends its suffix.
pub fn (k StandardUnitKind) format_units(value NumberInputValue, editing bool) string {
	display_unit := k.units[if editing { k.editing_index } else { k.display_index }]
	canonical_unit := k.units[k.canonical_index]
	// Convert from canonical units to display units. This is the inverse of
	// the scaling applied in `parse_units`.
	scale := canonical_unit.scale / display_unit.scale
	// Format at the value's native precision.
	display_value := match value.format {
		.f32 { display_f32_value(f32(value.float_value * scale)) }
		.f64 { display_f64_value(value.float_value * scale) }
		.i32, .i64 { display_f64_value(f64(value.int_value) * scale) }
	}
	// Append the display suffix
	return '${display_value}${display_unit.suffixes[0]}'
}

// parse_units splits the number from a units suffix and converts it to
// the canonical unit; without a suffix the display unit is assumed.
pub fn (k StandardUnitKind) parse_units(value string, fmt NumberFormat) !NumberInputValue {
	// Parse the input string, isolate the units token, find matching unit in
	// table. This will eventually be a parser to support complex exprs.
	trimmed := value.trim_space()
	// Find where the numeric part ends (after the last digit, decimal point,
	// or exponent)
	mut magnitude_end := 0
	mut has_dot := false
	mut has_exp := false
	for i, c in trimmed {
		if (c >= `0` && c <= `9`) || c == `+` || c == `-` {
			magnitude_end = i + 1
		} else if c == `.` && !has_dot && !has_exp {
			has_dot = true
			magnitude_end = i + 1
		} else if (c == `e` || c == `E`) && !has_exp {
			has_exp = true
			magnitude_end = i + 1
		} else if c == ` ` || c == `\t` {
			// Allow whitespace, but don't extend magnitude_end
		} else {
			// First non-numeric character found
			break
		}
	}
	magnitude_str := trimmed[..magnitude_end].trim_space()
	suffix_str := trimmed[magnitude_end..].trim_space()
	// Parse the magnitude
	magnitude := NumberInputValue.parse_from(magnitude_str, fmt)!
	// Find matching unit suffix
	canonical_unit := k.units[k.canonical_index]
	mut editing_unit := k.units[k.display_index]
	if suffix_str != '' {
		// Search for matching suffix in any unit
		mut found := false
		for unit in k.units {
			if suffix_str in unit.suffixes {
				editing_unit = unit
				found = true
				break
			}
		}
		if !found {
			return error("Unknown unit suffix: '${suffix_str}'")
		}
	}
	// Scale by editing units
	return magnitude.scale_by(editing_unit.scale / canonical_unit.scale)
}

// length_meters_units is the table of `LengthMeters`.
const length_meters_units = StandardUnitKind{
	id:    'length_meters'
	units: [
		// Metric
		StandardUnitItem{
			suffixes: ['m']
			scale:    1.0
		},
		StandardUnitItem{
			suffixes: ['km']
			scale:    1000.0
		},
		StandardUnitItem{
			suffixes: ['cm']
			scale:    0.01
		},
		StandardUnitItem{
			suffixes: ['mm']
			scale:    0.001
		},
		// Imperial
		StandardUnitItem{
			suffixes: ['ft']
			scale:    0.3048
		},
		StandardUnitItem{
			suffixes: ['in']
			scale:    0.0254
		},
		StandardUnitItem{
			suffixes: ['mi']
			scale:    1609.34
		},
	]
}

// time_seconds_units is the table of `TimeSeconds`.
const time_seconds_units = StandardUnitKind{
	id:    'time_seconds'
	units: [
		StandardUnitItem{
			suffixes: ['s']
			scale:    1.0
		},
		StandardUnitItem{
			suffixes: ['ks']
			scale:    1000.0
		},
		StandardUnitItem{
			suffixes: ['cs']
			scale:    0.01
		},
		StandardUnitItem{
			suffixes: ['ms']
			scale:    0.001
		},
	]
}

// angle_degrees_units is the table of `AngleDegrees`: radians internally,
// shown in degrees (°), edited with the suffix `d`.
const angle_degrees_units = StandardUnitKind{
	id:              'angle_degrees'
	units:           [
		StandardUnitItem{
			suffixes: ['rad']
			scale:    1.0
		},
		StandardUnitItem{
			suffixes: ['°']
			scale:    fmath.pi / 180.0
		},
		StandardUnitItem{
			suffixes: ['d', 'deg']
			scale:    fmath.pi / 180.0
		},
	]
	display_index:   1
	editing_index:   2
	canonical_index: 0
}

// LengthMeters is length, preferably in metres (Bevy's `LengthMeters`).
pub struct LengthMeters {}

// units_id returns `length_meters`.
pub fn (u LengthMeters) units_id() string {
	return length_meters_units.id
}

// format_units formats metres.
pub fn (u LengthMeters) format_units(value NumberInputValue, editing bool) string {
	return length_meters_units.format_units(value, editing)
}

// parse_units parses a length (m, km, cm, mm, ft, in, mi) into metres.
pub fn (u LengthMeters) parse_units(value string, fmt NumberFormat) !NumberInputValue {
	return length_meters_units.parse_units(value, fmt)
}

// TimeSeconds is time, preferably in seconds (Bevy's `TimeSeconds`).
pub struct TimeSeconds {}

// units_id returns `time_seconds`.
pub fn (u TimeSeconds) units_id() string {
	return time_seconds_units.id
}

// format_units formats seconds.
pub fn (u TimeSeconds) format_units(value NumberInputValue, editing bool) string {
	return time_seconds_units.format_units(value, editing)
}

// parse_units parses a time (s, ks, cs, ms) into seconds.
pub fn (u TimeSeconds) parse_units(value string, fmt NumberFormat) !NumberInputValue {
	return time_seconds_units.parse_units(value, fmt)
}

// AngleDegrees is an angle in radians, shown in degrees with the degree
// symbol (°), or with the suffix `d`, easier to type, while editing (Bevy's
// `AngleDegrees`).
pub struct AngleDegrees {}

// units_id returns `angle_degrees`.
pub fn (u AngleDegrees) units_id() string {
	return angle_degrees_units.id
}

// format_units formats radians as degrees.
pub fn (u AngleDegrees) format_units(value NumberInputValue, editing bool) string {
	return angle_degrees_units.format_units(value, editing)
}

// parse_units parses an angle (°, d, deg, rad) into radians.
pub fn (u AngleDegrees) parse_units(value string, fmt NumberFormat) !NumberInputValue {
	return angle_degrees_units.parse_units(value, fmt)
}

// UnitsRegistry maps unit ids to `UnitsFormat`s, so that widgets refer to
// units by id (Bevy's `UnitsRegistry`).
pub struct UnitsRegistry {
mut:
	formats map[string]UnitsFormat
}

// insert registers a units format (Bevy's `insert`).
pub fn (mut r UnitsRegistry) insert(unit_format UnitsFormat) {
	r.formats[unit_format.units_id()] = unit_format
}

// resolve looks up a units format, `Dimensionless` without units or for an
// unknown id (Bevy's `resolve`).
pub fn (r &UnitsRegistry) resolve(units ?&NumberInputUnits) UnitsFormat {
	u := units or { return Dimensionless{} }
	return r.formats[u.id] or {
		feathers_log.warn_once("Unit format '${u.id}' not found in registry, using Dimensionless")
		return Dimensionless{}
	}
}

// resolve_units is `resolve` for an optional registry resource.
fn resolve_units(r ?&UnitsRegistry, units ?&NumberInputUnits) UnitsFormat {
	reg := r or { return Dimensionless{} }
	return reg.resolve(units)
}

// display_f64_value formats `v` as Rust's `Display` for `f64` does: the
// shortest representation, never in exponent form, without a fractional
// part for whole numbers.
fn display_f64_value(v f64) string {
	if fmath.is_nan(v) {
		return 'NaN'
	}
	if fmath.is_inf(v, 1) {
		return 'inf'
	}
	if fmath.is_inf(v, -1) {
		return '-inf'
	}
	s := strconv.f64_to_str_l(v)
	return if s.ends_with('.0') { s[..s.len - 2] } else { s }
}

// display_f32_value formats `v` as Rust's `Display` for `f32` does.
fn display_f32_value(v f32) string {
	if fmath.is_nan(f64(v)) {
		return 'NaN'
	}
	if fmath.is_inf(f64(v), 1) {
		return 'inf'
	}
	if fmath.is_inf(f64(v), -1) {
		return '-inf'
	}
	s := strconv.f32_to_str_l(v)
	return if s.ends_with('.0') { s[..s.len - 2] } else { s }
}

// parse_rust_float parses a float as Rust's `str::parse::<f64>` does: an
// optional sign, then `inf`, `infinity`, `nan` (any case) or digits with an
// optional fraction and exponent; nothing else, not even spaces.
fn parse_rust_float(s string) !f64 {
	if s == '' {
		return error('empty')
	}
	mut i := 0
	neg := s[0] == `-`
	if s[0] == `+` || s[0] == `-` {
		i = 1
	}
	rest := s[i..].to_lower()
	if rest == 'inf' || rest == 'infinity' {
		return if neg { fmath.inf(-1) } else { fmath.inf(1) }
	}
	if rest == 'nan' {
		return fmath.nan()
	}
	mut digits := 0
	for i < s.len && s[i].is_digit() {
		i++
		digits++
	}
	if i < s.len && s[i] == `.` {
		i++
		for i < s.len && s[i].is_digit() {
			i++
			digits++
		}
	}
	if digits == 0 {
		return error('invalid float literal')
	}
	if i < s.len && (s[i] == `e` || s[i] == `E`) {
		i++
		if i < s.len && (s[i] == `+` || s[i] == `-`) {
			i++
		}
		mut exp_digits := 0
		for i < s.len && s[i].is_digit() {
			i++
			exp_digits++
		}
		if exp_digits == 0 {
			return error('invalid float literal')
		}
	}
	if i != s.len {
		return error('invalid float literal')
	}
	return strconv.atof64(s)
}

// parse_rust_int parses an integer of `bits` bits as Rust's `str::parse`
// does: an optional sign and decimal digits, failing on overflow.
fn parse_rust_int(s string, bits int) !i64 {
	if s == '' {
		return error('empty')
	}
	mut i := 0
	neg := s[0] == `-`
	if s[0] == `+` || s[0] == `-` {
		i = 1
	}
	if i == s.len {
		return error('invalid digit')
	}
	// Accumulate as a negative number, which reaches the minimum.
	min := if bits == 32 { i64(-2147483648) } else { i64(-9223372036854775807 - 1) }
	mut acc := i64(0)
	for i < s.len {
		c := s[i]
		if !c.is_digit() {
			return error('invalid digit')
		}
		d := i64(c - `0`)
		if acc < (min + d) / 10 {
			return error('number too large')
		}
		acc = acc * 10 - d
		if acc < min {
			return error('number too large')
		}
		i++
	}
	if neg {
		return acc
	}
	if acc == min {
		return error('number too large')
	}
	return -acc
}

// f64_to_int_saturating converts as Rust's `as i32` / `as i64` does:
// truncating, saturating at the type's limits, NaN to 0.
fn f64_to_int_saturating(v f64, bits int) i64 {
	if fmath.is_nan(v) {
		return 0
	}
	if bits == 32 {
		if v >= 2147483647.0 {
			return 2147483647
		}
		if v <= -2147483648.0 {
			return -2147483648
		}
		return i64(v)
	}
	if v >= 9223372036854775807.0 {
		return 9223372036854775807
	}
	if v <= -9223372036854775808.0 {
		return -9223372036854775807 - 1
	}
	return i64(v)
}

// saturating_add_i64 adds, saturating at the limits of `bits` bits.
fn saturating_add_i64(a i64, b i64, bits int) i64 {
	if bits == 32 {
		s := a + b
		return if s > 2147483647 {
			2147483647
		} else if s < -2147483648 {
			-2147483648
		} else {
			s
		}
	}
	if b > 0 && a > max_i64 - b {
		return max_i64
	}
	if b < 0 && a < min_i64 - b {
		return min_i64
	}
	return a + b
}

fn clamp_f32(v f32, lo f32, hi f32) f32 {
	return if v < lo {
		lo
	} else if v > hi {
		hi
	} else {
		v
	}
}

fn clamp_f64(v f64, lo f64, hi f64) f64 {
	return if v < lo {
		lo
	} else if v > hi {
		hi
	} else {
		v
	}
}

// rem_euclid_f32 is Rust's `f32::rem_euclid`.
fn rem_euclid_f32(a f32, b f32) f32 {
	r := f32(fmath.fmod(f64(a), f64(b)))
	return if r < 0 { r + f32(fmath.abs(b)) } else { r }
}

// rem_euclid_f64 is Rust's `f64::rem_euclid`.
fn rem_euclid_f64(a f64, b f64) f64 {
	r := fmath.fmod(a, b)
	return if r < 0 { r + fmath.abs(b) } else { r }
}
