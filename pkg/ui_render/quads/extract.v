module quads

import math as stdmath
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math
import volery.pkg.ui

// Extraction of UI nodes into drawable quads, ported from Bevy 0.20
// `bevy_ui_render/src/lib.rs` (`extract_uinode_*`), `box_shadow.rs`, `gradient.rs`,
// `debug_overlay.rs` and `ui_texture_slice_pipeline.rs` (slices and tiles are
// expanded on the CPU into plain textured quads).

// Shader flags (Bevy's `ui.wgsl` constants, plus shadow and gradient modes).
pub const flag_textured = u32(1)
pub const flag_border_left = u32(256)
pub const flag_border_top = u32(512)
pub const flag_border_right = u32(1024)
pub const flag_border_bottom = u32(2048)
pub const flag_border_any = flag_border_left | flag_border_top | flag_border_right | flag_border_bottom
pub const flag_invert = u32(4096)
pub const flag_shadow = u32(8192)
pub const flag_gradient_linear = u32(16384)
pub const flag_gradient_radial = u32(32768)
pub const flag_gradient_conic = u32(65536)
pub const flag_gradient_first = u32(131072)
pub const flag_gradient_last = u32(262144)
pub const flag_gradient_oklab = u32(524288)

// Draw order offsets within one stack index (Bevy's `stack_z_offsets`).
pub const z_box_shadow = f32(-0.1)
pub const z_background_color = f32(0.0)
pub const z_border = f32(0.01)
pub const z_gradient = f32(0.02)
pub const z_border_gradient = f32(0.03)
pub const z_image = f32(0.04)
pub const z_debug = f32(0.5)

// ExtractedUiNode is one quad to draw, in physical pixels of its camera's target.
// `transform` maps quad-local positions (origin at the quad's centre) to the target.
pub struct ExtractedUiNode {
pub mut:
	z_order   f32
	camera    ecs.Entity
	image_key string // empty: untextured
	material  string // UI material key (`MaterialNode`); empty: the UI pipeline
	image_id  asset.AssetId[image.Image]
	transform math.Affine2 = math.affine2_identity
	size      math.Vec2
	uv_min    math.Vec2
	uv_max    math.Vec2 = math.vec2(1, 1)
	color     [4]f32
	color2    [4]f32
	flags     u32
	radius_x  [4]f32 // top left, top right, bottom right, bottom left
	radius_y  [4]f32
	border    [4]f32 // left, top, right, bottom
	params    [4]f32 // gradient line / centre, shadow blur, or material values
	range     [2]f32 // gradient stop range
	clip      ?ui.CalculatedClip
}

// ExtractedUiNodes are this frame's quads (resource).
pub struct ExtractedUiNodes {
pub mut:
	nodes []ExtractedUiNode
}

// image_key is the batch key of an image: its asset key (the same string as
// `render.asset_key`, so the render side can look the image up).
pub fn image_key(id asset.AssetId[image.Image]) string {
	return if id.uuid != '' { id.uuid } else { id.index.to_bits().str() }
}

// UiExtractPlugin extracts UI nodes into `ExtractedUiNodes` after the UI stack
// (the CPU half of `ui_render.UiRenderPlugin`).
pub struct UiExtractPlugin {}

// RenderUiSystems are the UI render system sets in PostUpdate.
pub enum RenderUiSystems {
	extract
	mesh
}

// build schedules `ExtractUiNodes` after `ui.UiSystems.stack`.
pub fn (p UiExtractPlugin) build(mut a app.App) {
	a.init_resource[ExtractedUiNodes]()
	a.init_resource[UiDebugOptions]()
	a.configure_sets(app.post_update, ecs.chain_sets([
		ecs.set(RenderUiSystems.extract),
		ecs.set(RenderUiSystems.mesh),
	]))
	a.configure_sets(app.post_update, ecs.set(RenderUiSystems.extract).after(ecs.set(ui.UiSystems.stack)))
	a.configure_sets(app.post_update, ecs.set(RenderUiSystems.extract).after(ecs.set(camera.VisibilitySystems.visibility_propagate)))
	a.add_systems(app.post_update, ecs.system(ExtractUiNodes{}).in_set(ecs.set(RenderUiSystems.extract)))
}

// UiDebugOptions draws node outlines for debugging (Bevy's `UiDebugOptions`).
pub struct UiDebugOptions {
pub mut:
	enabled      bool
	line_width   f32 = 1
	show_hidden  bool
	show_clipped bool
}

@[inline]
fn linear(c color.Color) [4]f32 {
	l := c.to_linear()
	return [l.red, l.green, l.blue, l.alpha]!
}

fn radius_arrays(r ui.ResolvedBorderRadius) ([4]f32, [4]f32) {
	return [r.top_left.x, r.top_right.x, r.bottom_right.x, r.bottom_left.x]!, [
		r.top_left.y,
		r.top_right.y,
		r.bottom_right.y,
		r.bottom_left.y,
	]!
}

@[inline]
fn border_array(b ui.BorderRect) [4]f32 {
	return [b.min_inset.x, b.min_inset.y, b.max_inset.x, b.max_inset.y]!
}

struct ExtractIds {
	node        ecs.ComponentId
	computed    ecs.ComponentId
	global      ecs.ComponentId
	target      ecs.ComponentId
	info        ecs.ComponentId
	clip        ecs.ComponentId
	visibility  ecs.ComponentId
	background  ecs.ComponentId
	border      ecs.ComponentId
	outline     ecs.ComponentId
	shadow      ecs.ComponentId
	bg_grad     ecs.ComponentId
	border_grad ecs.ComponentId
	image_node  ecs.ComponentId
	text        ecs.ComponentId
	material    ecs.ComponentId
}

// ExtractUiNodes collects the quads of every UI node in stack order into
// `ExtractedUiNodes` (PostUpdate, after the UI stack).
pub struct ExtractUiNodes {
mut:
	world ecs.WorldAccess
}

fn (mut s ExtractUiNodes) run() ! {
	mut w := s.world.get_mut()
	ids := ExtractIds{
		node:        w.register_component[ui.Node]()
		computed:    w.register_component[ui.ComputedNode]()
		global:      w.register_component[ui.UiGlobalTransform]()
		target:      w.register_component[ui.ComputedUiTargetCamera]()
		info:        w.register_component[ui.ComputedUiRenderTargetInfo]()
		clip:        w.register_component[ui.CalculatedClip]()
		visibility:  w.register_component[camera.InheritedVisibility]()
		background:  w.register_component[ui.BackgroundColor]()
		border:      w.register_component[ui.BorderColor]()
		outline:     w.register_component[ui.Outline]()
		shadow:      w.register_component[ui.BoxShadow]()
		bg_grad:     w.register_component[ui.BackgroundGradient]()
		border_grad: w.register_component[ui.BorderGradient]()
		image_node:  w.register_component[ui.ImageNode]()
		text:        w.register_component[ui.Text]()
		material:    w.register_component[MaterialNode]()
	}
	if !w.contains_resource[ExtractedUiNodes]() {
		w.init_resource[ExtractedUiNodes]()
	}
	stack := if st := w.get_resource[ui.UiStack]() { st.uinodes.clone() } else { []ecs.Entity{} }
	images := w.get_resource[asset.Assets[image.Image]]()
	debug := if d := w.get_resource[UiDebugOptions]() { *d } else { UiDebugOptions{} }
	mut out := w.resource_ptr[ExtractedUiNodes]()
	out.nodes.clear()
	for i, e in stack {
		extract_node(w, ids, e, u32(i), images, debug, mut out.nodes)
	}
}

fn image_size(images ?&asset.Assets[image.Image], h asset.Handle[image.Image]) ?math.Vec2 {
	a := images?
	img := a.get(h.id)?
	return img.size()
}

fn extract_node(w &ecs.World, ids ExtractIds, e ecs.Entity, stack_index u32, images ?&asset.Assets[image.Image], debug UiDebugOptions, mut out []ExtractedUiNode) {
	// Nodes without `ui.Node` (a scrollbar thumb: Bevy's extraction queries
	// `ComputedNode`, not `Node`) are drawn from their computed node.
	display_none := if np := w.get_by_id(e, ids.node) {
		unsafe { &ui.Node(np) }.display == .none
	} else {
		false
	}
	cp := w.get_by_id(e, ids.computed) or { return }
	gp := w.get_by_id(e, ids.global) or { return }
	tp := w.get_by_id(e, ids.target) or { return }
	computed := unsafe { &ui.ComputedNode(cp) }
	transform := unsafe { &ui.UiGlobalTransform(gp) }.affine
	cam := unsafe { &ui.ComputedUiTargetCamera(tp) }.camera or { return }
	mut visible := true
	if vp := w.get_by_id(e, ids.visibility) {
		visible = unsafe { &camera.InheritedVisibility(vp) }.visible
	}
	clip := if p := w.get_by_id(e, ids.clip) {
		c := unsafe { &ui.CalculatedClip(p) }
		?ui.CalculatedClip(ui.CalculatedClip{
			rects:         c.rects.clone()
			fully_clipped: c.fully_clipped
		})
	} else {
		?ui.CalculatedClip(none)
	}
	z := f32(stack_index)
	scale_factor := 1 / computed.inverse_scale_factor
	target_size := if p := w.get_by_id(e, ids.info) {
		i := unsafe { &ui.ComputedUiRenderTargetInfo(p) }
		math.vec2(f32(i.physical_size.x), f32(i.physical_size.y))
	} else {
		math.vec2(0, 0)
	}

	if debug.enabled && (visible || debug.show_hidden) && !computed.is_empty() {
		clipped := if c := clip { c.fully_clipped } else { false }
		if !clipped || debug.show_clipped {
			wdt := debug.line_width * scale_factor
			out << ExtractedUiNode{
				z_order:   z + z_debug
				camera:    cam
				transform: transform
				size:      computed.size
				color:     debug_color(e)
				flags:     flag_border_any
				border:    [wdt, wdt, wdt, wdt]!
				clip:      if debug.show_clipped { none } else { clip }
			}
		}
	}
	if !visible || computed.is_empty() || display_none {
		return
	}
	rx, ry := radius_arrays(computed.border_radius)
	border := border_array(computed.border)

	// Box shadows
	if p := w.get_by_id(e, ids.shadow) {
		shadow := unsafe { &ui.BoxShadow(p) }
		for st in shadow.shadows {
			if st.color.is_fully_transparent() {
				continue
			}
			offset := math.vec2(st.x_offset.resolve(scale_factor, computed.size.x, target_size,
				computed.em_size, computed.rem_size) or { 0 }, st.y_offset.resolve(scale_factor,
				computed.size.y, target_size, computed.em_size, computed.rem_size) or { 0 })
			spread := st.spread_radius.resolve(scale_factor, computed.size.x, target_size,
				computed.em_size, computed.rem_size) or { 0 }
			blur := max_f32(st.blur_radius.resolve(scale_factor, computed.size.x, target_size,
				computed.em_size, computed.rem_size) or { 0 }, 0)
			shadow_size := computed.size + math.vec2(2 * spread, 2 * spread)
			if shadow_size.x <= 0 || shadow_size.y <= 0 {
				continue
			}
			// The quad grows by the blur on each side; `params` holds the shadow box size.
			quad_size := shadow_size + math.vec2(4 * blur, 4 * blur)
			mut srx := [rx[0], rx[1], rx[2], rx[3]]!
			mut sry := [ry[0], ry[1], ry[2], ry[3]]!
			for k in 0 .. 4 {
				if srx[k] > 0 {
					srx[k] = max_f32(srx[k] + spread, 0)
					sry[k] = max_f32(sry[k] + spread, 0)
				}
			}
			out << ExtractedUiNode{
				z_order:   z + z_box_shadow
				camera:    cam
				transform: transform * math.affine2_from_translation(offset)
				size:      quad_size
				color:     linear(st.color)
				flags:     flag_shadow
				radius_x:  srx
				radius_y:  sry
				params:    [shadow_size.x, shadow_size.y, blur, 0]!
				clip:      clip
			}
		}
	}

	// Background colour
	if p := w.get_by_id(e, ids.background) {
		bg := unsafe { &ui.BackgroundColor(p) }
		if !bg.color.is_fully_transparent() {
			out << ExtractedUiNode{
				z_order:   z + z_background_color
				camera:    cam
				transform: transform
				size:      computed.size
				color:     linear(bg.color)
				radius_x:  rx
				radius_y:  ry
				border:    border
				clip:      clip
			}
		}
	}

	// Borders: one quad per distinct side colour, flagged with its sides.
	if p := w.get_by_id(e, ids.border) {
		bc := unsafe { &ui.BorderColor(p) }
		if border != [f32(0), 0, 0, 0]! {
			sides := [bc.left, bc.top, bc.right, bc.bottom]
			side_flags := [flag_border_left, flag_border_top, flag_border_right, flag_border_bottom]
			mut done := [false, false, false, false]
			for k in 0 .. 4 {
				if done[k] || sides[k].is_fully_transparent() {
					continue
				}
				mut flags := u32(0)
				lk := linear(sides[k])
				for m in k .. 4 {
					if !done[m] && linear(sides[m]) == lk {
						flags |= side_flags[m]
						done[m] = true
					}
				}
				out << ExtractedUiNode{
					z_order:   z + z_border
					camera:    cam
					transform: transform
					size:      computed.size
					color:     lk
					flags:     flags
					radius_x:  rx
					radius_y:  ry
					border:    border
					clip:      clip
				}
			}
		}
	}

	// Outline: a border drawn outside the node.
	if p := w.get_by_id(e, ids.outline) {
		ol := unsafe { &ui.Outline(p) }
		if computed.outline_width > 0 && !ol.color.is_fully_transparent() {
			grow := computed.outline_width + computed.outline_offset
			mut orx := [rx[0], rx[1], rx[2], rx[3]]!
			mut ory := [ry[0], ry[1], ry[2], ry[3]]!
			for k in 0 .. 4 {
				if orx[k] > 0 {
					orx[k] += grow
					ory[k] += grow
				}
			}
			ow := computed.outline_width
			out << ExtractedUiNode{
				z_order:   z + z_border
				camera:    cam
				transform: transform
				size:      computed.size + math.vec2(2 * grow, 2 * grow)
				color:     linear(ol.color)
				flags:     flag_border_any
				radius_x:  orx
				radius_y:  ory
				border:    [ow, ow, ow, ow]!
				clip:      clip
			}
		}
	}

	// Gradients
	if p := w.get_by_id(e, ids.bg_grad) {
		g := unsafe { &ui.BackgroundGradient(p) }
		for gr in g.gradients {
			extract_gradient(gr, computed, transform, cam, z + z_gradient, rx, ry, border,
				0, clip, scale_factor, target_size, mut out)
		}
	}
	if p := w.get_by_id(e, ids.border_grad) {
		g := unsafe { &ui.BorderGradient(p) }
		if border != [f32(0), 0, 0, 0]! {
			for gr in g.gradients {
				extract_gradient(gr, computed, transform, cam, z + z_border_gradient, rx,
					ry, border, flag_border_any, clip, scale_factor, target_size, mut out)
			}
		}
	}

	// Images
	if p := w.get_by_id(e, ids.image_node) {
		img := unsafe { &ui.ImageNode(p) }
		if !img.color.is_fully_transparent() {
			extract_image(img, computed, transform, cam, z + z_image, clip, image_size(images,
				img.image), mut out)
		}
	}

	// Material node (Bevy's `extract_ui_material_nodes`): the node's quad with
	// its border widths and radii, uv 0..1 over the node.
	if p := w.get_by_id(e, ids.material) {
		mn := unsafe { &MaterialNode(p) }
		if mn.material != '' {
			mut image_k := ''
			mut image_i := asset.AssetId[image.Image]{}
			if h := mn.image {
				image_i = h.id
				image_k = image_key(h.id)
			}
			out << ExtractedUiNode{
				z_order:   z + z_material
				camera:    cam
				material:  mn.material
				image_key: image_k
				image_id:  image_i
				transform: transform
				size:      computed.size
				radius_x:  rx
				radius_y:  ry
				border:    border
				params:    mn.params
				clip:      clip
			}
		}
	}

	// Text
	if _ := w.get_by_id(e, ids.text) {
		extract_text(w, e, computed, transform, cam, z, clip, images, mut out)
	}
	// Editable text (glyphs, selection, caret, preedit underline)
	extract_editable_text(w, e, computed, transform, cam, z, clip, images, mut out)
}

// debug_color is a stable hue per entity (Bevy's debug overlay colours by entity).
fn debug_color(e ecs.Entity) [4]f32 {
	h := f32((e.to_bits() * 0x9E3779B97F4A7C15) >> 40) / f32(1 << 24) * 360
	return linear(color.Color(color.Hsla{h, 1, 0.5, 1}))
}

@[inline]
fn max_f32(a f32, b f32) f32 {
	return if a > b { a } else { b }
}

@[inline]
fn min_f32(a f32, b f32) f32 {
	return if a < b { a } else { b }
}

struct ResolvedStop {
	color [4]f32
	t     f32
}

// resolve_stops places stops along a gradient line of `length` physical pixels;
// `auto` points are spread evenly between their neighbours (CSS fix-up rules).
fn resolve_stops(stops []ui.ColorStop, length f32, scale_factor f32, target_size math.Vec2) []ResolvedStop {
	n := stops.len
	mut ts := []f32{len: n, init: -1}
	mut known := []bool{len: n}
	for i, s in stops {
		if s.point.kind != .auto {
			v := s.point.resolve(scale_factor, length, target_size, 0, 0) or { 0 }
			ts[i] = if length > 0 { v / length } else { 0 }
			known[i] = true
		}
	}
	if n > 0 && !known[0] {
		ts[0] = 0
		known[0] = true
	}
	if n > 1 && !known[n - 1] {
		ts[n - 1] = 1
		known[n - 1] = true
	}
	// Positions never decrease.
	mut last := f32(-1e30)
	for i in 0 .. n {
		if known[i] {
			if ts[i] < last {
				ts[i] = last
			}
			last = ts[i]
		}
	}
	mut i := 0
	for i < n {
		if known[i] {
			i++
			continue
		}
		start := i - 1
		mut end := i
		for !known[end] {
			end++
		}
		step := (ts[end] - ts[start]) / f32(end - start)
		for k in start + 1 .. end {
			ts[k] = ts[start] + step * f32(k - start)
		}
		i = end
	}
	return []ResolvedStop{len: n, init: ResolvedStop{linear(stops[index].color), ts[index]}}
}

fn extract_gradient(g ui.Gradient, computed &ui.ComputedNode, transform math.Affine2, cam ecs.Entity, z f32, rx [4]f32, ry [4]f32, border [4]f32, border_flags u32, clip ?ui.CalculatedClip, scale_factor f32, target_size math.Vec2, mut out []ExtractedUiNode) {
	size := computed.size
	mut kind_flag := u32(0)
	mut params := [4]f32{}
	mut stops := []ResolvedStop{}
	mut space := ui.InterpolationColorSpace.oklaba
	match g {
		ui.LinearGradient {
			kind_flag = flag_gradient_linear
			dir := math.vec2(f32(stdmath.sin(g.angle)), -f32(stdmath.cos(g.angle)))
			length := f32(stdmath.abs(size.x * dir.x)) + f32(stdmath.abs(size.y * dir.y))
			params = [dir.x, dir.y, length, 0]!
			stops = resolve_stops(g.stops, length, scale_factor, target_size)
			space = g.color_space
		}
		ui.RadialGradient {
			kind_flag = flag_gradient_radial
			c := g.position.resolve(scale_factor, size, target_size, computed.em_size, computed.rem_size) - size * math.vec2(0.5,
				0.5)
			// Distances from the centre to each side
			l := c.x + 0.5 * size.x
			r := 0.5 * size.x - c.x
			t := c.y + 0.5 * size.y
			b := 0.5 * size.y - c.y
			radius := match g.shape {
				.closest_side {
					min_f32(min_f32(l, r), min_f32(t, b))
				}
				.farthest_side {
					max_f32(max_f32(l, r), max_f32(t, b))
				}
				.closest_corner {
					min_f32(f32(stdmath.hypot(min_f32(l, r), min_f32(t, b))), f32(stdmath.hypot(min_f32(l,
						r), min_f32(t, b))))
				}
				.farthest_corner {
					f32(stdmath.hypot(max_f32(l, r), max_f32(t, b)))
				}
			}
			params = [c.x, c.y, max_f32(radius, 0.0001), 0]!
			stops = resolve_stops(g.stops, radius, scale_factor, target_size)
			space = g.color_space
		}
		ui.ConicGradient {
			kind_flag = flag_gradient_conic
			c := g.position.resolve(scale_factor, size, target_size, computed.em_size, computed.rem_size) - size * math.vec2(0.5,
				0.5)
			params = [c.x, c.y, g.start, 0]!
			n := g.stops.len
			for i, s in g.stops {
				t := if a := s.angle {
					a / f32(2 * stdmath.pi)
				} else if n > 1 {
					f32(i) / f32(n - 1)
				} else {
					0
				}
				stops << ResolvedStop{linear(s.color), t}
			}
			space = g.color_space
		}
	}
	if stops.len == 0 {
		return
	}
	if stops.len == 1 {
		stops << stops[0]
	}
	space_flag := if space == .oklaba { flag_gradient_oklab } else { u32(0) }
	for i in 0 .. stops.len - 1 {
		mut flags := kind_flag | space_flag | border_flags
		if i == 0 {
			flags |= flag_gradient_first
		}
		if i == stops.len - 2 {
			flags |= flag_gradient_last
		}
		out << ExtractedUiNode{
			z_order:   z
			camera:    cam
			transform: transform
			size:      size
			color:     stops[i].color
			color2:    stops[i + 1].color
			flags:     flags
			radius_x:  rx
			radius_y:  ry
			border:    border
			params:    params
			range:     [stops[i].t, stops[i + 1].t]!
			clip:      clip
		}
	}
}

fn extract_image(img &ui.ImageNode, computed &ui.ComputedNode, transform math.Affine2, cam ecs.Entity, z f32, clip ?ui.CalculatedClip, source_size ?math.Vec2, mut out []ExtractedUiNode) {
	visual := match img.visual_box {
		.content_box { computed.content_box() }
		.padding_box { computed.padding_box() }
		.border_box { computed.border_box() }
	}
	box_size := visual.size()
	if box_size.x <= 0 || box_size.y <= 0 {
		return
	}
	key := img.image.id
	src := source_size or { box_size }
	// The part of the image used, in pixels
	sub := img.rect or { math.rect(0, 0, src.x, src.y) }
	tint := linear(img.color)
	center := transform * math.affine2_from_translation(visual.center())
	match img.image_mode.kind {
		.auto, .stretch {
			mut size := box_size
			if img.image_mode.kind == .auto && sub.width() > 0 && sub.height() > 0 {
				s := min_f32(box_size.x / sub.width(), box_size.y / sub.height())
				size = math.vec2(sub.width() * s, sub.height() * s)
			}
			out << image_quad(key, center, size, sub, src, tint, img.flip_x, img.flip_y,
				cam, z, clip)
		}
		.sliced {
			l := img.image_mode.slicer.layout(sub.size(), box_size) or { return }
			for yi in 0 .. 3 {
				for xi in 0 .. 3 {
					dw := l.x.destination[xi + 1] - l.x.destination[xi]
					dh := l.y.destination[yi + 1] - l.y.destination[yi]
					if dw <= 0 || dh <= 0 {
						continue
					}
					part := math.rect(sub.min.x + l.x.source[xi], sub.min.y + l.y.source[yi],
						sub.min.x + l.x.source[xi + 1], sub.min.y + l.y.source[yi + 1])
					offset := math.vec2(l.x.destination[xi] + 0.5 * dw - 0.5 * box_size.x,
						l.y.destination[yi] + 0.5 * dh - 0.5 * box_size.y)
					out << image_quad(key, center * math.affine2_from_translation(offset),
						math.vec2(dw, dh), part, src, tint, img.flip_x, img.flip_y, cam,
						z, clip)
				}
			}
		}
		.tiled {
			stretch := if img.image_mode.stretch_value > 0 {
				img.image_mode.stretch_value
			} else {
				f32(1)
			}
			tile_w := if img.image_mode.tile_x { sub.width() * stretch } else { box_size.x }
			tile_h := if img.image_mode.tile_y { sub.height() * stretch } else { box_size.y }
			if tile_w <= 0 || tile_h <= 0 {
				return
			}
			mut y := f32(0)
			for y < box_size.y {
				h := min_f32(tile_h, box_size.y - y)
				mut x := f32(0)
				for x < box_size.x {
					wd := min_f32(tile_w, box_size.x - x)
					// Partial tiles show the matching part of the image
					part := math.rect(sub.min.x, sub.min.y, sub.min.x + sub.width() * wd / tile_w,
						sub.min.y + sub.height() * h / tile_h)
					offset := math.vec2(x + 0.5 * wd - 0.5 * box_size.x, y + 0.5 * h - 0.5 * box_size.y)
					out << image_quad(key, center * math.affine2_from_translation(offset),
						math.vec2(wd, h), part, src, tint, img.flip_x, img.flip_y, cam, z,
						clip)
					x += tile_w
				}
				y += tile_h
			}
		}
	}
}

fn image_quad(id asset.AssetId[image.Image], transform math.Affine2, size math.Vec2, part math.Rect, src math.Vec2, tint [4]f32, flip_x bool, flip_y bool, cam ecs.Entity, z f32, clip ?ui.CalculatedClip) ExtractedUiNode {
	mut uv_min := math.vec2(part.min.x / src.x, part.min.y / src.y)
	mut uv_max := math.vec2(part.max.x / src.x, part.max.y / src.y)
	if flip_x {
		uv_min.x, uv_max.x = uv_max.x, uv_min.x
	}
	if flip_y {
		uv_min.y, uv_max.y = uv_max.y, uv_min.y
	}
	return ExtractedUiNode{
		z_order:   z
		camera:    cam
		image_key: image_key(id)
		image_id:  id
		transform: transform
		size:      size
		uv_min:    uv_min
		uv_max:    uv_max
		color:     tint
		flags:     flag_textured
		clip:      clip
	}
}
