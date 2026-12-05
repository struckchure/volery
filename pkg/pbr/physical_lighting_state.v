@[has_globals]
module pbr

import log
import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.extract
import volery.pkg.render

struct PhysicalLightingView {
mut:
	texture ?render.Texture
	width   int
	height  int
	uniform []u8
	ready   bool
}

// PhysicalLightingState is the sole owner of this context's lighting resources.
// Like canonical material state, it belongs to one current RenderContext/device.
// No renderer, pipeline cache, frame submission or pass is owned here.
@[heap]
pub struct PhysicalLightingState {
	context voidptr
	ids     PhysicalLightingIds
mut:
	cpu_snapshots map[u64]PhysicalLighting
	snapshots     map[u64]PackedPhysicalLighting
	// pack_buffers hold each view's packed texels, reused every frame; a
	// view's `snapshots` texture bytes are this buffer.
	pack_buffers map[u64][]f32
	views        map[u64]&PhysicalLightingView
	sampler      ?render.Sampler
	// The light-texture array (light_texture.v), shared by the views.
	texture_layers LightTextureLayers
	texture_dirty  bool
	texture_warned map[string]bool
	light_textures ?render.Texture
	// Reflection probes (T11s): each view's environment and probe maps in
	// one array, whether it is ready this frame, and the copy sampler.
	probe_arrays  map[u64]ReflectionProbeArray
	probe_ready   map[u64]bool
	probe_warned  map[u64]bool
	probe_sampler ?render.Sampler
	// Irradiance volumes (T11t): every view's voxels in one 3D atlas.
	irradiance_atlas   IrradianceAtlas
	irradiance_dirty   bool
	irradiance_texture ?render.Texture
	// Clustered decals (T11v): every view's decal images in one array.
	decal_layers          ClusteredDecalLayers
	decal_dirty           bool
	decal_texture         ?render.Texture
	decal_unusable_warned bool
}

__global physical_lighting_state_ptr = unsafe { nil }

// physical_lighting_state returns only the current context's owner.
pub fn physical_lighting_state() ?&PhysicalLightingState {
	if physical_lighting_state_ptr == unsafe { nil } {
		return none
	}
	st := unsafe { &PhysicalLightingState(physical_lighting_state_ptr) }
	if st.context != voidptr(render.context()) {
		return none
	}
	return st
}

// snapshot returns the exact unexposed per-view record used to pack the table.
// Shadow preparation joins PhysicalLight.entity from this record, never a second
// ECS scan whose order/filtering/clustering could disagree with GPU light indices.
pub fn (st &PhysicalLightingState) snapshot(key render.ViewKey) ?PhysicalLighting {
	return st.cpu_snapshots[u64(key)] or { return none }
}

pub struct PhysicalLightingPlugin {}

// build registers read-only extraction and outside-pass view preparation.
pub fn (p PhysicalLightingPlugin) build(mut a app.App) {
	mut world := a.world_mut()
	st := &PhysicalLightingState{
		context: voidptr(render.context())
		ids:     register_physical_lighting_ids(mut world)
	}
	physical_lighting_state_ptr = voidptr(st)
	ptr := voidptr(st)
	mut ctx := render.context()
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut state := unsafe { &PhysicalLightingState(ptr) }
		state.destroy()
	})
	mut sub := a.sub_app_mut(render.render_app)
	// The probe arrays are copied outside the camera pass, after the
	// environment maps are prepared.
	ctx.add_before_view_hook(fn [ptr] (view &render.ExtractedView, _ &render.ViewTargetInfo, mut ctx render.RenderContext) ! {
		mut state := unsafe { &PhysicalLightingState(ptr) }
		state.prepare_reflection_probe_array(view, mut ctx) or {
			state.log_probe_error(view.entity.to_bits(), err)
		}
	})
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractPhysicalLighting{ state: voidptr(st) }))
	sub.add_systems(render.render_schedule, ecs.system(PreparePhysicalLighting{
		state: voidptr(st)
	}).in_set(ecs.set(render.RenderSystems.prepare_views)))
}

struct ExtractPhysicalLighting {
	state voidptr
mut:
	main    ecs.MainThread
	extract ecs.Res[extract.ExtractContext]
}

fn (mut s ExtractPhysicalLighting) run() ! {
	mut st := unsafe { &PhysicalLightingState(s.state) }
	main := s.extract.get().main_world()
	st.cpu_snapshots.clear()
	st.snapshots.clear()
	for _, mut view in st.views {
		view.ready = false
	}
	ctx := render.context()
	for view in ctx.views {
		if view.core != .core_3d {
			continue
		}
		projection_ptr := main.get_by_id(view.entity, st.ids.projection) or {
			log.error('pbr: physical view ${view.entity} has no canonical Projection')
			continue
		}
		projection := unsafe { *&camera.Projection(projection_ptr) }
		data := snapshot_physical_lighting(main, st.ids, view.entity, projection,
			view.world_from_view) or {
			log.error(err.msg())
			continue
		}
		st.cpu_snapshots[view.entity.to_bits()] = data
	}
	// Masks get their array layers, volumes their atlas columns, across all
	// views before packing.
	st.assign_light_texture_layers(main)
	st.assign_irradiance_atlas(main)
	st.assign_clustered_decal_layers(main)
	mut failed := []u64{}
	for key, data in st.cpu_snapshots {
		mut buffer := st.pack_buffers[key] or { []f32{} }
		uniform := pack_physical_lighting_into(data, mut buffer) or {
			log.error(err.msg())
			failed << key
			continue
		}
		st.pack_buffers[key] = buffer
		st.snapshots[key] = packed_physical_lighting(buffer, uniform)
	}
	for key in failed {
		st.cpu_snapshots.delete(key)
	}
}

struct PreparePhysicalLighting {
	state voidptr
mut:
	main ecs.MainThread
}

fn (mut s PreparePhysicalLighting) run() ! {
	mut st := unsafe { &PhysicalLightingState(s.state) }
	if !render.context().device.ready {
		return
	}
	st.prepare_light_textures()
	st.prepare_irradiance_atlas()
	st.prepare_clustered_decals()
	st.prepare()!
}

// prepare executes only outside passes, in prepare_views before material queue.
// Immutable texture replacement is atomic: failure keeps the old handle owned
// but NOT ready, never drawing an earlier snapshot under a new view's metadata.
fn (mut st PhysicalLightingState) prepare() ! {
	mut dead := []u64{}
	for key, _ in st.views {
		if key !in st.snapshots {
			dead << key
		}
	}
	for key in dead {
		view := st.views[key] or { continue }
		if texture := view.texture {
			texture.destroy()
		}
		st.views.delete(key)
		st.pack_buffers.delete(key)
	}
	if st.snapshots.len == 0 {
		if sampler := st.sampler {
			sampler.destroy()
			st.sampler = none
		}
		return
	}
	if st.sampler == none {
		st.sampler = render.create_sampler(render.SamplerDescriptor{
			min_filter:    .nearest
			mag_filter:    .nearest
			mipmap_filter: .nearest
		})!
	}
	for key, packed in st.snapshots {
		mut view := st.views[key] or {
			entry := &PhysicalLightingView{}
			st.views[key] = entry
			entry
		}
		view.ready = false
		// One transient texture per view, written every frame (Bevy writes
		// its light buffers each frame too); made again only when the
		// packed size changes.
		content := packed.texture.data
		width, height := int(packed.texture.width), int(packed.texture.height)
		if view.texture == none || view.width != width || view.height != height {
			if old := view.texture {
				old.destroy()
				view.texture = none
			}
			view.texture = render.create_texture(render.TextureDescriptor{
				label:  'physical_lights_${key}'
				width:  width
				height: height
				format: .rgba32_float
				usage:  render.TextureUsages{
					transient: true
				}
			}, []) or {
				log.error(err.msg())
				continue
			}
			view.width, view.height = width, height
		}
		texture := view.texture or { continue }
		texture.write_transient(content, width * 16, height)
		view.uniform = packed.uniform_bytes()
		view.ready = true
	}
}

// destroy releases resources while the context's device is still alive.
// Per-frame removal/replacement uses the same owner; never call after teardown.
pub fn (mut st PhysicalLightingState) destroy() {
	for _, view in st.views {
		if texture := view.texture {
			texture.destroy()
		}
	}
	if sampler := st.sampler {
		sampler.destroy()
	}
	if textures := st.light_textures {
		textures.destroy()
	}
	st.light_textures = none
	st.texture_layers = LightTextureLayers{}
	for _, probes in st.probe_arrays {
		probes.array.destroy()
	}
	st.probe_arrays.clear()
	st.probe_ready.clear()
	if sampler := st.probe_sampler {
		sampler.destroy()
	}
	st.probe_sampler = none
	if atlas := st.irradiance_texture {
		atlas.destroy()
	}
	st.irradiance_texture = none
	st.irradiance_atlas = IrradianceAtlas{}
	if decals := st.decal_texture {
		decals.destroy()
	}
	st.decal_texture = none
	st.decal_layers = ClusteredDecalLayers{}
	st.views.clear()
	st.cpu_snapshots.clear()
	st.snapshots.clear()
	st.sampler = none
}

// bind_physical_lighting does ONLY lookup and tracked binding. A fixed-superset
// shader needs valid light bindings even when the material is runtime-unlit.
fn bind_physical_lighting(key render.ViewKey, _ &PreparedMaterial, mut pass render.TrackedRenderPass) render.DrawResult {
	st := physical_lighting_state() or { return .skip }
	view := st.views[u64(key)] or { return .skip }
	if !view.ready {
		return .skip
	}
	texture := view.texture or { return .skip }
	sampler := st.sampler or { return .skip }
	pass.set_view(physical_light_view_slot, texture.view)
	pass.set_sampler(physical_light_sampler_slot, sampler.handle)
	return .success
}
