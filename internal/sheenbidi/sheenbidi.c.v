// volery.internal.sheenbidi: the Unicode bidirectional algorithm (UAX #9)
// and script runs (UAX #24) with SheenBidi (vendor/SheenBidi, Apache 2.0).
// Only `text` may import this module (docs/modules.md allowlist).
//
// SheenBidi's one-file build is compiled by `v run tools/deps.vsh` into
// vendor/bin/SheenBidi/<commit>/libsheenbidi.a (vendor/README.md). Keep the
// directory in step with `sheenbidi_lib` there. Offsets and lengths are in
// UTF-8 bytes.
module sheenbidi

#flag -I @DIR/../../vendor/SheenBidi/Headers
#flag @DIR/../../vendor/bin/SheenBidi/cfe430e7/libsheenbidi.a

#include <SheenBidi/SheenBidi.h>

@[typedef]
struct C.SBCodepointSequence {
	stringEncoding u32
	stringBuffer   voidptr
	stringLength   uint
}

@[typedef]
struct C.SBRun {
	offset uint
	length uint
	level  u8
}

@[typedef]
struct C.SBScriptAgent {
	offset uint
	length uint
	script u8
}

fn C.SBAlgorithmCreate(seq &C.SBCodepointSequence) voidptr
fn C.SBAlgorithmRelease(algo voidptr)
fn C.SBAlgorithmCreateParagraph(algo voidptr, offset uint, length uint, base u8) voidptr
fn C.SBParagraphRelease(para voidptr)
fn C.SBParagraphGetOffset(para voidptr) uint
fn C.SBParagraphGetLength(para voidptr) uint
fn C.SBParagraphGetBaseLevel(para voidptr) u8
fn C.SBParagraphGetLevelsPtr(para voidptr) &u8
fn C.SBParagraphCreateLine(para voidptr, offset uint, length uint) voidptr
fn C.SBLineRelease(line voidptr)
fn C.SBLineGetRunCount(line voidptr) uint
fn C.SBLineGetRunsPtr(line voidptr) &C.SBRun
fn C.SBScriptLocatorCreate() voidptr
fn C.SBScriptLocatorRelease(loc voidptr)
fn C.SBScriptLocatorLoadCodepoints(loc voidptr, seq &C.SBCodepointSequence)
fn C.SBScriptLocatorMoveNext(loc voidptr) u8
fn C.SBScriptLocatorGetAgent(loc voidptr) &C.SBScriptAgent
fn C.SBScriptGetUnicodeTag(script u8) u32

// BaseLevel is a paragraph's base direction.
pub enum BaseLevel as u8 {
	ltr      = 0
	rtl      = 1
	auto_ltr = 0xfe // from the first strong character, else LTR
	auto_rtl = 0xfd // from the first strong character, else RTL
}

// Run is a run of one embedding level; odd levels are right-to-left.
pub struct Run {
pub:
	offset int
	length int
	level  u8
}

// is_rtl reports whether the run is right-to-left.
pub fn (r Run) is_rtl() bool {
	return r.level & 1 == 1
}

// Paragraph is the bidi analysis of one paragraph of a text.
pub struct Paragraph {
	text string // kept alive: SheenBidi reads it in place
mut:
	algo voidptr
	para voidptr
pub:
	offset     int
	length     int // including its paragraph separator, if any
	base_level u8
	levels     []u8 // one per byte of the paragraph
}

fn sequence(text string) C.SBCodepointSequence {
	return C.SBCodepointSequence{
		stringEncoding: 0 // SBStringEncodingUTF8
		stringBuffer:   text.str
		stringLength:   uint(text.len)
	}
}

// paragraph analyses the paragraph of `text` starting at byte `offset`; it
// ends after the next paragraph separator or at the end of the text.
pub fn paragraph(text string, offset int, base BaseLevel) !Paragraph {
	if offset < 0 || offset >= text.len {
		return error('sheenbidi: offset ${offset} outside ${text.len} bytes')
	}
	seq := sequence(text)
	algo := C.SBAlgorithmCreate(&seq)
	if isnil(algo) {
		return error('sheenbidi: out of memory')
	}
	para := C.SBAlgorithmCreateParagraph(algo, uint(offset), uint(text.len - offset),
		u8(base))
	if isnil(para) {
		C.SBAlgorithmRelease(algo)
		return error('sheenbidi: cannot analyse the paragraph at ${offset}')
	}
	n := int(C.SBParagraphGetLength(para))
	mut levels := []u8{len: n}
	if n > 0 {
		unsafe { vmemcpy(levels.data, C.SBParagraphGetLevelsPtr(para), n) }
	}
	return Paragraph{
		text:       text
		algo:       algo
		para:       para
		offset:     int(C.SBParagraphGetOffset(para))
		length:     n
		base_level: C.SBParagraphGetBaseLevel(para)
		levels:     levels
	}
}

// free releases the analysis.
pub fn (mut p Paragraph) free() {
	if !isnil(p.para) {
		C.SBParagraphRelease(p.para)
		C.SBAlgorithmRelease(p.algo)
		p.para = unsafe { nil }
		p.algo = unsafe { nil }
	}
}

// line returns the runs of the line at bytes `offset..offset + length` of
// the text (inside this paragraph) in visual order, after the line-level
// rules (L1, L2).
pub fn (p Paragraph) line(offset int, length int) ![]Run {
	if offset < p.offset || length < 0 || offset + length > p.offset + p.length {
		return error('sheenbidi: line ${offset}+${length} outside the paragraph ${p.offset}+${p.length}')
	}
	l := C.SBParagraphCreateLine(p.para, uint(offset), uint(length))
	if isnil(l) {
		return error('sheenbidi: cannot create the line ${offset}+${length}')
	}
	defer {
		C.SBLineRelease(l)
	}
	n := int(C.SBLineGetRunCount(l))
	runs := C.SBLineGetRunsPtr(l)
	mut out := []Run{cap: n}
	for i in 0 .. n {
		r := unsafe { runs[i] }
		out << Run{int(r.offset), int(r.length), r.level}
	}
	return out
}

// ScriptRun is a run of one script; `script` is its ISO 15924 tag packed
// big-endian ('Latn', 'Arab'), what HarfBuzz takes as a script.
pub struct ScriptRun {
pub:
	offset int
	length int
	script u32
}

// script_runs splits `text` into runs of one script each; common and
// inherited characters join their neighbours (UAX #24).
pub fn script_runs(text string) []ScriptRun {
	if text.len == 0 {
		return []
	}
	loc := C.SBScriptLocatorCreate()
	defer {
		C.SBScriptLocatorRelease(loc)
	}
	seq := sequence(text)
	C.SBScriptLocatorLoadCodepoints(loc, &seq)
	mut out := []ScriptRun{}
	for C.SBScriptLocatorMoveNext(loc) != 0 {
		a := C.SBScriptLocatorGetAgent(loc)
		out << ScriptRun{int(a.offset), int(a.length), C.SBScriptGetUnicodeTag(a.script)}
	}
	return out
}
