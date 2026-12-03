module ui

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.text

// The UI picking backend, ported from Bevy 0.20 `bevy_ui/src/picking_backend.rs`.
// For each pointer on a UI camera's target it walks the UI stack front to back
// and reports the nodes under the pointer (or the text span under it), until
// one blocks the rest.

// UiPickingCamera marks a camera whose UI is pickable when
// `UiPickingSettings.require_markers` is set (Bevy's `UiPickingCamera`).
pub struct UiPickingCamera {}

// UiPickingSettings (Bevy's `UiPickingSettings`): with `require_markers`, only
// cameras with `UiPickingCamera` and nodes with `picking.Pickable` are picked.
pub struct UiPickingSettings {
pub mut:
	require_markers bool
}

// UiPickingPlugin adds the UI backend (Bevy's `UiPickingPlugin`).
pub struct UiPickingPlugin {}

// build adds the settings and the backend system.
pub fn (p UiPickingPlugin) build(mut a app.App) {
	a.init_resource[UiPickingSettings]()
	a.add_systems(app.pre_update, ecs.system(UiPickingSystem{}).in_set(ecs.set(picking.PickingSystems.backend)))
}

// UiPickingSystem is Bevy's `ui_picking`.
pub struct UiPickingSystem {
mut:
	world ecs.WorldAccess
}

struct PointerOnCamera {
	pointer  picking.PointerId
	position math.Vec2 // physical pixels inside the camera's viewport
}

struct UiHit {
	entity   ecs.Entity
	pickable ?picking.Pickable
	position math.Vec2
}

fn (mut s UiPickingSystem) run() ! {
	mut w := s.world.get_mut()
	for h in ui_picking(w) {
		w.write_message(h)
	}
}

// ui_picking returns the UI's `PointerHits` for this frame.
pub fn ui_picking(w &ecs.World) []picking.PointerHits {
	settings := w.get_resource[UiPickingSettings]() or { return [] }
	require_markers := settings.require_markers
	stack := w.get_resource[UiStack]() or { return [] }
	primary := picking.primary_window(w)
	pid_cid := w.component_id[picking.PointerId]() or { return [] }
	cam_cid := w.component_id[camera.Camera]() or { return [] }
	marker_cid := w.component_id[UiPickingCamera]()
	// Pointer positions per camera, in the camera's physical viewport.
	mut by_camera := map[u64][]PointerOnCamera{}
	cameras := w.entities_with_id(cam_cid)
	for pe in w.entities_with_id(pid_cid) {
		pointer := *(w.get[picking.PointerId](pe) or { continue })
		pl := w.get[picking.PointerLocation](pe) or { continue }
		loc := pl.location or { continue }
		for ce in cameras {
			cam := w.get[camera.Camera](ce) or { continue }
			rt := w.get[camera.RenderTarget](ce) or { continue }
			if require_markers {
				mc := marker_cid or { continue }
				if w.get_by_id(ce, mc) == none {
					continue
				}
			}
			t := picking.normalize_render_target(rt, primary) or { continue }
			if t != loc.target {
				continue
			}
			mut pos := loc.position.mul_scalar(cam.target_scaling_factor() or { 1 })
			if vp := cam.viewport {
				min := math.vec2(f32(vp.physical_position.x), f32(vp.physical_position.y))
				max := min + math.vec2(f32(vp.physical_size.x), f32(vp.physical_size.y))
				if !(math.Rect{min, max}).contains(pos) {
					continue
				}
				pos = pos - min
			}
			by_camera[ce.to_bits()] << PointerOnCamera{pointer, pos}
		}
	}
	if by_camera.len == 0 {
		return []
	}
	pick_cid := w.component_id[picking.Pickable]()
	vis_cid := w.component_id[camera.InheritedVisibility]()
	clip_cid := w.component_id[CalculatedClip]()
	layout_cid := w.component_id[text.TextLayoutInfo]()
	block_cid := w.component_id[text.ComputedTextBlock]()
	mut hit_nodes := map[string][]UiHit{}
	mut hit_keys := []string{} // first-seen order of (camera, pointer)
	mut hit_ids := map[string]ecs.Entity{}
	mut hit_pointers := map[string]picking.PointerId{}
	for pi := stack.partition.len - 1; pi >= 0; pi-- {
		r := stack.partition[pi]
		uinodes := stack.uinodes[r.start..r.end]
		if uinodes.len == 0 {
			continue
		}
		tc := w.get[ComputedUiTargetCamera](uinodes[0]) or { continue }
		cam_e := tc.camera or { continue }
		pointers := by_camera[cam_e.to_bits()] or { continue }
		for ni := uinodes.len - 1; ni >= 0; ni-- {
			ne := uinodes[ni]
			node := w.get[ComputedNode](ne) or { continue }
			tf := w.get[UiGlobalTransform](ne) or { continue }
			if node.size == math.Vec2{} {
				continue
			}
			mut visible := false
			if vc := vis_cid {
				if vp := w.get_by_id(ne, vc) {
					visible = unsafe { &camera.InheritedVisibility(vp) }.visible
				}
			}
			if !visible {
				continue
			}
			mut pickable := ?picking.Pickable(none)
			if pc := pick_cid {
				if pp := w.get_by_id(ne, pc) {
					pickable = *unsafe { &picking.Pickable(pp) }
				}
			}
			mut layout := &text.TextLayoutInfo(unsafe { nil })
			mut block := &text.ComputedTextBlock(unsafe { nil })
			if lc := layout_cid {
				if bc := block_cid {
					if lp := w.get_by_id(ne, lc) {
						if bp := w.get_by_id(ne, bc) {
							layout = unsafe { &text.TextLayoutInfo(lp) }
							block = unsafe { &text.ComputedTextBlock(bp) }
						}
					}
				}
			}
			is_text := layout != unsafe { nil }
			if !is_text && require_markers && pickable == none {
				continue
			}
			for p in pointers {
				if !node.contains_point(tf, p.position) {
					continue
				}
				if cc := clip_cid {
					if cp := w.get_by_id(ne, cc) {
						if !unsafe { &CalculatedClip(cp) }.contains_point(p.position) {
							continue
						}
					}
				}
				mut target := ?ecs.Entity(none)
				if is_text {
					if te := pick_ui_text_section(node, tf, p.position, layout, block) {
						if !require_markers || has_pickable(w, pick_cid, te) {
							target = te
						}
					}
				}
				if target == none && (!require_markers || pickable != none) {
					target = ne
				}
				t := target or { continue }
				inv := tf.try_inverse() or { continue }
				local := inv.transform_point2(p.position)
				k := '${cam_e.to_bits()}/${p.pointer.key()}'
				if k !in hit_nodes {
					hit_keys << k
					hit_ids[k] = cam_e
					hit_pointers[k] = p.pointer
				}
				hit_nodes[k] << UiHit{t, pickable, math.vec2(local.x / node.size.x, local.y / node.size.y)}
			}
		}
	}
	mut out := []picking.PointerHits{}
	for k in hit_keys {
		cam_e := hit_ids[k]
		mut picks := []picking.EntityHit{}
		mut depth := f32(0)
		for h in hit_nodes[k] {
			picks << picking.EntityHit{h.entity, picking.hit_data(cam_e, depth, math.vec3(h.position.x,
				h.position.y, 0), none)}
			pk := h.pickable or { break }
			if pk.should_block_lower {
				break
			}
			depth += 0.00001
		}
		order := if cam := w.get[camera.Camera](cam_e) { f32(cam.order) } else { f32(0) }
		out << picking.PointerHits{
			pointer: hit_pointers[k]
			picks:   picks
			order:   order + 0.5
		}
	}
	return out
}

fn has_pickable(w &ecs.World, pick_cid ?ecs.ComponentId, e ecs.Entity) bool {
	pc := pick_cid or { return false }
	return w.get_by_id(e, pc) != none
}

// pick_ui_text_section returns the text span under `point`, if any (Bevy's
// `pick_ui_text_section`).
fn pick_ui_text_section(node &ComputedNode, tf &UiGlobalTransform, point math.Vec2, layout &text.TextLayoutInfo, block &text.ComputedTextBlock) ?ecs.Entity {
	inv := tf.try_inverse()?
	local := inv.transform_point2(point) - node.content_box().min
	for run in layout.run_geometry {
		if run.bounds.contains(local) {
			if int(run.section_index) < block.entities.len {
				return block.entities[int(run.section_index)].entity
			}
			return none
		}
	}
	return none
}
