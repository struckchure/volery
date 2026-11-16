module sprite_render

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.material
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.shader
import volery.pkg.transform

// Wireframe2d selects antialiased barycentric edges instead of the source
// material's fill, without removing that material. Colors do not select draws.
pub struct Wireframe2d {}

pub struct NoWireframe2d {}

pub struct Wireframe2dColor {
pub mut:
	color color.Color = color.color_white
}

pub struct Wireframe2dConfig {
pub mut:
	global        bool
	default_color color.Color = color.color_white
}

// wireframe2d_enabled applies opt-out precedence over marker/global selection.
// A color override alone never enables wireframe rendering.
pub fn wireframe2d_enabled(mut w ecs.World, e ecs.Entity) bool {
	no_id := w.register_component[NoWireframe2d]()
	if _ := w.get_by_id(e, no_id) {
		return false
	}
	id := w.register_component[Wireframe2d]()
	if _ := w.get_by_id(e, id) {
		return true
	}
	if config := w.get_resource[Wireframe2dConfig]() {
		return config.global
	}
	return false
}

struct WireframeMaterial {
	color color.Color
	width f32
}

struct WireframeMaterial2d {
	handle asset.Handle[WireframeMaterial]
}

struct WireframeDraw {
	child ecs.Entity
	key   string
	style string
}

pub struct Wireframe2dPlugin {}

// build registers the edge material, source-fill extraction filter and retained
// child synchronization with the canonical 2D mesh phases.
pub fn (p Wireframe2dPlugin) build(mut a app.App) {
	mut w := a.world_mut()
	component := w.register_component[WireframeMaterial2d]()
	a.add_plugins(pbr.MaterialPlugin[WireframeMaterial]{
		shader_module:   'sprite_render::wireframe2d'
		prepare:         prepare_wireframe_material
		register_mesh3d: false
		mesh2d:          pbr.MaterialComponentReader{
			component: component
			asset_key: wireframe_material_key
		}
	})
	a.init_resource[Wireframe2dConfig]()
	draw_id := w.register_component[WireframeDraw]()
	mut state := pbr.mesh_material_state()
	state.add_instance_filter(fn [draw_id] (main &ecs.World, core render.CorePipeline, inst pbr.RenderMeshInstance) pbr.MeshInstanceSelection {
		if core == .core_2d {
			if _ := main.get_by_id(inst.main_entity, draw_id) {
				return pbr.MeshInstanceSelection{ keep: false }
			}
		}
		return pbr.MeshInstanceSelection{ keep: true, instance: inst }
	})
	a.add_systems(app.post_update, ecs.system(SyncWireframes{})
		.after(ecs.system_set[SyncSprites]())
		.before(ecs.set(transform.TransformSystems.propagate))
		.before(ecs.set(camera.VisibilitySystems.calculate_bounds)))
}

fn wireframe_material_key(p voidptr) string {
	return render.asset_key(unsafe { &WireframeMaterial2d(p) }.handle.id)
}

fn prepare_wireframe_material(m &WireframeMaterial, mut _ render.RenderContext) !pbr.PreparedMaterial {
	if !math.Vec2{m.width, 0}.is_finite() || m.width <= 0 || m.width > 1024 {
		return error('wireframe: width must be in (0, 1024]')
	}
	c := m.color.to_linear()
	data := [c.red, c.green, c.blue, c.alpha, m.width, f32(0), 0, 0]!
	return pbr.PreparedMaterial{
		uniforms:          [material.UniformBlock{
			binding: shader.ub_material_first
			bytes:   unsafe { (&u8(&data)).vbytes(32).clone() }
		}]
		alpha_mode:        .blend
		vertex_attributes: [
			mesh.attribute_position.at_shader_location(0),
			mesh.attribute_barycentric.at_shader_location(1),
		]
	}
}

struct SyncWireframes {
mut:
	world ecs.WorldAccess
}

fn (mut s SyncWireframes) run() ! {
	mut w := s.world.get_mut()
	mesh_id := w.register_component[mesh.Mesh2d]()
	draw_id := w.register_component[WireframeDraw]()
	material_id := w.register_component[WireframeMaterial2d]()
	color_id := w.register_component[Wireframe2dColor]()
	mut mesh_ref := w.resource_mut[asset.Assets[mesh.Mesh]]()
	mut meshes := mesh_ref.get_mut()
	mut material_ref := w.resource_mut[asset.Assets[WireframeMaterial]]()
	mut materials := material_ref.get_mut()
	mut live := map[u64]bool{}
	for e in w.entities_with_id(mesh_id) {
		// Never recursively wireframe the adapter's own generated edge mesh.
		if _ := w.get_by_id(e, material_id) {
			continue
		}
		if !wireframe2d_enabled(mut w, e) {
			continue
		}
		mp := w.get_by_id(e, mesh_id) or { continue }
		handle := unsafe { &mesh.Mesh2d(mp) }.handle
		source := meshes.get(handle.id) or { continue }
		revision := meshes.revision(handle.id) or { continue }
		key := '${meshes.cache_key(handle.id)}:${revision}'
		mut tag := WireframeMaterial{ color: color.color_white, width: 1.25 }
		if config := w.get_resource[Wireframe2dConfig]() {
			tag = WireframeMaterial{ ...tag, color: config.default_color }
		}
		if cp := w.get_by_id(e, color_id) {
			tag = WireframeMaterial{ ...tag, color: unsafe { &Wireframe2dColor(cp) }.color }
		}
		style := tag.str()
		mut child := ecs.Entity{}
		mut previous := ?ecs.Entity(none)
		if dp := w.get_by_id(e, draw_id) {
			old := unsafe { *(&WireframeDraw(dp)) }
			if old.key == key && old.style == style {
				sync_draw_settings(mut w, e, old.child)!
				live[e.to_bits()] = true
				continue
			}
			previous = old.child
		}
		expanded := if source.contains_attribute(mesh.attribute_barycentric.id) {
			source.clone_mesh()
		} else {
			source.with_barycentric_wireframe() or { continue }
		}
		if old_child := previous {
			w.despawn(old_child)
		}
		mh := meshes.add(expanded)
		mat := materials.add(WireframeMaterial{tag.color, tag.width})
		child = w.spawn(mesh.Mesh2d{mh})
		w.insert(child, WireframeMaterial2d{mat})!
		w.insert(child, ecs.ChildOf{ parent: e })!
		sync_draw_settings(mut w, e, child)!
		w.insert(e, WireframeDraw{child, key, style})!
		live[e.to_bits()] = true
	}
	for e in w.entities_with_id(draw_id) {
		if e.to_bits() in live {
			continue
		}
		dp := w.get_by_id(e, draw_id) or { continue }
		child := unsafe { &WireframeDraw(dp) }.child
		w.despawn(child)
		w.remove[WireframeDraw](e)!
	}
}
