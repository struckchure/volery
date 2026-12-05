// Port of Bevy 0.20's `bevy_dev_tools/src/picking_debug.rs`: logs picking
// events and shows each pointer's position, buttons and hits next to it.
//
// Volery: relationship targets keep a list of sources, so
// `PointerDebugOverlay` holds a one-entity list (`overlay()` returns it);
// events are logged with V's `str()` of the event struct instead of Rust's
// `Debug`.
module picking_debug

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.log as vlog
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.window

const logger = vlog.target('volery.dev_tools.picking_debug')

// DebugPickingMode controls the picking debug tools (Bevy's resource).
pub enum DebugPickingMode {
	// normal logs events and shows the pointer overlays.
	normal
	// noisy also logs the frequent events (input, moves, drags).
	noisy
	// disabled shows and logs nothing (the default).
	disabled
}

// is_enabled reports whether the tools are on.
pub fn (m DebugPickingMode) is_enabled() bool {
	return m in [.normal, .noisy]
}

// DebugPickingPlugin adds the picking debug tools; set the
// `DebugPickingMode` resource to turn them on (Bevy's plugin).
pub struct DebugPickingPlugin {}

// build adds the mode, the logging systems and the overlay systems.
pub fn (p DebugPickingPlugin) build(mut a app.App) {
	a.insert_resource(DebugPickingMode.disabled)
	a.add_systems(app.pre_update, ecs.system(PointerDebugVisibility{}).in_set(ecs.set(picking.PickingSystems.post_hover)))
	last := ecs.set(picking.PickingSystems.last)
	enabled := ecs.condition(ModeIs{
		noisy: false
	})
	noisy := ecs.condition(ModeIs{
		noisy: true
	})
	a.add_systems(app.pre_update, ecs.system(LogMessages[picking.PointerInput]{
		level: .debug
	}).run_if(noisy).in_set(last))
	a.add_systems(app.pre_update, ecs.system(LogMessages[picking.PointerOver]{}).run_if(enabled).in_set(last))
	a.add_systems(app.pre_update, ecs.system(LogMessages[picking.PointerOut]{}).run_if(enabled).in_set(last))
	a.add_systems(app.pre_update, ecs.system(LogMessages[picking.PointerPress]{}).run_if(enabled).in_set(last))
	a.add_systems(app.pre_update, ecs.system(LogMessages[picking.PointerRelease]{}).run_if(enabled).in_set(last))
	a.add_systems(app.pre_update, ecs.system(LogMessages[picking.PointerClick]{}).run_if(enabled).in_set(last))
	a.add_systems(app.pre_update, ecs.system(LogMessages[picking.PointerMove]{
		level: .trace
	}).run_if(noisy).in_set(last))
	a.add_systems(app.pre_update, ecs.system(LogMessages[picking.PointerDragStart]{}).run_if(enabled).in_set(last))
	a.add_systems(app.pre_update, ecs.system(LogMessages[picking.PointerDrag]{
		level: .trace
	}).run_if(noisy).in_set(last))
	a.add_systems(app.pre_update, ecs.system(LogMessages[picking.PointerDragEnd]{}).run_if(enabled).in_set(last))
	a.add_systems(app.pre_update, ecs.system(LogMessages[picking.PointerDragEnter]{}).run_if(enabled).in_set(last))
	a.add_systems(app.pre_update, ecs.system(LogMessages[picking.PointerDragOver]{
		level: .trace
	}).run_if(noisy).in_set(last))
	a.add_systems(app.pre_update, ecs.system(LogMessages[picking.PointerDragLeave]{}).run_if(enabled).in_set(last))
	a.add_systems(app.pre_update, ecs.system(LogMessages[picking.PointerDragDrop]{}).run_if(enabled).in_set(last))
	a.add_systems(app.pre_update, ecs.chain([ecs.system(AddPointerDebug{}),
		ecs.system(UpdateDebugData{}), ecs.system(DebugDraw{})]).run_if(enabled).in_set(last))
}

// ModeIs is the run condition `DebugPickingMode::is_enabled` (or
// `is_noisy`).
struct ModeIs {
	noisy bool
mut:
	mode ecs.Res[DebugPickingMode]
}

fn (mut c ModeIs) run() !bool {
	m := *c.mode.get()
	return if c.noisy { m == .noisy } else { m.is_enabled() }
}

// LogMessages logs each message of type `M` (Bevy's `log_message_debug` and
// `log_message_trace`).
pub struct LogMessages[M] {
	level vlog.Level = .debug
mut:
	messages ecs.MessageReader[M]
}

fn (mut s LogMessages[M]) run() ! {
	for m in s.messages.read() {
		logger.log(s.level, '${m}')
	}
}

// PointerDebugOverlayOf ties an overlay to its pointer (Bevy's relationship).
pub struct PointerDebugOverlayOf {
pub:
	pointer ecs.Entity
}

// relationship_target pairs it with `PointerDebugOverlay`.
pub fn (r PointerDebugOverlayOf) relationship_target() PointerDebugOverlay {
	return PointerDebugOverlay{}
}

// PointerDebugOverlay is a pointer's overlay (Bevy's relationship target,
// `linked_spawn`).
pub struct PointerDebugOverlay {
mut:
	overlays []ecs.Entity
}

// relationship pairs it with `PointerDebugOverlayOf`.
pub fn (t PointerDebugOverlay) relationship() PointerDebugOverlayOf {
	return PointerDebugOverlayOf{}
}

// linked_spawn despawns the overlay with its pointer.
pub fn (t PointerDebugOverlay) linked_spawn() bool {
	return true
}

// overlay returns the overlay entity.
pub fn (t &PointerDebugOverlay) overlay() ?ecs.Entity {
	return if t.overlays.len > 0 { t.overlays[0] } else { none }
}

// PointerDebug is the data shown for a pointer (Bevy's component).
pub struct PointerDebug {
pub mut:
	location ?picking.Location
	press    picking.PointerPressState
	hits     []NamedHit
}

// NamedHit is a hovered entity's name (or id) with its hit.
pub struct NamedHit {
pub:
	name string
	hit  picking.HitData
}

fn icon(prefix string, on bool) string {
	return prefix + if on { '[X]' } else { '[ ]' }
}

fn vec_text(v math.Vec3) string {
	return '[${v.x:.2f}, ${v.y:.2f}, ${v.z:.2f}]'
}

// str is Bevy's `Display` of `PointerDebug`.
pub fn (d PointerDebug) str() string {
	mut out := ''
	if loc := d.location {
		out += 'Location: [${loc.position.x:.2f}, ${loc.position.y:.2f}]\n'
	}
	out += icon('Pressed: ', d.press.primary) + icon(' ', d.press.middle) +
		icon(' ', d.press.secondary)
	mut hits := d.hits.clone()
	hits.sort(a.name < b.name)
	for h in hits {
		out += '\nEntity: ${h.name}'
		if p := h.hit.position {
			if n := h.hit.normal {
				out += ', Position: ${vec_text(p)}, Normal: ${vec_text(n)}'
			}
		}
		out += ', Depth: ${h.hit.depth:.2f}'
	}
	return out
}

struct NewPointer {
	e ecs.Entity
	_ ecs.With[picking.PointerId]
	w ecs.Without[PointerDebugOverlay]
}

struct AddPointerDebug {
mut:
	commands ecs.Commands
	pointers ecs.Query[NewPointer]
}

fn (mut s AddPointerDebug) run() ! {
	for p in s.pointers.iter() {
		s.commands.spawn(PointerDebugOverlayOf{p.e})
		s.commands.entity(p.e).insert(PointerDebug{})
	}
}

struct OverlayVis {
	vis ecs.Mut[camera.Visibility]
	_   ecs.With[PointerDebugOverlayOf]
}

struct PointerDebugVisibility {
mut:
	mode     ecs.Res[DebugPickingMode]
	overlays ecs.Query[OverlayVis]
}

fn (mut s PointerDebugVisibility) run() ! {
	visible := if *s.mode.get() == .disabled {
		camera.Visibility.hidden
	} else {
		camera.Visibility.visible
	}
	for mut o in s.overlays.iter_mut() {
		if *o.vis.get() != visible {
			mut v := o.vis.get_mut()
			unsafe {
				*v = visible
			}
		}
	}
}

struct DebugPointer {
	id    &picking.PointerId
	loc   &picking.PointerLocation
	press &picking.PointerPressState
	debug ecs.Mut[PointerDebug]
}

struct EntityName {
	e    ecs.Entity
	name ?&ecs.Name
}

struct UpdateDebugData {
mut:
	hover    ecs.Res[picking.HoverMap]
	names    ecs.Query[EntityName]
	pointers ecs.Query[DebugPointer]
}

fn (mut s UpdateDebugData) run() ! {
	hover := s.hover.get()
	for mut p in s.pointers.iter_mut() {
		mut hits := []NamedHit{}
		for eh in hover.entity_hits(*p.id) {
			n := s.names.get(eh.entity) or { continue }
			name := if nm := n.name { '${nm.name}' } else { '${eh.entity}' }
			hits << NamedHit{name, eh.hit}
		}
		mut d := p.debug.get_mut()
		unsafe {
			*d = PointerDebug{
				location: p.loc.location
				press:    *p.press
				hits:     hits
			}
		}
	}
}

struct CameraRow {
	e      ecs.Entity
	cam    &camera.Camera
	target &camera.RenderTarget
}

struct PrimaryRow {
	e ecs.Entity
	_ ecs.With[window.PrimaryWindow]
}

struct DrawnPointer {
	overlay &PointerDebugOverlay
	id      &picking.PointerId
	debug   &PointerDebug
}

struct DebugDraw {
mut:
	commands ecs.Commands
	cameras  ecs.Query[CameraRow]
	primary  ecs.Query[PrimaryRow]
	pointers ecs.Query[DrawnPointer]
	scale    ecs.Res[ui.UiScale] @[optional]
}

fn (mut s DebugDraw) run() ! {
	primary := if p := s.primary.single() { ?ecs.Entity(p.e) } else { ?ecs.Entity(none) }
	scale := if sc := s.scale.opt() { sc.scale } else { f32(1) }
	for p in s.pointers.iter() {
		loc := p.debug.location or { continue }
		overlay := p.overlay.overlay() or { continue }
		label := '${p.id}\n${p.debug}'
		for c in s.cameras.iter() {
			target := picking.normalize_render_target(c.target, primary) or { continue }
			if target != loc.target {
				continue
			}
			mut pos := loc.position
			if vp := c.cam.logical_viewport_rect() {
				pos = pos - vp.min
			}
			s.commands.entity(overlay).despawn_children().insert(ui.Node{
				position_type: .absolute
				left:          ui.px((pos.x + 5) / scale)
				top:           ui.px((pos.y + 5) / scale)
				padding:       ui.UiRect{ui.px(10), ui.px(10), ui.px(8), ui.px(6)}
			})
				.insert(ui.BackgroundColor{color.color_black.with_alpha(0.75)})
				.insert(ui.GlobalZIndex{int(max_i32)})
				.insert(picking.pickable_ignore)
				.insert(ui.UiTargetCamera{c.e})
			s.commands.spawn(ui.Text{label})
				.insert(text.TextFont.from_font_size(text.FontSize{.px, 12}))
				.insert(ecs.ChildOf{overlay})
		}
	}
}
