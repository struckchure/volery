// Port of Bevy 0.20's `bevy_dev_tools/src/diagnostics_overlay.rs`: floating,
// draggable panels listing diagnostics, refreshed every second.
//
// Divergence: Bevy's `mesh_and_standard_material()` preset lists the mesh and
// material slab allocators' diagnostics. Volery has no slab allocators (each
// mesh keeps its own sokol buffers), so the preset lists the render asset
// counts and the CPU render timings `render.RenderDiagnosticsPlugin` records
// instead; add `render.RenderAssetDiagnosticPlugin[...]` and
// `render.RenderDiagnosticsPlugin` to fill them.
module diagnostics_overlay

import time
import volery.pkg.app
import volery.pkg.color.palettes.tailwind
import volery.pkg.diagnostic
import volery.pkg.ecs
import volery.pkg.picking
import volery.pkg.text
import volery.pkg.time as vtime
import volery.pkg.ui

const initial_offset = ui.px(32)
const background_color_alpha = f32(0.75)
const row_column_gap = ui.px(4)
const default_padding = ui.ui_rect_all(ui.px(4))

// initial_diagnostics_overlay_plane_z_index is the z-index of the plane that
// holds the overlays (Bevy's `INITIAL_DIAGNOSTICS_OVERLAY_PLANE_Z_INDEX`).
pub const initial_diagnostics_overlay_plane_z_index = ui.GlobalZIndex{1_000_000}

// DiagnosticsOverlay is a panel listing diagnostics (Bevy's component).
// Spawning one builds its header and list; drag it by the header, click the
// header to collapse it, press it to bring it to the front.
pub struct DiagnosticsOverlay {
pub mut:
	title string = 'Diagnostics'
	items []DiagnosticsOverlayItem
}

// DiagnosticsOverlay.new returns an overlay titled `title` listing `items`.
pub fn DiagnosticsOverlay.new(title string, items []DiagnosticsOverlayItem) DiagnosticsOverlay {
	return DiagnosticsOverlay{title, items}
}

// DiagnosticsOverlay.fps lists the frame time diagnostics (Bevy's preset).
pub fn DiagnosticsOverlay.fps() DiagnosticsOverlay {
	return DiagnosticsOverlay{
		title: 'Fps'
		items: [item(diagnostic.fps), item(diagnostic.frame_time), DiagnosticsOverlayItem{
			path:      diagnostic.frame_count
			statistic: .smoothed
			precision: 0
		}]
	}
}

// DiagnosticsOverlay.mesh_and_standard_material lists the GPU mesh and
// standard material counts and the main pass's CPU time (Bevy lists its slab
// allocators, which Volery does not have; see the module comment).
pub fn DiagnosticsOverlay.mesh_and_standard_material() DiagnosticsOverlay {
	return DiagnosticsOverlay{
		title: 'Mesh and standard materials'
		items: [
			DiagnosticsOverlayItem{
				path:      diagnostic.DiagnosticPath.new('render_asset/meshes')
				statistic: .smoothed
				precision: 0
			},
			DiagnosticsOverlayItem{
				path:      diagnostic.DiagnosticPath.new('render_asset/standard_materials')
				statistic: .smoothed
				precision: 0
			},
			item(diagnostic.DiagnosticPath.new('render/main_pass/elapsed_cpu')),
		]
	}
}

// DiagnosticsOverlayStyle sets the overlays' font sizes (Bevy's resource).
pub struct DiagnosticsOverlayStyle {
pub mut:
	title_font_size text.FontSize = text.FontSize{.px, 12}
	item_font_size  text.FontSize = text.FontSize{.px, 10}
}

// DiagnosticsOverlayPlane is the full-window node that holds the overlays.
pub struct DiagnosticsOverlayPlane {}

// DiagnosticsOverlayItem is one listed diagnostic (Bevy's struct).
pub struct DiagnosticsOverlayItem {
pub:
	statistic DiagnosticsOverlayStatistic = .smoothed
	path      diagnostic.DiagnosticPath
	// precision is the number of decimals.
	precision int = 4
}

// item returns the default item for `path`: smoothed, four decimals (Bevy's
// `From<DiagnosticPath>`).
pub fn item(path diagnostic.DiagnosticPath) DiagnosticsOverlayItem {
	return DiagnosticsOverlayItem{
		path: path
	}
}

// DiagnosticsOverlayStatistic is the value shown for a diagnostic.
pub enum DiagnosticsOverlayStatistic {
	value
	average
	smoothed
}

// fetch returns the statistic of `d`.
pub fn (s DiagnosticsOverlayStatistic) fetch(d &diagnostic.Diagnostic) ?f64 {
	return match s {
		.value { d.value() }
		.average { d.average() }
		.smoothed { d.smoothed() }
	}
}

// DiagnosticsOverlaySystems orders the rebuild (Bevy's set).
pub enum DiagnosticsOverlaySystems {
	rebuild
}

// DiagnosticsOverlayPlugin adds the overlay machinery (Bevy's plugin). The
// app needs the UI, its renderer and picking for dragging and collapsing.
pub struct DiagnosticsOverlayPlugin {}

// build adds the plane, the rebuild system and the observers.
pub fn (p DiagnosticsOverlayPlugin) build(mut a app.App) {
	a.init_resource[DiagnosticsOverlayStyle]()
	a.add_systems(app.pre_startup, ecs.system(BuildPlane{}))
	a.add_systems(app.update, ecs.system(RebuildDiagnosticsList{}).run_if(vtime.on_real_timer(time.second)).in_set(ecs.set(DiagnosticsOverlaySystems.rebuild)))
	a.add_observer(ecs.observer(BuildOverlay{}))
	a.add_observer(ecs.observer(DragByHeader{}))
	a.add_observer(ecs.observer(CollapseOnClickToHeader{}))
	a.add_observer(ecs.observer(BringToFront{}))
}

struct BuildPlane {
mut:
	commands ecs.Commands
}

fn (mut s BuildPlane) run() ! {
	s.commands.spawn(DiagnosticsOverlayPlane{})
		.insert(ui.Node{
			width:  ui.percent(100)
			height: ui.percent(100)
		})
		.insert(picking.Pickable{
			should_block_lower: false
		})
		.insert(initial_diagnostics_overlay_plane_z_index)
}

// DiagnosticsOverlayHeader marks an overlay's header.
pub struct DiagnosticsOverlayHeader {}

// DiagnosticsOverlayContents marks an overlay's list.
pub struct DiagnosticsOverlayContents {}

struct OverlayRow {
	e       ecs.Entity
	overlay &DiagnosticsOverlay
}

struct ContentsRow {
	e      ecs.Entity
	parent &ecs.ChildOf
	_      ecs.With[DiagnosticsOverlayContents]
}

struct RebuildDiagnosticsList {
mut:
	commands ecs.Commands
	overlays ecs.Query[OverlayRow]
	contents ecs.Query[ContentsRow]
	store    ecs.Res[diagnostic.DiagnosticsStore]
	style    ecs.Res[DiagnosticsOverlayStyle]
}

fn (mut s RebuildDiagnosticsList) run() ! {
	store := s.store.get()
	style := s.style.get()
	for c in s.contents.iter() {
		s.commands.entity(c.e).despawn_children()
		row := s.overlays.get(c.parent.parent) or {
			panic('DiagnosticsOverlayContents has been tempered with. Parent was not a DiagnosticsOverlay.')
		}
		for i, entry in row.overlay.items {
			cells := [entry.path.str(), format_value(entry, store)]
			for col, label in cells {
				cell := s.commands.spawn(ui.Node{
					grid_row:    ui.grid_placement_start(i + 1)
					grid_column: ui.grid_placement_start(col + 1)
				})
					.insert(picking.pickable_ignore)
					.insert(ecs.ChildOf{c.e})
					.id()
				s.commands.spawn(ui.Text{label})
					.insert(text.TextFont{
						font_size: style.item_font_size
					})
					.insert(picking.pickable_ignore)
					.insert(ecs.ChildOf{cell})
			}
		}
	}
}

// format_value formats one item as Bevy does: the statistic with its
// precision and the suffix, `No sample` before the first measurement and
// `Missing` for an unregistered diagnostic.
pub fn format_value(entry DiagnosticsOverlayItem, store &diagnostic.DiagnosticsStore) string {
	d := store.get(entry.path) or { return 'Missing' }
	v := entry.statistic.fetch(d) or { return 'No sample${d.suffix}' }
	return fixed(v, entry.precision) + d.suffix
}

// fixed formats `v` with `precision` decimals (Rust's `{:.prec$}`).
fn fixed(v f64, precision int) string {
	return match precision {
		0 { '${v:.0f}' }
		1 { '${v:.1f}' }
		2 { '${v:.2f}' }
		3 { '${v:.3f}' }
		4 { '${v:.4f}' }
		5 { '${v:.5f}' }
		6 { '${v:.6f}' }
		else { v.strlong() }
	}
}

struct PlaneRow {
	e ecs.Entity
	_ ecs.With[DiagnosticsOverlayPlane]
}

struct BuildOverlay {
mut:
	ev       ecs.On[ecs.Add[DiagnosticsOverlay]]
	commands ecs.Commands
	style    ecs.Res[DiagnosticsOverlayStyle]
	overlays ecs.Query[OverlayRow]
	plane    ecs.Query[PlaneRow]
}

fn (mut s BuildOverlay) run() ! {
	e := s.ev.entity()
	row := s.overlays.get(e) or { panic('DiagnosticsOverlay must be available.') }
	plane := s.plane.single() or { return }
	style := s.style.get()
	s.commands.entity(e).insert(ui.Node{
		position_type:  .absolute
		top:            initial_offset
		left:           initial_offset
		flex_direction: .column
	})
		.insert(ecs.ChildOf{plane.e})
	r := ui.CornerRadius{ui.px(4), ui.val_auto}
	header := s.commands.spawn(ui.Node{
		padding:       default_padding
		border_radius: ui.BorderRadius{
			top_left:  r
			top_right: r
		}
	})
		.insert(DiagnosticsOverlayHeader{})
		.insert(ui.BackgroundColor{tailwind.gray_900.with_alpha(background_color_alpha)})
		.insert(ecs.ChildOf{e})
		.id()
	s.commands.spawn(ui.Text{row.overlay.title})
		.insert(text.TextFont{
			font_size: style.title_font_size
		})
		.insert(picking.pickable_ignore)
		.insert(ecs.ChildOf{header})
	s.commands.spawn(ui.Node{
		display:       .grid
		row_gap:       row_column_gap
		column_gap:    row_column_gap
		padding:       default_padding
		border_radius: ui.BorderRadius{
			bottom_left:  r
			bottom_right: r
		}
	})
		.insert(DiagnosticsOverlayContents{})
		.insert(ui.BackgroundColor{tailwind.gray_600.with_alpha(background_color_alpha)})
		.insert(ecs.ChildOf{e})
}

struct HeaderRow {
	parent &ecs.ChildOf
	_      ecs.With[DiagnosticsOverlayHeader]
}

struct OverlayNode {
	node ecs.Mut[ui.Node]
	_    ecs.With[DiagnosticsOverlay]
}

struct DragByHeader {
mut:
	ev       ecs.On[picking.PointerDrag]
	overlays ecs.Query[OverlayNode]
	headers  ecs.Query[HeaderRow]
}

fn (mut s DragByHeader) run() ! {
	h := s.headers.get(s.ev.entity()) or { return }
	s.ev.propagate(false)
	mut o := s.overlays.get_mut(h.parent.parent) or {
		panic('DiagnosticsOverlayHeader has been tempered with. Parent was not a DiagnosticsOverlay.')
	}
	mut node := o.node.get_mut()
	if node.top.kind != .px || node.left.kind != .px {
		panic('DiagnosticsOverlay has been tempered with. Node must have `top` and `left` using `Val::Px`.')
	}
	delta := s.ev.event().delta
	node.top = ui.px(node.top.value + delta.y)
	node.left = ui.px(node.left.value + delta.x)
}

struct ContentsNode {
	e      ecs.Entity
	node   ecs.Mut[ui.Node]
	parent &ecs.ChildOf
	_      ecs.With[DiagnosticsOverlayContents]
}

struct CollapseOnClickToHeader {
mut:
	ev       ecs.On[picking.PointerClick]
	contents ecs.Query[ContentsNode]
	headers  ecs.Query[HeaderRow]
}

fn (mut s CollapseOnClickToHeader) run() ! {
	if s.ev.event().duration > 250 * time.millisecond {
		return
	}
	h := s.headers.get(s.ev.entity()) or { return }
	s.ev.propagate(false)
	overlay := h.parent.parent
	mut found := 0
	for mut c in s.contents.iter_mut() {
		if c.parent.parent != overlay {
			continue
		}
		found++
		if found > 1 {
			panic('DiagnosticsOverlay has been tempered with. DiagnosticsOverlay must only ever have one single child with DiagnosticsList.')
		}
		mut node := c.node.get_mut()
		node.display = match node.display {
			.grid { ui.Display.none }
			.none { ui.Display.grid }
			else {
				panic('The DiagnosticsList has be tempered with. Valid Displays for a DiagnosticsList are Grid or None.')
			}
		}
	}
	if found == 0 {
		panic('DiagnosticsOverlay has been tempered with. DiagnosticsOverlay must have a child with DiagnosticsList.')
	}
}

struct BringToFront {
mut:
	ev       ecs.On[picking.PointerPress]
	commands ecs.Commands
	overlays ecs.Query[OverlayRow]
	plane    ecs.Query[PlaneRow]
}

// run moves the pressed overlay to the end of the plane's children, so it
// draws above the others.
fn (mut s BringToFront) run() ! {
	e := s.ev.entity()
	if !s.overlays.contains(e) {
		return
	}
	s.ev.propagate(false)
	plane := s.plane.single() or { return }
	s.commands.entity(e).remove[ecs.ChildOf]().insert(ecs.ChildOf{plane.e})
}
