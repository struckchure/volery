#!/usr/bin/env -S v run

// taffy_fixtures.vsh converts Taffy's XML layout fixtures into V test tables for
// `pkg/ui/layout` (T8f). Run it again only when `vendor/taffy` moves:
//
//   v run tools/taffy_fixtures.vsh
//
// Reads vendor/taffy/tests/xml/{flex,block,leaf,blockflex,contain}/*.xml (Taffy
// v0.14.0, test data only: nothing in vendor/taffy is built) and writes
// pkg/ui/layout/fixtures_<dir>_<n>_test.v. Each fixture becomes a table row: the
// node tree in pre-order (style as a `Style` literal, leaf text for the Ahem
// measure function) and the expected layout. The harness mirrors Taffy's
// tests/xml.rs and tests/common/src/lib.rs: positions and sizes must match within
// 0.1, scroll sizes only where the fixture gives them.
//
// Fixtures that use features this port leaves out are skipped (counted in the
// summary): named grid lines and template areas, float/clear, `flex-wrap: balance`
// and `flex-line-count` (Taffy
// features Bevy does not enable). Known failures are listed in `known_failures`
// below and documented in pkg/ui/layout/FIXTURES.md.
import os
import encoding.xml
import strings

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))
const xml_dir = os.join_path(root, 'vendor', 'taffy', 'tests', 'xml')
const out_dir = os.join_path(root, 'pkg', 'ui', 'layout')
const dirs = ['flex', 'block', 'leaf', 'blockflex', 'contain', 'grid', 'blockgrid', 'gridflex']!
const chunk_size = 300

// known_failures are fixtures converted but expected to fail (see FIXTURES.md).
const known_failures = []string{}

struct Converted {
	name string
	code string
}

fn main() {
	for f in os.ls(out_dir) or { [] } {
		if f.starts_with('fixtures_') && f.ends_with('_test.v') {
			os.rm(os.join_path(out_dir, f))!
		}
	}
	mut total := 0
	mut skipped := map[string]int{}
	for d in dirs {
		mut files := os.ls(os.join_path(xml_dir, d))!
		files.sort()
		mut rows := []Converted{}
		for f in files {
			if !f.ends_with('.xml') {
				continue
			}
			raw := os.read_file(os.join_path(xml_dir, d, f))!
			doc := xml.XMLDocument.from_string(raw) or {
				eprintln('cannot parse ${d}/${f}: ${err}')
				exit(1)
			}
			code := convert(doc.root) or {
				skipped[err.msg()]++
				continue
			}
			rows << Converted{doc.root.attributes['name'], code}
		}
		total += rows.len
		mut chunk := 0
		for start := 0; start < rows.len; start += chunk_size {
			chunk++
			end := if start + chunk_size < rows.len { start + chunk_size } else { rows.len }
			write_chunk(d, chunk, rows[start..end])!
		}
		println('${d}: ${rows.len} fixtures in ${chunk} files')
	}
	// Generated files follow `v fmt`, like every V file in the repository.
	mut cmd := [@VEXE, 'fmt', '-w']
	for f in os.ls(out_dir)! {
		if f.starts_with('fixtures_') && f.ends_with('_test.v') {
			cmd << os.join_path(out_dir, f)
		}
	}
	res := os.exec(cmd)
	if res.exit_code != 0 {
		eprintln(res.output)
		exit(1)
	}
	println('converted ${total} fixtures')
	mut reasons := skipped.keys()
	reasons.sort()
	for r in reasons {
		println('skipped ${skipped[r]}: ${r}')
	}
}

fn elements(n xml.XMLNode) []xml.XMLNode {
	mut r := []xml.XMLNode{}
	for c in n.children {
		if c is xml.XMLNode {
			r << c
		}
	}
	return r
}

fn child(n xml.XMLNode, name string) !xml.XMLNode {
	for c in elements(n) {
		if c.name == name {
			return c
		}
	}
	return error('missing <${name}>')
}

fn text_of(n xml.XMLNode) string {
	for c in n.children {
		if c is string {
			return c
		}
	}
	return ''
}

struct NodeRec {
	parent   int
	style    string
	grid     string
	text     string
	has_text bool
	vertical bool
	x        string
	y        string
	w        string
	h        string
	sw       string
	sh       string
}

fn convert(t xml.XMLNode) !string {
	rounding := t.attributes['use-rounding'] or { 'true' } == 'true'
	viewport := child(t, 'viewport')!
	input_node := elements(child(t, 'input')!)[0]
	expect := elements(child(t, 'expectations')!)[0]
	mut nodes := []NodeRec{}
	walk_node(input_node, expect, -1, mut nodes)!
	// Styles and texts are deduplicated per fixture; nodes are encoded as
	// `parent style text vertical x y w h sw sh` records separated by `;` (text -1
	// for none, scroll sizes -1 when not checked). Large struct literal tables are
	// slow to compile in C; strings are not.
	mut styles := []string{}
	mut texts := []string{}
	mut recs := []string{}
	for n in nodes {
		mut si := styles.index(n.style)
		if si < 0 {
			si = styles.len
			styles << n.style
		}
		mut ti := -1
		if n.has_text {
			ti = texts.index(n.text)
			if ti < 0 {
				ti = texts.len
				texts << n.text
			}
		}
		v := if n.vertical { 1 } else { 0 }
		recs << '${n.parent} ${si} ${ti} ${v} ${n.x} ${n.y} ${n.w} ${n.h} ${n.sw} ${n.sh} ${n.grid}'
	}
	mut sb := strings.new_builder(1024)
	sb.writeln('\tFixture{')
	sb.writeln("\t\tname:     '${t.attributes['name']}'")
	sb.writeln('\t\trounding: ${rounding}')
	vw := available(viewport.attributes['width'] or { 'max-content' })
	vh := available(viewport.attributes['height'] or { 'max-content' })
	sb.writeln('\t\tviewport: AvailableSize{${vw}, ${vh}}')
	sb.writeln('\t\tstyles:   [')
	for st in styles {
		sb.writeln('\t\t\tStyle{${st}},')
	}
	sb.writeln('\t\t]')
	if texts.len > 0 {
		sb.writeln('\t\ttexts:    [${texts.map("'" + escape_text(it) + "'").join(', ')}]')
	}
	sb.writeln("\t\tnodes:    '${recs.join(';')}'")
	sb.write_string('\t},')
	return sb.str()
}

fn walk_node(input xml.XMLNode, expect xml.XMLNode, parent int, mut nodes []NodeRec) ! {
	index := nodes.len
	kids := elements(input)
	expect_kids := elements(expect)
	style := style_literal(input.attributes)!
	a := input.attributes
	grid := [placement(a['grid-row-start'] or { 'auto' })!, placement(a['grid-row-end'] or {
		'auto'
	})!, placement(a['grid-column-start'] or { 'auto' })!,
		placement(a['grid-column-end'] or { 'auto' })!].join(' ')
	mut text := ''
	mut vertical := false
	mut has_text := false
	if kids.len == 0 {
		has_text = input.children.any(it is string)
		text = text_of(input).trim_space()
		vertical = (input.attributes['writing-mode'] or { '' }).contains('vertical')
	}
	e := expect.attributes
	// `resolved-rows` / `resolved-columns` are only checked by Taffy with its
	// `detailed_layout_info` feature (which Bevy does not enable); they are ignored.
	nodes << NodeRec{
		parent:   parent
		style:    style
		grid:     grid
		text:     text
		has_text: has_text
		vertical: vertical
		x:        e['x'] or { '0' }
		y:        e['y'] or { '0' }
		w:        e['width'] or { '0' }
		h:        e['height'] or { '0' }
		sw:       e['scroll_width'] or { '-1' }
		sh:       e['scroll_height'] or { '-1' }
	}
	if kids.len != expect_kids.len {
		return error('expectation tree mismatch')
	}
	for i, k in kids {
		walk_node(k, expect_kids[i], index, mut nodes)!
	}
}

fn escape_text(s string) string {
	mut sb := strings.new_builder(s.len)
	for r in s.runes() {
		if r == `​` {
			sb.write_string('\\u200b')
		} else if r == `'` || r == `\\` || r == `$` {
			sb.write_string('\\' + r.str())
		} else {
			sb.write_string(r.str())
		}
	}
	return sb.str()
}

fn available(v string) string {
	return match v {
		'max-content' { 'max_content' }
		'min-content' { 'min_content' }
		else { 'definite(${num(v.trim_string_right('px'))})' }
	}
}

fn num(v string) string {
	f := v.f64()
	if f == f64(i64(f)) && f < 1e15 && f > -1e15 {
		return '${i64(f)}'
	}
	if !v.contains('.') && !v.contains('e') {
		return v + '.0'
	}
	return v
}

fn dimension(v string) !string {
	if v.contains('calc') {
		return error('calc()')
	}
	if v.ends_with('px') {
		return 'length(${num(v.trim_string_right('px'))})'
	}
	if v.ends_with('%') {
		return 'pct(${num(v.trim_string_right('%'))})'
	}
	return match v {
		'auto' { 'dim_auto' }
		'min-content' { 'Dimension{kind: .min_content}' }
		'max-content' { 'Dimension{kind: .max_content}' }
		'fit-content' { 'Dimension{kind: .fit_content}' }
		'stretch' { 'Dimension{kind: .stretch}' }
		'content' { 'Dimension{kind: .content}' }
		else { dimension_fn(v)! }
	}
}

fn dimension_fn(v string) !string {
	if v.starts_with('fit-content(') && v.ends_with(')') {
		inner := v['fit-content('.len..v.len - 1].trim_space()
		if inner.ends_with('px') {
			return 'Dimension{.fit_content_px, ${num(inner.trim_string_right('px'))}}'
		}
		if inner.ends_with('%') {
			return 'Dimension{.fit_content_percent, f32(${num(inner.trim_string_right('%'))}) / 100}'
		}
	}
	return error('unsupported dimension `${v}`')
}

fn align_items(v string) !string {
	parts := v.split(' ')
	mut safety := '.unsafe'
	mut kw := parts[0]
	if parts.len == 2 {
		if parts[0] == 'safe' {
			safety = '.safe'
		}
		kw = parts[1]
	}
	kws := ['start', 'end', 'flex-start', 'flex-end', 'self-start', 'self-end', 'center', 'baseline',
		'stretch']
	if kw !in kws {
		return error('unsupported alignment `${v}`')
	}
	return 'AlignItems{.${kw.replace('-', '_')}, ${safety}}'
}

fn align_content(v string) !string {
	parts := v.split(' ')
	mut safety := '.unsafe'
	mut kw := parts[0]
	if parts.len == 2 {
		if parts[0] == 'safe' {
			safety = '.safe'
		}
		kw = parts[1]
	}
	kws := ['start', 'end', 'flex-start', 'flex-end', 'center', 'stretch', 'space-between',
		'space-evenly', 'space-around']
	if kw !in kws {
		return error('unsupported alignment `${v}`')
	}
	return 'AlignContent{.${kw.replace('-', '_')}, ${safety}}'
}

fn keyword(v string, allowed []string) !string {
	if v !in allowed {
		return error('unsupported keyword `${v}`')
	}
	return '.' + v.replace('-', '_')
}

// style_literal returns the fields of a `Style` literal for the non-default
// attributes, in a fixed order.
fn style_literal(a map[string]string) !string {
	for k in a.keys() {
		if k in ['grid-template-areas', 'grid-area', 'grid-row', 'grid-column'] {
			return error('named grid lines or areas')
		}
		if k.starts_with('grid') && a[k].contains('[') {
			return error('named grid lines or areas')
		}
		if k in ['float', 'clear'] {
			return error('float layout')
		}
		if k == 'flex-line-count' {
			return error('flex-wrap: balance')
		}
	}
	mut f := []string{}
	if v := a['display'] {
		match v {
			'grid' { f << 'display: .grid' }
			'flow-root' { f << 'display: .flow_root' }
			else { f << 'display: ${keyword(v, ['flex', 'block', 'none'])!}' }
		}
	}
	if v := a['box-sizing'] {
		f << 'box_sizing: ${keyword(v, ['border-box', 'content-box'])!}'
	}
	if v := a['direction'] {
		if v == 'rtl' {
			f << 'direction: .rtl'
		}
	}
	ox := a['overflow-x'] or { 'visible' }
	oy := a['overflow-y'] or { 'visible' }
	if ox != 'visible' || oy != 'visible' {
		f << 'overflow: OverflowPoint{${keyword(ox, ['visible', 'clip', 'hidden', 'scroll'])!}, ${keyword(oy, [
			'visible',
			'clip',
			'hidden',
			'scroll',
		])!}}'
	}
	if v := a['scrollbar-width'] {
		f << 'scrollbar_width: ${num(v)}'
	}
	if v := a['contain'] {
		f << match v {
			'layout' { 'contain: .layout' }
			'paint' { 'contain: .paint' }
			'content' { 'contain: Contain.layout | .paint' }
			'none' { '' }
			else { return error('unsupported contain `${v}`') }
		}
	}
	if v := a['position'] {
		f << 'position: ${keyword(v, ['relative', 'absolute'])!}'
	}
	push(mut f, 'inset', rect(a, ['left', 'right', 'top', 'bottom'], 'dim_auto')!)
	push(mut f, 'size', size(a, 'width', 'height', 'dim_auto')!)
	push(mut f, 'min_size', size(a, 'min-width', 'min-height', 'dim_auto')!)
	push(mut f, 'max_size', size(a, 'max-width', 'max-height', 'dim_auto')!)
	if v := a['aspect-ratio'] {
		f << 'aspect_ratio: ${num(v)}'
	}
	push(mut f, 'margin', rect(a, ['margin-left', 'margin-right', 'margin-top', 'margin-bottom'], 'dim_zero')!)
	push(mut f, 'padding', rect(a, ['padding-left', 'padding-right', 'padding-top', 'padding-bottom'],
		'dim_zero')!)
	push(mut f, 'border', rect(a, ['border-left', 'border-right', 'border-top', 'border-bottom'], 'dim_zero')!)
	if v := a['align-items'] {
		f << 'align_items: ${align_items(v)!}'
	}
	if v := a['align-self'] {
		f << 'align_self: ${align_items(v)!}'
	}
	if v := a['justify-items'] {
		f << 'justify_items: ${align_items(v)!}'
	}
	if v := a['justify-self'] {
		f << 'justify_self: ${align_items(v)!}'
	}
	if v := a['align-content'] {
		f << 'align_content: ${align_content(v)!}'
	}
	if v := a['justify-content'] {
		f << 'justify_content: ${align_content(v)!}'
	}
	push(mut f, 'gap', size(a, 'column-gap', 'row-gap', 'dim_zero')!)
	if v := a['text-align'] {
		f << match v {
			'auto' { '' }
			'-webkit-left' { 'text_align: .legacy_left' }
			'-webkit-right' { 'text_align: .legacy_right' }
			'-webkit-center' { 'text_align: .legacy_center' }
			else { return error('unsupported text-align `${v}`') }
		}
	}
	if v := a['flex-direction'] {
		f << 'flex_direction: ${keyword(v, ['row', 'column', 'row-reverse', 'column-reverse'])!}'
	}
	if v := a['flex-wrap'] {
		if v.contains('balance') {
			return error('flex-wrap: balance')
		}
		f << 'flex_wrap: ${keyword(v.replace('nowrap', 'no-wrap'), ['no-wrap', 'wrap', 'wrap-reverse'])!}'
	}
	if v := a['flex-grow'] {
		f << 'flex_grow: ${num(v)}'
	}
	if v := a['flex-shrink'] {
		f << 'flex_shrink: ${num(v)}'
	}
	if v := a['flex-basis'] {
		f << 'flex_basis: ${dimension(v)!}'
	}
	if v := a['grid-template-rows'] {
		template(v)!
		f << "grid_template_rows: tpl('${v}')"
	}
	if v := a['grid-template-columns'] {
		template(v)!
		f << "grid_template_columns: tpl('${v}')"
	}
	if v := a['grid-auto-rows'] {
		auto_tracks(v)!
		f << "grid_auto_rows: auto_tpl('${v}')"
	}
	if v := a['grid-auto-columns'] {
		auto_tracks(v)!
		f << "grid_auto_columns: auto_tpl('${v}')"
	}
	if v := a['grid-auto-flow'] {
		f << match v.trim_space() {
			'row' { '' }
			'column' { 'grid_auto_flow: .column' }
			'row dense', 'dense', 'dense row' { 'grid_auto_flow: .row_dense' }
			'column dense', 'dense column' { 'grid_auto_flow: .column_dense' }
			else { return error('unsupported grid-auto-flow `${v}`') }
		}
	}
	// grid-row / grid-column go into the node records (see `convert`).
	return f.filter(it != '').join(', ')
}

fn push(mut f []string, field string, value string) {
	if value != '' {
		f << '${field}: ${value}'
	}
}

fn size(a map[string]string, w string, h string, default string) !string {
	if w !in a && h !in a {
		return ''
	}
	ws := if v := a[w] { dimension(v)! } else { default }
	hs := if v := a[h] { dimension(v)! } else { default }
	return 'DimensionSize{${ws}, ${hs}}'
}

fn rect(a map[string]string, keys []string, default string) !string {
	mut any := false
	mut parts := []string{}
	for k in keys {
		if v := a[k] {
			any = true
			parts << dimension(v)!
		} else {
			parts << default
		}
	}
	if !any {
		return ''
	}
	return 'DimensionRect{${parts.join(', ')}}'
}

fn write_chunk(dir string, chunk int, rows []Converted) ! {
	ident := 'fixtures_${dir}_${chunk}'
	mut sb := strings.new_builder(64 * 1024)
	sb.writeln('// Code generated by tools/taffy_fixtures.vsh from vendor/taffy/tests/xml/${dir}; DO NOT EDIT.')
	sb.writeln('// Taffy layout fixtures (https://github.com/DioxusLabs/taffy, MIT), v0.14.0.')
	sb.writeln('module layout')
	sb.writeln('')
	sb.writeln(harness)
	sb.writeln('')
	sb.writeln('fn test_${ident}() {')
	sb.writeln('\trun_fixtures(${ident})')
	sb.writeln('}')
	sb.writeln('')
	listed := rows.filter(it.name in known_failures)
	if listed.len == 0 {
		sb.writeln('const known_failures = []string{}')
	} else {
		sb.writeln('const known_failures = [')
		for r in listed {
			sb.writeln("\t'${r.name}',")
		}
		sb.writeln(']')
	}
	sb.writeln('')
	sb.writeln('const ${ident} = [')
	for r in rows {
		sb.writeln(r.code)
	}
	sb.writeln(']')
	os.write_file(os.join_path(out_dir, '${ident}_test.v'), sb.str())!
}

// harness is written into every generated file: V compiles each test file on its
// own, so test files cannot share helpers.
const harness = "struct FixtureNode {
	parent   int
	style    int
	text     int
	vertical bool
	x        f32
	y        f32
	w        f32
	h        f32
	sw       f32
	sh       f32
	grid_row    GridPlacementLine
	grid_column GridPlacementLine
}

fn decode_placement(s string) GridPlacement {
	return match s[0] {
		`l` { grid_line(s[1..].int()) }
		`s` { grid_span(s[1..].int()) }
		else { grid_auto }
	}
}

struct Fixture {
	name     string
	rounding bool
	viewport AvailableSize
	styles   []Style
	texts    []string
	nodes    string
}

fn parse_nodes(s string) []FixtureNode {
	mut out := []FixtureNode{}
	for rec in s.split(';') {
		v := rec.split(' ')
		out << FixtureNode{v[0].int(), v[1].int(), v[2].int(), v[3] == '1', v[4].f32(), v[5].f32(), v[6].f32(), v[7].f32(), v[8].f32(), v[9].f32(), GridPlacementLine{decode_placement(v[10]), decode_placement(v[11])}, GridPlacementLine{decode_placement(v[12]), decode_placement(v[13])}}
	}
	return out
}

struct AhemText {
	text     string
	vertical bool
}

@[inline]
fn pct(v f32) Dimension {
	return percent(v / 100)
}


// Grid track lists are parsed at run time (long track lists compile slowly as
// literals). The generator validated them already.
fn split_top_level(v string, sep u8) []string {
	mut parts := []string{}
	mut depth := 0
	mut start := 0
	for i, c in v {
		if c == `(` {
			depth++
		} else if c == `)` {
			depth--
		} else if c == sep && depth == 0 {
			parts << v[start..i]
			start = i + 1
		}
	}
	parts << v[start..]
	return parts.map(it.trim_space()).filter(it != '')
}

fn track_dim(v string) Dimension {
	return if v.ends_with('px') {
		length(v.trim_string_right('px').f32())
	} else if v.starts_with('fit-content(') {
		inner := v['fit-content('.len..v.len - 1].trim_space()
		if inner.ends_with('%') {
			Dimension{.fit_content_percent, inner.trim_string_right('%').f32() / 100}
		} else {
			Dimension{.fit_content_px, inner.trim_string_right('px').f32()}
		}
	} else if v.ends_with('%') {
		pct(v.trim_string_right('%').f32())
	} else if v.ends_with('fr') {
		fr(v.trim_string_right('fr').f32())
	} else if v == 'min-content' {
		Dimension{kind: .min_content}
	} else if v == 'max-content' {
		Dimension{kind: .max_content}
	} else {
		dim_auto
	}
}

fn track_of(v string) TrackSizingFunction {
	if v.starts_with('minmax(') {
		args := split_top_level(v['minmax('.len..v.len - 1], `,`)
		return minmax(track_dim(args[0]), track_dim(args[1]))
	}
	return track(track_dim(v))
}

fn tpl(v string) []GridTemplateComponent {
	mut out := []GridTemplateComponent{}
	for p in split_top_level(v, ` `) {
		if p == 'none' {
			continue
		}
		if p.starts_with('repeat(') {
			args := split_top_level(p['repeat('.len..p.len - 1], `,`)
			tracks := split_top_level(args[1], ` `).map(track_of(it))
			out << match args[0] {
				'auto-fill' { GridTemplateRepetition{.auto_fill, 0, tracks} }
				'auto-fit' { GridTemplateRepetition{.auto_fit, 0, tracks} }
				else { GridTemplateRepetition{.count, args[0].int(), tracks} }
			}
		} else {
			out << track_of(p)
		}
	}
	return out
}

fn auto_tpl(v string) []TrackSizingFunction {
	return split_top_level(v, ` `).map(track_of(it))
}


// ahem_measure is Taffy's test measure function for Ahem text: every glyph is a
// 10x10 square and lines break only at zero-width spaces.
fn ahem_measure(known Size, available AvailableSize, ctx ?&AhemText) Size {
	if known.both_axis_defined() {
		return known
	}
	c := ctx or { return Size{or_f32(known.width, 0), or_f32(known.height, 0)} }
	lines := c.text.split('\\u200b')
	mut min_line := 0
	mut max_line := 0
	for l in lines {
		if l.len > min_line {
			min_line = l.len
		}
		max_line += l.len
	}
	inline_known := if c.vertical { known.height } else { known.width }
	block_known := if c.vertical { known.width } else { known.height }
	inline_avail := if c.vertical { available.height } else { available.width }
	mut inline_size := inline_known
	if is_none(inline_size) {
		inline_size = match inline_avail.kind {
			.min_content { f32(min_line) * 10 }
			.max_content { f32(max_line) * 10 }
			.definite { f32_min(inline_avail.value, f32(max_line) * 10) }
		}
	}
	inline_size = f32_max(inline_size, f32(min_line) * 10)
	mut block_size := block_known
	if is_none(block_size) {
		inline_line_length := int(inline_size / 10)
		mut line_count := 1
		mut current := 0
		for l in lines {
			if current + l.len > inline_line_length {
				if current > 0 {
					line_count++
				}
				current = l.len
			} else {
				current += l.len
			}
		}
		block_size = f32(line_count) * 10
	}
	measured := if c.vertical { Size{block_size, inline_size} } else { Size{inline_size, block_size} }
	return Size{or_f32(known.width, measured.width), or_f32(known.height, measured.height)}
}

fn fixture_measure(inputs LayoutInput, _ NodeId, ctx ?&AhemText, style &Style) LayoutOutput {
	return compute_leaf_layout(inputs, style, fn [ctx] (known Size, available AvailableSize) Size {
		return ahem_measure(known, available, ctx)
	})
}

@[inline]
fn near(a f32, b f32) bool {
	d := a - b
	return d < 0.1 && d > -0.1
}

// run_fixture lays out one fixture and returns a description of the mismatches.
fn run_fixture(f Fixture) string {
	nodes := parse_nodes(f.nodes)
	mut tree := new_taffy_tree[AhemText]()
	if f.rounding {
		tree.enable_rounding()
	} else {
		tree.disable_rounding()
	}
	mut child_count := []int{len: nodes.len}
	for n in nodes {
		if n.parent >= 0 {
			child_count[n.parent]++
		}
	}
	mut ids := []NodeId{cap: nodes.len}
	for i, n in nodes {
		mut style := f.styles[n.style]
		style.grid_row = n.grid_row
		style.grid_column = n.grid_column
		id := if child_count[i] == 0 && n.text >= 0 {
			tree.new_leaf_with_context(style, AhemText{f.texts[n.text], n.vertical})
		} else {
			tree.new_leaf(style)
		}
		if n.parent >= 0 {
			tree.add_child(ids[n.parent], id) or { return err.msg() }
		}
		ids << id
	}
	tree.compute_layout_with_context(ids[0], f.viewport, fixture_measure) or { return err.msg() }
	mut errors := []string{}
	for i, n in nodes {
		l := tree.layout(ids[i]) or { return err.msg() }
		mut ok := near(l.location.x, n.x) && near(l.location.y, n.y) && near(l.size.width, n.w)
			&& near(l.size.height, n.h)
		if n.sw >= 0 && !(near(l.scroll_width(), n.sw) && near(l.scroll_height(), n.sh)) {
			ok = false
		}
		if !ok {
			errors << 'node \${i}: expected [x \${n.x} y \${n.y} w \${n.w} h \${n.h} sw \${n.sw} sh \${n.sh}], got [x \${l.location.x} y \${l.location.y} w \${l.size.width} h \${l.size.height} sw \${l.scroll_width()} sh \${l.scroll_height()}]'
		}
	}
	return errors.join('; ')
}

fn run_fixtures(fixtures []Fixture) {
	mut failed := []string{}
	mut unexpected_passes := []string{}
	for f in fixtures {
		msg := run_fixture(f)
		known := f.name in known_failures
		if msg != '' && !known {
			failed << '\${f.name}: \${msg}'
		} else if msg == '' && known {
			unexpected_passes << f.name
		}
	}
	for m in failed {
		eprintln('FAIL \${m}')
	}
	for m in unexpected_passes {
		eprintln('PASS (listed as a known failure) \${m}')
	}
	assert failed.len == 0
	assert unexpected_passes.len == 0
}"

// split_top_level splits on `sep` outside parentheses.
fn split_top_level(v string, sep u8) []string {
	mut parts := []string{}
	mut depth := 0
	mut start := 0
	for i, c in v {
		if c == `(` {
			depth++
		} else if c == `)` {
			depth--
		} else if c == sep && depth == 0 {
			parts << v[start..i]
			start = i + 1
		}
	}
	parts << v[start..]
	return parts.map(it.trim_space()).filter(it != '')
}

fn track_dimension(v string) !string {
	if v.ends_with('fr') {
		return 'fr(${num(v.trim_string_right('fr'))})'
	}
	if v.starts_with('fit-content(') {
		return dimension_fn(v)!
	}
	return dimension(v)!
}

fn track_fn(v string) !string {
	if v.starts_with('minmax(') && v.ends_with(')') {
		args := split_top_level(v['minmax('.len..v.len - 1], `,`)
		if args.len != 2 {
			return error('bad minmax `${v}`')
		}
		return 'minmax(${track_dimension(args[0])!}, ${track_dimension(args[1])!})'
	}
	return 'track(${track_dimension(v)!})'
}

fn template(v string) !string {
	mut out := []string{}
	for p in split_top_level(v, ` `) {
		if p == 'none' {
			continue
		}
		if p.starts_with('repeat(') && p.ends_with(')') {
			args := split_top_level(p['repeat('.len..p.len - 1], `,`)
			if args.len != 2 {
				return error('bad repeat `${p}`')
			}
			kind := match args[0] {
				'auto-fill' { '.auto_fill, 0' }
				'auto-fit' { '.auto_fit, 0' }
				else { '.count, ${args[0]}' }
			}
			mut tracks := []string{}
			for tr in split_top_level(args[1], ` `) {
				tracks << track_fn(tr)!
			}
			out << 'rep(${kind}, [${tracks.join(', ')}])'
		} else {
			out << 'single(${track_fn(p)!})'
		}
	}
	if out.len == 0 {
		return '[]GridTemplateComponent{}'
	}
	return '[${out.join(', ')}]'
}

fn auto_tracks(v string) !string {
	mut tracks := []string{}
	for tr in split_top_level(v, ` `) {
		tracks << track_fn(tr)!
	}
	return '[${tracks.join(', ')}]'
}

// placement encodes a grid placement for a node record: `a` (auto), `l<line>` or
// `s<span>`.
fn placement(v string) !string {
	t := v.trim_space()
	if t == 'auto' {
		return 'a'
	}
	if t.starts_with('span ') {
		n := t[5..].trim_space()
		if !n.is_int() {
			return error('named grid lines or areas')
		}
		return 's${n}'
	}
	if !t.is_int() {
		return error('named grid lines or areas')
	}
	return 'l${t}'
}
