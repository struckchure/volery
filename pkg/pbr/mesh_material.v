@[has_globals]
module pbr

import hash.fnv1a
import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.extract
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.shader
import volery.pkg.transform
import log

// The mesh material pipeline (Bevy's `MeshRenderPlugin`, `MeshPipeline`,
// `MaterialPipeline` and the systems `extract_meshes`,
// `specialize_material_meshes`, `queue_material_meshes`,
// `batch_and_prepare_*_render_phase` and the `DrawMaterial` render
// commands), non-generic: every material type is reached through its
// `MaterialProperties`. Render state lives in one heap object, as in
// `volery.render` (type-keyed resources are unreliable across render
// closures on the pinned V).

// Phase names, as registered with `render.RenderPhases`.
pub const opaque_3d = 'Opaque3d'
pub const alpha_mask_3d = 'AlphaMask3d'
// Bevy's deferred phases: opaque and alpha-masked items of deferred
// materials, drawn into the G-buffer by the deferred prepass.
pub const opaque_3d_deferred = 'Opaque3dDeferred'
pub const alpha_mask_3d_deferred = 'AlphaMask3dDeferred'
pub const transparent_3d = 'Transparent3d'

pub const opaque_2d = 'Opaque2d'
pub const alpha_mask_2d = 'AlphaMask2d'
pub const transparent_2d = 'Transparent2d'

// RenderMeshInstance is a visible mesh entity as the render world sees it
// (Bevy's `RenderMeshInstance` and its material binding).
pub struct RenderMeshInstance {
pub:
	main_entity      ecs.Entity
	mesh_key         string
	transform        math.Affine3A
	material_type    u16
	material_key     string
	receives_shadows bool = true
	// transmitted_shadow_receiver is `light.TransmittedShadowReceiver`.
	transmitted_shadow_receiver bool
	lightmap                    ?Lightmap
	// skin_index and morph_index locate the instance's joint matrices and
	// morph weights this frame (`no_index` without).
	skin_index  u32 = no_index
	morph_index u32 = no_index
	// visibility_range is the entity's `camera.VisibilityRange`.
	visibility_range ?camera.VisibilityRange
	// tag is the entity's `mesh.MeshTag`.
	tag u32
pub mut:
	material_slot u16
}

// has_crossfading_visibility_range reports whether the instance's
// visibility range dithers (Bevy's
// `RenderVisibilityRanges::entity_has_crossfading_visibility_ranges`).
pub fn (inst &RenderMeshInstance) has_crossfading_visibility_range() bool {
	r := inst.visibility_range or { return false }
	return !r.is_abrupt()
}

// MeshInstanceSelection explicitly keeps/replaces or suppresses a draw.
// Suppression is independent of optional per-instance metadata such as lightmaps.
pub struct MeshInstanceSelection {
pub:
	keep     bool
	instance RenderMeshInstance
}

// MeshInstanceFilterFn is an extraction-only material-selection edge. A domain
// adapter may replace/suppress a draw without removing arbitrary typed source
// components. Filters run in registration order before canonical preparation.
pub type MeshInstanceFilterFn = fn (main &ecs.World, core render.CorePipeline, instance RenderMeshInstance) MeshInstanceSelection

struct ViewData {
mut:
	core         render.CorePipeline
	target_image string
	visible      []ecs.Entity
	uniform      &ViewUniformData = unsafe { nil }
	key          MeshPipelineKey
	format       render.ViewTargetFormat
	rangefinder  render.ViewRangefinder3d
	// phase of each queued entity: 0 opaque, 1 mask, 2 transparent,
	// 3 opaque deferred, 4 mask deferred, 5 transmissive.
	queued map[u64]u8
	// transmission is the camera's `ScreenSpaceTransmission`.
	transmission ?ScreenSpaceTransmission
	// deferred is set for a camera with DeferredPrepass (and MSAA off).
	deferred bool
	// ready is set once the view was queued this frame.
	ready bool
}

fn (mut vd ViewData) sort_visible() {
	if vd.core == .core_2d {
		vd.visible.sort(a.to_bits() < b.to_bits())
	}
}

fn (vd &ViewData) sort_key(inst &RenderMeshInstance) u64 {
	if vd.core == .core_2d {
		// Painter order: lower world Z first, higher Z on top.
		return u64(render.f32_sort_key(inst.transform.translation.z))
	}
	return u64(render.f32_sort_key(vd.rangefinder.distance(inst.transform.translation.to_vec3())))
}

// MeshMaterialState is the render world's mesh and material state.
@[heap]
pub struct MeshMaterialState {
pub mut:
	instances map[u64]RenderMeshInstance
	// CPU instances are domain-specific: one entity may have both Mesh2d
	// and Mesh3d with different mesh/material handles. GPU state stays shared.
	instances_2d     map[u64]RenderMeshInstance
	instance_filters []MeshInstanceFilterFn
	// slots are the prepared materials drawn this frame, by material slot
	// (the bind group index in batch set keys).
	slots       []PreparedMaterial
	slot_lookup map[string]u16
	views       map[u64]&ViewData
	pipelines   map[u64]render.CachedRenderPipelineId
	// uniform_blocks has a bit per uniform block slot the pipeline's
	// shader declares, by pipeline id: sokol rejects uniforms for
	// undeclared blocks.
	uniform_blocks map[u32]u8
	// luts has the tonemapping method of pipelines whose shader samples the
	// tonemapping LUT, by pipeline id.
	luts            map[u32]render.Tonemapping
	tonemapping_lut ?render.TonemappingLuts
	// reads_prepass marks pipelines whose shader reads the prepass
	// (`pbr::prepass::utils`, views 3-5), by pipeline id.
	reads_prepass map[u32]bool
	// reads_ssao marks pipelines whose shader reads the SSAO texture.
	reads_ssao map[u32]bool
	// samples_view_lighting marks pipelines whose shader reads the view's
	// lights, shadows and environment (Bevy's mesh view bind group, which
	// every material gets).
	samples_view_lighting map[u32]bool
	// writes_oit marks pipelines whose shader adds fragments to the view's
	// OIT lists (`MATERIAL_OIT_ENABLED`, view 7), by pipeline id.
	writes_oit map[u32]bool
	// samples_area_luts marks pipelines whose shader samples the LTC tables
	// (`AREA_LIGHT_LUTS`, view 8), by pipeline id; area_light_luts is the
	// tables' texture, created with the first such pipeline.
	samples_area_luts map[u32]bool
	area_light_luts   ?render.Texture
	// samples_light_textures marks pipelines whose shader samples the
	// light-texture array (`LIGHT_TEXTURES`, view 9), by pipeline id.
	samples_light_textures map[u32]bool
	// samples_transmission marks pipelines whose shader samples the view
	// transmission texture (`VIEW_TRANSMISSION_TEXTURE`, view 10).
	samples_transmission map[u32]bool
	// samples_irradiance marks pipelines whose shader samples the
	// irradiance-volume atlas (`IRRADIANCE_VOLUME`, view 11).
	samples_irradiance map[u32]bool
	// samples_decals marks pipelines whose shader samples the clustered
	// decal array (`CLUSTERED_DECALS_ARE_USABLE`, view 12).
	samples_decals map[u32]bool
	// samples_atmosphere marks pipelines whose shader samples the view's
	// atmosphere transmittance LUT (view 13, T11x).
	samples_atmosphere map[u32]bool
	// transmission_textures are this frame's view transmission textures,
	// by view.
	transmission_textures map[u64]render.Texture
	// view_defs_dropped records the view inputs a material's GL 4.1 variant
	// had no image unit for (warned once each).
	view_defs_dropped map[string]bool
	failed            map[u64]bool
	layouts           mesh.MeshVertexBufferLayouts
	// Last observed refs remain available to existing diagnostic/custom code.
	// Always refreshed from GpuMesh.layout; asset identity is not layout identity.
	layout_refs     map[string]mesh.MeshVertexBufferLayoutRef
	instance_buffer &render.GpuArrayBuffer = unsafe { nil }
	// preprocess builds the instance buffer with compute (T11ai).
	preprocess         &MeshPreprocessState = &MeshPreprocessState{}
	skin_morph         &SkinMorphData       = &SkinMorphData{}
	opaque_id          render.PhaseId
	opaque_deferred_id render.PhaseId
	mask_deferred_id   render.PhaseId
	deferred_prepass   ecs.ComponentId
	default_method     ecs.ComponentId
	// default_deferred is DefaultOpaqueRendererMethod this frame.
	default_deferred  bool
	mask_id           render.PhaseId
	transparent_id    render.PhaseId
	transmissive_id   render.PhaseId
	opaque_2d_id      render.PhaseId
	mask_2d_id        render.PhaseId
	transparent_2d_id render.PhaseId
	draw_fn           render.DrawFunctionId
	// view_uniform and globals_uniform hold the drawn view's uniform bytes
	// and the globals' until the draw.
	view_uniform    []u8
	globals_uniform []u8
mut:
	mesh3d              ecs.ComponentId
	mesh2d              ecs.ComponentId
	gt                  ecs.ComponentId
	visible             ecs.ComponentId
	not_shadow_receiver ecs.ComponentId
	transmitted_shadow  ecs.ComponentId
	transmission        ecs.ComponentId
	lightmap            ecs.ComponentId
	visibility_range    ecs.ComponentId
	mesh_tag            ecs.ComponentId
	class               int
	class_2d            int
}

// add_instance_filter registers an escaping extraction callback. Passing it
// through this edge avoids pinned V destroying a captured temporary appended
// directly to the function array at the caller's scope exit.
pub fn (mut state MeshMaterialState) add_instance_filter(filter MeshInstanceFilterFn) {
	state.instance_filters << filter
}

struct MaterialPhaseIds {
	opaque      render.PhaseId
	mask        render.PhaseId
	transparent render.PhaseId
}

fn (st &MeshMaterialState) phase_ids(core render.CorePipeline) MaterialPhaseIds {
	if core == .core_2d {
		return MaterialPhaseIds{st.opaque_2d_id, st.mask_2d_id, st.transparent_2d_id}
	}
	return MaterialPhaseIds{st.opaque_id, st.mask_id, st.transparent_id}
}

fn (st &MeshMaterialState) instance(core render.CorePipeline, key u64) ?RenderMeshInstance {
	if core == .core_2d {
		return st.instances_2d[key] or { return none }
	}
	return st.instances[key] or { return none }
}

fn (mut st MeshMaterialState) store_instance(core render.CorePipeline, key u64, inst RenderMeshInstance) {
	if core == .core_2d {
		st.instances_2d[key] = inst
	} else {
		st.instances[key] = inst
	}
}

// mesh_material_state returns the app's mesh material state.
pub fn mesh_material_state() &MeshMaterialState {
	return unsafe { &MeshMaterialState(mesh_material_state_ptr) }
}

__global mesh_material_state_ptr = unsafe { nil }

// MeshMaterialPlugin adds the mesh material pipeline (Bevy's
// `MeshRenderPlugin` and `MaterialsPlugin`); `MaterialPlugin[M]` adds it.
pub struct MeshMaterialPlugin {
pub:
	// use_gpu_instance_buffer_builder builds the mesh instance data with
	// compute where the backend has it (Bevy's `MeshRenderPlugin` field of
	// the same name, T11ai); off, the CPU builds it everywhere.
	use_gpu_instance_buffer_builder bool = true
}

// build adds mesh and image render assets, the phases, the extract,
// queue and prepare systems and the draw hook.
pub fn (p MeshMaterialPlugin) build(mut a app.App) {
	if !a.is_plugin_added[render.MeshRenderAssetPlugin]() {
		a.add_plugins(render.MeshRenderAssetPlugin{})
	}
	if !a.is_plugin_added[render.ImageRenderAssetPlugin]() {
		a.add_plugins(render.ImageRenderAssetPlugin{})
	}
	mut st := &MeshMaterialState{}
	mut w := a.world_mut()
	st.mesh3d = w.register_component[mesh.Mesh3d]()
	st.mesh2d = w.register_component[mesh.Mesh2d]()
	st.gt = w.register_component[transform.GlobalTransform]()
	st.visible = w.register_component[camera.VisibleEntities]()
	st.not_shadow_receiver = w.register_component[light.NotShadowReceiver]()
	st.transmitted_shadow = w.register_component[light.TransmittedShadowReceiver]()
	st.transmission = w.register_component[ScreenSpaceTransmission]()
	st.lightmap = w.register_component[Lightmap]()
	st.visibility_range = w.register_component[camera.VisibilityRange]()
	st.mesh_tag = w.register_component[mesh.MeshTag]()
	st.preprocess.enabled = p.use_gpu_instance_buffer_builder
	st.class = camera.visibility_class_id[mesh.Mesh3d]()
	st.class_2d = camera.visibility_class_id[mesh.Mesh2d]()
	mut phases := render.render_phases()
	st.opaque_id = phases.register_binned_phase(opaque_3d)
	st.mask_id = phases.register_binned_phase(alpha_mask_3d)
	st.transparent_id = phases.register_sorted_phase(transparent_3d)
	st.transmissive_id = phases.register_sorted_phase(transmissive_3d)
	st.opaque_deferred_id = phases.register_binned_phase(opaque_3d_deferred)
	st.mask_deferred_id = phases.register_binned_phase(alpha_mask_3d_deferred)
	st.deferred_prepass = w.register_component[environment.DeferredPrepass]()
	st.default_method = w.register_component[DefaultOpaqueRendererMethod]()
	ptr := voidptr(st)
	mut odp := phases.binned_phase(st.opaque_deferred_id)
	odp.draw_functions.add('draw_material', draw_material, ptr)
	mut mdp := phases.binned_phase(st.mask_deferred_id)
	mdp.draw_functions.add('draw_material', draw_material, ptr)
	st.draw_fn = phases.binned_phase(st.opaque_id).draw_functions.add('draw_material', draw_material,
		ptr)
	mut mask := phases.binned_phase(st.mask_id)
	mask.draw_functions.add('draw_material', draw_material, ptr)
	mut tr := phases.sorted_phase(st.transparent_id)
	tr.draw_functions.add('draw_material', draw_material, ptr)
	mut tm := phases.sorted_phase(st.transmissive_id)
	tm.draw_functions.add('draw_material', draw_material, ptr)
	st.opaque_2d_id = phases.register_binned_phase(opaque_2d)
	st.mask_2d_id = phases.register_binned_phase(alpha_mask_2d)
	st.transparent_2d_id = phases.register_sorted_phase(transparent_2d)
	mut op2 := phases.binned_phase(st.opaque_2d_id)
	op2.draw_functions.add('draw_material', draw_material, ptr)
	mut mask2 := phases.binned_phase(st.mask_2d_id)
	mask2.draw_functions.add('draw_material', draw_material, ptr)
	mut tr2 := phases.sorted_phase(st.transparent_2d_id)
	tr2.draw_functions.add('draw_material', draw_material, ptr)
	mesh_material_state_ptr = ptr
	mut ctx := render.context()
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut state := unsafe { &MeshMaterialState(ptr) }
		state.release_device()
	})
	ctx.add_view_hook(fn [ptr] (view &render.ExtractedView, mut ctx render.RenderContext) {
		draw_view(unsafe { &MeshMaterialState(ptr) }, view, mut ctx)
	})
	// Transmissive steps copy the main texture into the view's transmission
	// texture, prepared before the main pass.
	ctx.add_view_main_pass_split_query(fn [ptr] (view &render.ExtractedView) bool {
		return unsafe { &MeshMaterialState(ptr) }.transmission_steps(view.entity.to_bits()) > 0
	})
	ctx.add_before_view_hook(fn [ptr] (view &render.ExtractedView, target &render.ViewTargetInfo, mut ctx render.RenderContext) ! {
		mut state := unsafe { &MeshMaterialState(ptr) }
		// The frame's mesh preprocessing, before the first view draws.
		state.preprocess.dispatch()
		state.prepare_transmission_texture(view, target, mut ctx)!
	})
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractMeshMaterials{
		state: ptr
	}))
	sub.add_systems(render.render_schedule, ecs.system(QueueMeshMaterials{
		state: ptr
	}).in_set(ecs.set(render.RenderSystems.queue)))
	sub.add_systems(render.render_schedule, ecs.system(PrepareMeshUniforms{
		state: ptr
	}).in_set(ecs.set(render.RenderSystems.prepare)))
}

// ExtractMeshMaterials copies the visible mesh entities of every 3D view
// with their transform and material (Bevy's `extract_meshes_for_cpu_building`
// and `extract_mesh_materials`), through component ids.
struct ExtractMeshMaterials {
	state voidptr
mut:
	main    ecs.MainThread
	extract ecs.Res[extract.ExtractContext]
}

fn (mut s ExtractMeshMaterials) run() ! {
	mut st := unsafe { &MeshMaterialState(s.state) }
	main := s.extract.get().main_world()
	ctx := render.context()
	st.instances.clear()
	st.instances_2d.clear()
	st.default_deferred = false
	if p := main.resource_ptr_by_id(st.default_method) {
		st.default_deferred = unsafe { *&DefaultOpaqueRendererMethod(p) }.method == .deferred
	}
	mut sm := st.skin_morph
	sm.clear()
	sm.init(main)
	mut live := map[u64]bool{}
	for v in ctx.views {
		vk := v.entity.to_bits()
		live[vk] = true
		mut vd := st.views[vk] or {
			d := &ViewData{
				uniform: &ViewUniformData{}
			}
			st.views[vk] = d
			d
		}
		vd.visible.clear()
		vd.ready = false
		if vd.core != v.core {
			// Retained bins belong to the old domain. A camera switching
			// cores must not resurrect them if it switches back later.
			ids := st.phase_ids(vd.core)
			mut phases := render.render_phases()
			phases.binned_phase(ids.opaque).views.delete(vk)
			phases.binned_phase(ids.mask).views.delete(vk)
			phases.sorted_phase(ids.transparent).views.delete(vk)
			phases.sorted_phase(st.transmissive_id).views.delete(vk)
			vd.queued.clear()
		}
		vd.core = v.core
		vd.target_image = v.image_key
		vd.deferred = v.core == .core_3d && main.get_by_id(v.entity, st.deferred_prepass) != none
		vd.transmission = none
		if v.core == .core_3d {
			if tp := main.get_by_id(v.entity, st.transmission) {
				vd.transmission = *unsafe { &ScreenSpaceTransmission(tp) }
			}
		}
		vp := main.get_by_id(v.entity, st.visible) or { continue }
		ve := unsafe { &camera.VisibleEntities(vp) }
		class := if v.core == .core_2d { st.class_2d } else { st.class }
		for e in ve.get(class) {
			vd.visible << e
			k := e.to_bits()
			if _ := st.instance(v.core, k) {
				continue
			}
			mesh_component := if v.core == .core_2d { st.mesh2d } else { st.mesh3d }
			mp := main.get_by_id(e, mesh_component) or { continue }
			mesh_key := if v.core == .core_2d {
				render.asset_key(unsafe { &mesh.Mesh2d(mp) }.handle.id)
			} else {
				render.asset_key(unsafe { &mesh.Mesh3d(mp) }.handle.id)
			}
			mut gt := transform.GlobalTransform{}
			if gp := main.get_by_id(e, st.gt) {
				gt = *unsafe { &transform.GlobalTransform(gp) }
			}
			// Every visible mesh gets an instance, with or without a
			// material (Bevy's `RenderMeshInstances`): custom draw functions
			// use the mesh uniforms too.
			mut inst := RenderMeshInstance{
				main_entity:                 e
				mesh_key:                    mesh_key
				transform:                   gt.affine
				material_type:               no_material_type
				receives_shadows:            main.get_by_id(e, st.not_shadow_receiver) == none
				transmitted_shadow_receiver: main.get_by_id(e, st.transmitted_shadow) != none
			}
			if v.core != .core_2d {
				inst = RenderMeshInstance{
					...inst
					skin_index:  sm.extract_skin(main, e)
					morph_index: sm.extract_morph(main, e, mesh_key)
				}
			}
			if rp := main.get_by_id(e, st.visibility_range) {
				inst = RenderMeshInstance{
					...inst
					visibility_range: *unsafe { &camera.VisibilityRange(rp) }
				}
			}
			if tp := main.get_by_id(e, st.mesh_tag) {
				inst = RenderMeshInstance{
					...inst
					tag: unsafe { &mesh.MeshTag(tp) }.value
				}
			}
			if lp := main.get_by_id(e, st.lightmap) {
				inst = RenderMeshInstance{
					...inst
					lightmap: *unsafe { &Lightmap(lp) }
				}
			}
			for props in material_types {
				reader := if v.core == .core_2d {
					props.mesh2d or { continue }
				} else {
					if !props.mesh3d_enabled {
						continue
					}
					MaterialComponentReader{props.component, props.asset_key}
				}
				cp := main.get_by_id(e, reader.component) or { continue }
				inst = RenderMeshInstance{
					...inst
					material_type: props.material_type
					material_key:  reader.asset_key(cp)
				}
				break
			}
			mut selected := inst
			mut keep := true
			for filter in st.instance_filters {
				decision := filter(main, v.core, selected)
				if !decision.keep {
					keep = false
					break
				}
				selected = decision.instance
			}
			if keep {
				st.store_instance(v.core, k, selected)
			}
		}
		// Sorted phases are stable. Seed only 2D with a full entity-bit
		// tie-break so equal painter depths never depend on visibility order.
		vd.sort_visible()
	}
	// Views that are gone lose their phases.
	mut dead := []u64{}
	for k, _ in st.views {
		if k !in live {
			dead << k
		}
	}
	for k in dead {
		st.views.delete(k)
	}
}

// view_format is the pass a view's hooks draw into (the camera driver's
// rule in render/view_target.v: an rgba8 sRGB or, with `Hdr`, rgba16
// float main texture with the camera's MSAA and depth24/stencil8).
fn view_format(v &render.ExtractedView) render.ViewTargetFormat {
	// Set by render at extraction.
	return v.format
}

// QueueMeshMaterials specialises and queues every visible mesh into its
// material's phase (Bevy's `specialize_material_meshes` and
// `queue_material_meshes`). Bins persist between frames; entities no
// longer queued in a phase are removed from it.
struct QueueMeshMaterials {
	state voidptr
mut:
	main ecs.MainThread
}

fn (mut s QueueMeshMaterials) run() ! {
	mut st := unsafe { &MeshMaterialState(s.state) }
	mut ctx := render.context()
	if !ctx.device.ready {
		return
	}
	mut phases := render.render_phases()
	meshes := render.render_assets[render.GpuMesh]()
	st.slots.clear()
	st.slot_lookup.clear()
	for v in ctx.views {
		vk := v.entity.to_bits()
		mut vd := st.views[vk] or { continue }
		vd.format = view_format(&v)
		vd.key = MeshPipelineKey(u64(mesh_view_key(&v)) | u64(view_effects_key(vk)) | u64(area_light_luts_view_key(vk)) | u64(pcss_view_key(vk)) | u64(light_textures_view_key(vk)) | u64(irradiance_volume_view_key(vk)) | u64(clustered_decals_view_key(vk)) | u64(atmosphere_view_key(vk)))
		vd.rangefinder = render.ViewRangefinder3d.from_world_from_view(math.affine3a_from_mat4(v.world_from_view))
		unsafe {
			*vd.uniform = view_uniform(&v, ctx.globals.frame_count)
			vd.uniform.set_color_grading(&v.grading)
		}
		ids := st.phase_ids(vd.core)
		mut opaque := phases.binned_phase(ids.opaque)
		mut mask := phases.binned_phase(ids.mask)
		mut transparent := phases.sorted_phase(ids.transparent)
		mut transmissive := phases.sorted_phase(st.transmissive_id)
		view_key := render.ViewKey(vk)
		opaque.prepare_for_new_frame(view_key)
		mask.prepare_for_new_frame(view_key)
		transparent.prepare_for_new_frame(view_key)
		if vd.core == .core_3d {
			transmissive.prepare_for_new_frame(view_key)
		}
		mut opaque_deferred := phases.binned_phase(st.opaque_deferred_id)
		mut mask_deferred := phases.binned_phase(st.mask_deferred_id)
		if vd.deferred {
			opaque_deferred.prepare_for_new_frame(view_key)
			mask_deferred.prepare_for_new_frame(view_key)
		}
		mut op := opaque.get(view_key) or { continue }
		mut mp := mask.get(view_key) or { continue }
		mut tp := transparent.get(view_key) or { continue }
		// Bevy renders transmissive materials by their alpha mode when the
		// camera has no `ScreenSpaceTransmission`.
		transmission_key := if t := vd.transmission {
			transmissive_view_key(t)
		} else {
			mesh_key_none
		}
		oit_key := oit_view_key(vk)
		mut queued := map[u64]u8{}
		for e in vd.visible {
			k := e.to_bits()
			mut inst := st.instance(vd.core, k) or { continue }
			if inst.material_type == no_material_type {
				continue // drawn by a program's own phase items
			}
			props := material_properties(inst.material_type)
			pm := props.get_prepared(inst.material_key) or { continue }
			gm := meshes.get_by_key(inst.mesh_key) or { continue }
			mut phase_type := pm.phase()
			if phase_type == .transmissive && (vd.core != .core_3d || vd.transmission == none) {
				phase_type = pm.alpha_mode.phase()
			}
			deferred := renders_deferred(vd.deferred, phase_type, pm.opaque_method, st.default_deferred)
			item_key := if phase_type == .transmissive {
				MeshPipelineKey(u64(vd.key) | u64(transmission_key))
			} else if phase_type == .transparent && vd.core == .core_3d && props.oit
				&& oit_alpha_mode(pm.alpha_mode) {
				// Bevy's `OIT_ENABLED` view bit with `Material::enable_oit`.
				MeshPipelineKey(u64(vd.key) | u64(oit_key))
			} else {
				vd.key
			}
			pip := st.specialize(mut ctx, vd.core, item_key, &inst, &gm, &pm, deferred) or {
				continue
			}
			slot := st.material_slot(inst.material_type, inst.material_key, lightmap_binding_key(inst.lightmap), pm)
			inst.material_slot = slot
			st.store_instance(vd.core, k, inst)
			if deferred {
				bsk := render.pack_batch_set_key(pip, st.draw_fn, slot, 0, 0)
				bin := fnv1a.sum64_string(inst.mesh_key)
				phase := if phase_type == .opaque { u8(3) } else { u8(4) }
				mut dp := if phase == 3 {
					opaque_deferred.get(render.ViewKey(vk)) or { continue }
				} else {
					mask_deferred.get(render.ViewKey(vk)) or { continue }
				}
				dp.add(bsk, bin, e, e, 0, .batchable_mesh)
				queued[k] = phase
				continue
			}
			match phase_type {
				.opaque, .alpha_mask {
					bsk := render.pack_batch_set_key(pip, st.draw_fn, slot, 0, 0)
					bin := fnv1a.sum64_string(inst.mesh_key)
					if phase_type == .opaque {
						op.add(bsk, bin, e, e, 0, .batchable_mesh)
						queued[k] = 0
					} else {
						mp.add(bsk, bin, e, e, 0, .batchable_mesh)
						queued[k] = 1
					}
				}
				.transmissive {
					mut tm := transmissive.get(view_key) or { continue }
					tm.add_transient(render.PhaseItem{
						entity:      e
						main_entity: e
						pipeline:    pip
						draw_fn:     st.draw_fn
						sort_key:    vd.sort_key(&inst)
					})
					queued[k] = 5
				}
				else {
					tp.add_transient(render.PhaseItem{
						entity:      e
						main_entity: e
						pipeline:    pip
						draw_fn:     st.draw_fn
						sort_key:    vd.sort_key(&inst)
					})
					queued[k] = 2
				}
			}
		}
		// Sweep: entities binned last frame that are not in the same phase now.
		for k, ph in vd.queued {
			now := queued[k] or { 255 }
			if now == ph {
				continue
			}
			e := ecs.Entity.from_bits(k)
			if ph == 0 {
				op.remove(e)
			} else if ph == 1 {
				mp.remove(e)
			} else if ph == 3 || ph == 4 {
				id := if ph == 3 { st.opaque_deferred_id } else { st.mask_deferred_id }
				if mut dp := phases.binned_phase(id).get(view_key) {
					dp.remove(e)
				}
			}
		}
		vd.queued = queued.move()
		vd.ready = true
	}
}

// material_slot returns the frame's slot of a prepared material.
fn (mut st MeshMaterialState) material_slot(material_type u16, key string, mesh_binding string, pm PreparedMaterial) u16 {
	k := '${material_type}:${key}:${mesh_binding}'
	if s := st.slot_lookup[k] {
		return s
	}
	s := u16(st.slots.len)
	st.slots << pm
	st.slot_lookup[k] = s
	return s
}

// specialize returns the pipeline of a mesh with a material in a view
// (Bevy's `MeshPipeline::specialize` followed by
// `MaterialPipeline::specialize`), queueing it the first time.
fn (mut st MeshMaterialState) specialize(mut ctx render.RenderContext, core render.CorePipeline, view_key MeshPipelineKey, inst &RenderMeshInstance, gm &render.GpuMesh, pm &PreparedMaterial, deferred bool) ?render.CachedRenderPipelineId {
	index := if _ := gm.index_buffer { ?mesh.IndexFormat(gm.index_format) } else { none }
	mut key := MeshPipelineKey(u64(view_key) | u64(key_from_primitive_topology_and_index(gm.topology,
		index)) | u64(key_from_alpha_mode(pm.alpha_mode)))
	if _ := gm.morph_targets {
		key = MeshPipelineKey(u64(key) | u64(mesh_key_morph_targets))
	}
	if inst.has_crossfading_visibility_range() {
		key = MeshPipelineKey(u64(key) | u64(mesh_key_visibility_range_dither))
	}
	if deferred {
		// The G-buffer pass writes material inputs only; the view's lighting
		// inputs (SSAO, contact shadows, rect lights, PCSS, light textures)
		// belong to the lighting pass, which runs after SSAO (Bevy's
		// deferred prepass pipeline has none of them either).
		key = MeshPipelineKey(u64(key) & ~deferred_lighting_view_bits)
	}
	// Asset identity is not layout identity: a mesh hot-reload can replace its
	// attributes while retaining the same asset key.
	layout_ref := st.layouts.insert(gm.layout)
	st.layout_refs[inst.mesh_key] = layout_ref
	mut defs_text := ''
	for d in pm.shader_defs {
		defs_text += d.str() + ','
	}
	for a in pm.vertex_attributes {
		defs_text += '@${a.id}:${a.shader_location},'
	}
	for required in pm.required_vertex_attributes {
		defs_text += '#${u64(required)},'
	}
	mut mirrored := false
	if _ := pm.raster_state {
		mirrored = inst.transform.matrix3.determinant() < 0
	}
	h := fnv1a.sum64_string('${core}|${u64(key)}|${layout_ref}|${inst.material_type}|${pm.key}|${defs_text}|${material_raster_key(pm.raster_state)}|${mirrored}|${deferred}')
	if id := st.pipelines[h] {
		return id
	}
	if st.failed[h] {
		return none
	}
	if _ := validate_material_attributes(pm, &gm.layout) {
	} else {
		log.error('mesh ${inst.mesh_key}, material ${material_properties(inst.material_type).name}: ${err}')
		st.failed[h] = true
		return none
	}
	desc := st.pipeline_descriptor(mut ctx, core, key, st.layouts.get(layout_ref), pm, mirrored,
		deferred) or {
		log.error('pipeline for material ${material_properties(inst.material_type).name}: ${err}')
		st.failed[h] = true
		return none
	}
	mut phases := render.render_phases()
	id := phases.pipeline_cache.queue_render_pipeline(desc.desc)
	st.pipelines[h] = id
	st.uniform_blocks[u32(id)] = desc.uniform_blocks
	if desc.reads_prepass {
		st.reads_prepass[u32(id)] = true
	}
	if desc.reads_ssao {
		st.reads_ssao[u32(id)] = true
	}
	if desc.samples_view_lighting {
		st.samples_view_lighting[u32(id)] = true
	}
	if desc.writes_oit {
		st.writes_oit[u32(id)] = true
	}
	if desc.samples_light_textures {
		st.samples_light_textures[u32(id)] = true
	}
	if desc.samples_transmission {
		st.samples_transmission[u32(id)] = true
	}
	if desc.samples_atmosphere {
		st.samples_atmosphere[u32(id)] = true
	}
	if desc.samples_irradiance {
		st.samples_irradiance[u32(id)] = true
	}
	if desc.samples_decals {
		st.samples_decals[u32(id)] = true
	}
	if desc.samples_area_luts {
		st.samples_area_luts[u32(id)] = true
		if st.area_light_luts == none {
			// Created here, outside any pass.
			st.area_light_luts = create_area_light_luts_texture() or {
				log.error(err.msg())
				return id
			}
		}
	}
	if m := key.tonemapping() {
		if desc.samples_lut {
			st.luts[u32(id)] = m
			if _ := st.tonemapping_lut {
			} else {
				// Created here, outside any pass.
				st.tonemapping_lut = ctx.tonemapping_luts() or {
					log.error(err.msg())
					return id
				}
			}
		}
	}
	return id
}

struct MaterialPipeline {
	desc                   render.RenderPipelineDescriptor
	uniform_blocks         u8
	samples_lut            bool
	reads_prepass          bool
	reads_ssao             bool
	samples_view_lighting  bool
	samples_area_luts      bool
	samples_light_textures bool
	samples_transmission   bool
	samples_irradiance     bool
	writes_oit             bool
	samples_decals         bool
	samples_atmosphere     bool
}

fn (st &MeshMaterialState) pipeline_descriptor(mut ctx render.RenderContext, core render.CorePipeline, key MeshPipelineKey, layout &mesh.MeshVertexBufferLayout, pm &PreparedMaterial, mirrored bool, deferred bool) !MaterialPipeline {
	props := material_properties(pm.material_type)
	// Bevy's `MaterialPipeline::specialize`: the mesh pipeline's
	// descriptor with the material's shader, defs and vertex attributes.
	base_3d := MeshPipeline{}.specialize(u64(key), layout)!
	mut base := if core == .core_2d {
		// Mesh2d is two-sided. Reuse canonical reverse-Z depth and blend
		// state, MSAA, formats, vertex ABI and tonemapping definitions.
		render.RenderPipelineDescriptor{
			...base_3d
			primitive: render.PrimitiveState{
				...base_3d.primitive
				cull_mode: none
			}
		}
	} else {
		base_3d
	}
	if raster := pm.raster_state {
		mut depth := base.depth_stencil
		if state := depth {
			depth = render.DepthStencilState{
				...state
				bias:          raster.depth_bias
				depth_compare: raster.depth_compare or { state.depth_compare }
			}
		}
		base = render.RenderPipelineDescriptor{
			...base
			primitive:     render.PrimitiveState{
				...base.primitive
				cull_mode:  raster.cull_mode
				// A mirrored transform and an inverted view each swap the
				// front faces; both together cancel out.
				front_face: if mirrored != (key & mesh_key_invert_culling != mesh_key_none) {
					.cw
				} else {
					.ccw
				}
			}
			depth_stencil: depth
		}
	}
	mut defs := base.shader_defs.clone()
	defs << pm.shader_defs
	if deferred {
		// Bevy's deferred prepass pipeline: the material's own fragment stage
		// writes the G-buffer and lighting pass id, depth-tested in the
		// G-buffer pass's own depth (reverse-Z).
		defs << shader.def_bool('DEFERRED_PREPASS', true)
		base = render.RenderPipelineDescriptor{
			...base
			depth_stencil: render.DepthStencilState{
				format:              .depth32_float
				depth_write_enabled: true
				depth_compare:       .greater_equal
			}
			multisample:   render.MultisampleState{
				count: 1
			}
			fragment:      render.FragmentState{
				targets: [render.ColorTargetState{
					format: .rgba32_uint
				}, render.ColorTargetState{
					format: .r8_uint
				}]
			}
		}
	}
	if key.has(mesh_key_oit_enabled) {
		// Bevy's OIT material pipeline: the fragments go to the lists, so
		// no blending and no depth writes.
		defs << shader.def_bool('MATERIAL_OIT_ENABLED', true)
		mut depth := base.depth_stencil
		if state := depth {
			depth = render.DepthStencilState{
				...state
				depth_write_enabled: false
			}
		}
		mut fragment := base.fragment
		if f := fragment {
			mut targets := []render.ColorTargetState{cap: f.targets.len}
			for t in f.targets {
				targets << render.ColorTargetState{
					...t
					blend: none
				}
			}
			fragment = render.FragmentState{
				...f
				targets: targets
			}
		}
		base = render.RenderPipelineDescriptor{
			...base
			depth_stencil: depth
			fragment:      fragment
		}
	}
	mut vertex := base.vertex
	if pm.vertex_attributes.len > 0 {
		// The material's `specialize` chose the vertex attributes (Bevy's
		// `descriptor.vertex.buffers` override); the mesh defs stay.
		vertex = render.VertexState{
			buffers: [layout.get_layout(pm.vertex_attributes)!]
		}
	}
	variant := st.variant_within_budget(mut ctx, props, mut defs)!
	mut ubs := u8(0)
	for ub in variant.uniform_blocks {
		ubs |= u8(1) << ub.slot
	}
	samples_lut := variant.views.any(it.slot == render.tonemapping_lut_view_slot)
	reads_prepass := variant.views.any(it.slot in prepass_view_slots)
	reads_ssao := variant.views.any(it.slot == ssao_view_slot && it.kind == .texture)
	samples_view_lighting := variant.views.any(it.slot == physical_light_view_slot)
	samples_area_luts := variant.views.any(it.slot == area_light_luts_view_slot)
	samples_light_textures := variant.views.any(it.slot == light_textures_view_slot)
	samples_transmission := variant.views.any(it.slot == view_transmission_texture_slot)
	samples_irradiance := variant.views.any(it.slot == irradiance_volume_view_slot)
	writes_oit := variant.views.any(it.slot == oit_buffer_view_slot && it.kind == .storage_buffer)
	samples_decals := variant.views.any(it.slot == clustered_decal_view_slot)
	samples_atmosphere := variant.views.any(it.slot == atmosphere_transmittance_view_slot)
	return MaterialPipeline{
		uniform_blocks:         ubs
		samples_lut:            samples_lut
		reads_prepass:          reads_prepass
		reads_ssao:             reads_ssao
		samples_view_lighting:  samples_view_lighting
		samples_area_luts:      samples_area_luts
		samples_light_textures: samples_light_textures
		samples_transmission:   samples_transmission
		samples_irradiance:     samples_irradiance
		writes_oit:             writes_oit
		samples_decals:         samples_decals
		samples_atmosphere:     samples_atmosphere
		desc:                   render.RenderPipelineDescriptor{
			...base
			label:         'material_${props.name}'
			shader_module: props.shader_module
			shader_defs:   defs
			vertex:        vertex
		}
	}
}

// PrepareMeshUniforms batches every view's phases into the mesh uniform
// buffer and uploads it once (Bevy's CPU `batch_and_prepare_*_render_phase`
// and `write_batched_instance_buffer`).
struct PrepareMeshUniforms {
	state voidptr
mut:
	main ecs.MainThread
}

fn (mut s PrepareMeshUniforms) run() ! {
	mut st := unsafe { &MeshMaterialState(s.state) }
	ctx := render.context()
	if !ctx.device.ready {
		return
	}
	if isnil(st.instance_buffer) {
		st.instance_buffer = new_mesh_uniform_buffer()
	}
	mut buf := st.instance_buffer
	buf.clear()
	gpu := st.preprocess.begin_frame(mut buf)
	for vk, vd in st.views {
		if gpu {
			st.batch_view_phases(vk, vd, mut buf, &MeshMaterialGpuBatchData{st, vd.core, buf})
		} else {
			st.batch_view_phases(vk, vd, mut buf, &MeshMaterialBatchData{st, vd.core})
		}
	}
	if gpu {
		st.preprocess.upload(mut buf)!
	}
	render.write_batched_instance_buffer(mut buf)!
	mut sm := st.skin_morph
	sm.upload()!
}

// batch_view_phases batches a view's phases into the instance buffer with
// `provider`'s instance data (mesh uniforms, or GPU work items).
fn (st &MeshMaterialState) batch_view_phases[S](vk u64, vd &ViewData, mut buf render.GpuArrayBuffer, provider &S) {
	phases := render.render_phases()
	{
		view_key := render.ViewKey(vk)
		ids := st.phase_ids(vd.core)
		if mut op := phases.binned_phase(ids.opaque).get(view_key) {
			render.batch_and_prepare_binned_render_phase(mut op, mut buf, provider)
		}
		if mut mp := phases.binned_phase(ids.mask).get(view_key) {
			render.batch_and_prepare_binned_render_phase(mut mp, mut buf, provider)
		}
		if mut tp := phases.sorted_phase(ids.transparent).get(view_key) {
			render.batch_and_prepare_sorted_render_phase(mut tp, mut buf, provider)
		}
		if vd.core == .core_3d {
			if mut tm := phases.sorted_phase(st.transmissive_id).get(view_key) {
				render.batch_and_prepare_sorted_render_phase(mut tm, mut buf, provider)
			}
		}
		if vd.deferred {
			for id in [st.opaque_deferred_id, st.mask_deferred_id] {
				if mut dp := phases.binned_phase(id).get(view_key) {
					render.batch_and_prepare_binned_render_phase(mut dp, mut buf, provider)
				}
			}
		}
	}
}

// new_mesh_uniform_buffer makes the mesh uniform buffer on the backend's
// instance path; uniform batches hold the shaders' 64 meshes.
fn new_mesh_uniform_buffer() &render.GpuArrayBuffer {
	path := render.instance_path()
	if path == .storage {
		return render.GpuArrayBuffer.with_path(mesh_uniform_size, .storage, 'mesh_uniforms')
	}
	return render.GpuArrayBuffer.with_batch_size(mesh_uniform_size, path, 64, 'mesh_uniforms')
}

fn (st &MeshMaterialState) write_uniform(main_entity ecs.Entity, mut out []u8) bool {
	return st.write_uniform_for(.core_3d, main_entity, mut out)
}

fn (st &MeshMaterialState) write_uniform_for(core render.CorePipeline, main_entity ecs.Entity, mut out []u8) bool {
	inst := st.instance(core, main_entity.to_bits()) or { return false }
	mut u := MeshUniform.new(inst.transform, inst.transform, inst.material_slot)
	if !inst.receives_shadows {
		u.flags &= ~mesh_flags_shadow_receiver_bit
	}
	if inst.transmitted_shadow_receiver {
		u.flags |= mesh_flags_transmitted_shadow_receiver_bit
	}
	u.current_skin_index = inst.skin_index
	u.morph_descriptor_index = inst.morph_index
	u.tag = inst.tag
	if r := inst.visibility_range {
		u.set_visibility_range(r)
	}
	unsafe { vmemcpy(out.data, &u, mesh_uniform_size) }
	return true
}

// write_binned_batch_data fills one mesh uniform (binned phases).
pub fn (st &MeshMaterialState) write_binned_batch_data(main_entity ecs.Entity, _ u32, mut out []u8) bool {
	return st.write_uniform(main_entity, mut out)
}

// write_sorted_batch_data fills one mesh uniform (sorted phases); items
// with the same mesh and material merge into one draw.
pub fn (st &MeshMaterialState) write_sorted_batch_data(item &render.PhaseItem, mut out []u8) ?u64 {
	return st.sorted_batch_data_for(.core_3d, item, mut out)
}

fn (st &MeshMaterialState) sorted_batch_data_for(core render.CorePipeline, item &render.PhaseItem, mut out []u8) ?u64 {
	if !st.write_uniform_for(core, item.main_entity, mut out) {
		return none
	}
	inst := st.instance(core, item.main_entity.to_bits()) or { return none }
	return fnv1a.sum64_string('${inst.mesh_key}|${inst.material_type}|${inst.material_key}|${lightmap_binding_key(inst.lightmap)}')
}

// Only CPU lookup differs per view. Both domains batch into the same buffer
// using the exact same mesh uniform ABI and material/mesh batch predicate.
struct MeshMaterialBatchData {
	state &MeshMaterialState
	core  render.CorePipeline
}

// write_binned_batch_data writes one domain's instance using the shared ABI.
pub fn (p &MeshMaterialBatchData) write_binned_batch_data(entity ecs.Entity, _ u32, mut out []u8) bool {
	return p.state.write_uniform_for(p.core, entity, mut out)
}

// write_sorted_batch_data also identifies compatible mesh/material/lightmap draws.
pub fn (p &MeshMaterialBatchData) write_sorted_batch_data(item &render.PhaseItem, mut out []u8) ?u64 {
	return p.state.sorted_batch_data_for(p.core, item, mut out)
}

// draw_view draws a view's opaque, alpha-mask and transparent phases (the
// main opaque and transparent passes of Bevy's `Core3d`), as a view hook
// inside the view's pass.
fn draw_view(st &MeshMaterialState, view &render.ExtractedView, mut ctx render.RenderContext) {
	vk := view.entity.to_bits()
	vd := st.views[vk] or { return }
	if vd.ready && view.format != vd.format {
		// The camera driver changed its target rule; pipelines would not
		// match the pass.
		log.error('view ${view.entity}: pass format ${view.format} differs from the queued ${vd.format}')
		return
	}
	if !vd.ready {
		return // not queued this frame (the device came up this frame)
	}
	mut pass := render.TrackedRenderPass{}
	mut stm := unsafe { st }
	stm.view_uniform = vd.uniform.bytes()
	stm.globals_uniform = ctx.globals.bytes()
	phases := render.render_phases()
	view_key := render.ViewKey(vk)
	ids := st.phase_ids(vd.core)
	ob := phases.binned_phase(ids.opaque)
	if p := ob.get(view_key) {
		p.render(mut pass, view_key, &ob.draw_functions) or { log.error(err.msg()) }
	}
	mb := phases.binned_phase(ids.mask)
	if p := mb.get(view_key) {
		p.render(mut pass, view_key, &mb.draw_functions) or { log.error(err.msg()) }
	}
	if vd.core == .core_3d {
		// Bevy's atmosphere `render_sky`, after the main opaque pass.
		if atmosphere_view_key(vk) != mesh_key_none {
			draw_atmosphere_sky(view, mut ctx)
			// The sky interrupted the pass: nothing is applied in it.
			pass = render.TrackedRenderPass{}
		}
		// Bevy's `main_transmissive_pass_3d`, after the opaque pass.
		st.render_transmissive_phase(view_key, mut ctx)
		pass = render.TrackedRenderPass{}
	}
	ts := phases.sorted_phase(ids.transparent)
	if p := ts.get(view_key) {
		p.render(mut pass, view_key, &ts.draw_functions) or { log.error(err.msg()) }
		if vd.core == .core_3d && p.len() > 0 && oit_active(vk) {
			// Bevy's `oit_resolve` after `main_transparent_pass_3d`.
			resolve_oit(view, mut ctx)
		}
	}
}

// draw_material draws one phase item: pipeline, material bind group and
// uniforms, mesh buffers and mesh uniforms (Bevy's `DrawMaterial`:
// `SetItemPipeline`, `SetMeshViewBindGroup`, `SetMeshBindGroup`,
// `SetMaterialBindGroup`, `DrawMesh`).
fn draw_material(mut pass render.TrackedRenderPass, view render.ViewKey, item &render.PhaseItem, user voidptr) render.DrawResult {
	mut st := unsafe { &MeshMaterialState(user) }
	vd := st.views[u64(view)] or { return .skip }
	inst := st.instance(vd.core, item.main_entity.to_bits()) or { return .skip }
	if !render.set_item_pipeline(mut pass, render.pipeline_cache(), item) {
		return .skip
	}
	if int(inst.material_slot) >= st.slots.len {
		return .skip
	}
	pm := &st.slots[int(inst.material_slot)]
	gm := render.render_assets[render.GpuMesh]().get_by_key(inst.mesh_key) or { return .skip }
	ubs := st.uniform_blocks[u32(item.pipeline)] or { u8(0) }
	if ubs & (u8(1) << shader.ub_view) != 0 {
		pass.set_uniforms(shader.ub_view, st.view_uniform)
	}
	if ubs & (u8(1) << shader.ub_view_fragment) != 0 {
		pass.set_uniforms(shader.ub_view_fragment, st.view_uniform)
	}
	if ubs & (u8(1) << shader.ub_globals) != 0 {
		pass.set_uniforms(shader.ub_globals, st.globals_uniform)
	}
	image_result := bind_material_images(pm, vd.target_image, mut pass)
	if image_result != .success {
		return image_result
	}
	if method := st.luts[u32(item.pipeline)] {
		// The tonemapping LUT of the view's method (Bevy binds it in the
		// mesh view bind group).
		if luts := st.tonemapping_lut {
			pass.set_view(render.tonemapping_lut_view_slot, luts.texture(method).view)
			pass.set_sampler(render.tonemapping_lut_sampler_slot, luts.sampler.handle)
		}
	}
	if st.reads_ssao[u32(item.pipeline)] {
		if !bind_ssao_texture(view, mut pass) {
			return .skip
		}
	}
	if st.samples_area_luts[u32(item.pipeline)] {
		// The LTC tables share the environment's linear-clamp sampler 2,
		// which the standard view binding sets.
		luts := st.area_light_luts or { return .skip }
		pass.set_view(area_light_luts_view_slot, luts.view)
	}
	if st.samples_light_textures[u32(item.pipeline)] {
		// Sampler 2 again, as for the LTC tables.
		lighting := physical_lighting_state() or { return .skip }
		textures := lighting.light_textures or { return .skip }
		pass.set_view(light_textures_view_slot, textures.view)
	}
	if st.samples_irradiance[u32(item.pipeline)] {
		// Sampler 2 again (linear clamp).
		lighting := physical_lighting_state() or { return .skip }
		atlas := lighting.irradiance_texture or { return .skip }
		pass.set_view(irradiance_volume_view_slot, atlas.view)
	}
	if st.samples_decals[u32(item.pipeline)] {
		// Sampler 2 again (linear clamp).
		lighting := physical_lighting_state() or { return .skip }
		decals := lighting.decal_texture or { return .skip }
		pass.set_view(clustered_decal_view_slot, decals.view)
	}
	if st.samples_atmosphere[u32(item.pipeline)] {
		// Sampler 2 again (linear clamp).
		if !bind_atmosphere_transmittance(view, mut pass) {
			return .skip
		}
	}
	if st.samples_transmission[u32(item.pipeline)] {
		if !st.bind_transmission_texture(view, mut pass) {
			return .skip
		}
	}
	if st.reads_prepass[u32(item.pipeline)] {
		if !bind_prepass_textures(view, mut pass) {
			return .skip
		}
	}
	if st.writes_oit[u32(item.pipeline)] {
		if !bind_oit_buffer(view, mut pass) {
			return .skip
		}
	}
	for u in pm.uniforms {
		if ubs & (u8(1) << u.binding) != 0 {
			pass.set_uniforms(u.binding, u.bytes)
		}
	}
	// Per-view resources are prepared outside the camera pass. Concrete
	// materials may bind them here without owning another draw pipeline.
	props := material_properties(pm.material_type)
	if bind_view := props.bind_view {
		result := bind_view(view, pm, mut pass)
		if result != .success {
			return result
		}
	} else if st.samples_view_lighting[u32(item.pipeline)] {
		// A custom material whose shader lights itself (`apply_pbr_lighting`)
		// gets the view's lighting inputs as StandardMaterial does.
		result := bind_standard_view(view, pm, mut pass)
		if result != .success {
			return result
		}
	}
	if bind_mesh := props.bind_mesh {
		result := bind_mesh(view, &inst, pm, mut pass)
		if result != .success {
			return result
		}
	}
	pass.set_vertex_buffer(0, gm.vertex_buffer.handle, 0)
	if ib := gm.index_buffer {
		pass.set_index_buffer(ib.handle, 0)
	}
	n := int(item.batch_len())
	if n == 0 {
		return .skip
	}
	// The first instance goes through the uniform block on every backend
	// (with the batch on the uniform path) and the draw starts at instance
	// 0: sokol rejects a base instance for pipelines without per-instance
	// vertex buffers.
	st.skin_morph.bind(mut pass, &gm)
	mut buf := st.instance_buffer
	buf.bind(mut pass, item.batch_start, item.extra_index)
	pass.draw(0, gm.element_count(), n)
	return .success
}

// prepass_view_slots are the views `pbr::prepass::utils` reads: depth,
// normals, motion vectors (Bevy's prepass textures in the mesh view group).
const prepass_view_slots = [3, 4, 5]

// bind_prepass_textures binds the camera's prepass outputs for a material
// that reads them, the zero fallback image for an output the camera did not
// request or has not drawn yet (depth 0 is the far plane in reverse-Z, so
// contact shadows find no occluder; no normal; no motion), and a nearest
// sampler at slot 0; false when no such sampler exists yet (the draw is
// skipped, as Bevy skips items whose bindings are not ready).
fn bind_prepass_textures(view render.ViewKey, mut pass render.TrackedRenderPass) bool {
	ctx := render.context()
	fallback := ctx.fallback_zero or { return false }
	mut depth := fallback.texture(.d2).view
	mut normal := depth
	mut motion := depth
	mut sampler := ?render.Sampler(none)
	if st := prepass_state() {
		sampler = st.sampler
	}
	if data := prepass_data(view) {
		if t := data.depth { depth = t.view }
		if t := data.normal { normal = t.view }
		if t := data.motion_vectors { motion = t.view }
	}
	if sampler == none {
		if lighting := physical_lighting_state() {
			sampler = lighting.sampler
		}
	}
	s := sampler or { return false }
	pass.set_view(prepass_view_slots[0], depth)
	pass.set_view(prepass_view_slots[1], normal)
	pass.set_view(prepass_view_slots[2], motion)
	pass.set_sampler(0, s.handle)
	return true
}

// render_deferred_phases draws a deferred camera's opaque and masked deferred
// items into the open G-buffer pass (Bevy's deferred prepass node); false
// when the view was not queued this frame.
pub fn render_deferred_phases(view &render.ExtractedView, mut ctx render.RenderContext) bool {
	mut st := mesh_material_state()
	vk := view.entity.to_bits()
	vd := st.views[vk] or { return false }
	if !vd.ready || !vd.deferred {
		return false
	}
	st.view_uniform = vd.uniform.bytes()
	st.globals_uniform = ctx.globals.bytes()
	mut pass := render.TrackedRenderPass{}
	phases := render.render_phases()
	view_key := render.ViewKey(vk)
	for id in [st.opaque_deferred_id, st.mask_deferred_id] {
		bp := phases.binned_phase(id)
		if p := bp.get(view_key) {
			p.render(mut pass, view_key, &bp.draw_functions) or { log.error(err.msg()) }
		}
	}
	return true
}

// Optional view inputs, dropped in this order when a GL 4.1 variant runs out
// of its sixteen image units (Bevy's WebGL2 rule, spec §3.2): the light
// textures, the LTC tables, contact shadows (which read the depth prepass),
// the view transmission texture (only the environment is refracted), then
// the atmosphere's transmittance LUT (directional lights then reach lit
// surfaces unattenuated; the sky and aerial perspective stay).
const optional_view_defs = ['LIGHT_TEXTURES', 'AREA_LIGHT_LUTS', 'CONTACT_SHADOWS',
	'VIEW_TRANSMISSION_TEXTURE', 'ATMOSPHERE']

// variant_within_budget compiles the variant; on GL 4.1 a failing variant
// drops optional view inputs until it compiles, with one warning per
// material and input. Other errors are returned as they are.
fn (st &MeshMaterialState) variant_within_budget(mut ctx render.RenderContext, props &MaterialProperties, mut defs []shader.ShaderDefVal) !&shader.ShaderVariant {
	if v := ctx.shader_variant(props.shader_module, defs) {
		return v
	} else {
		dialect := ctx.shader_dialect() or { return err }
		if dialect.has_storage() {
			return err
		}
		mut last := err
		for name in optional_view_defs {
			if !defs.any(it.name == name) {
				continue
			}
			defs = defs.filter(it.name != name)
			mut stm := unsafe { st }
			key := '${props.name}:${name}'
			if !stm.view_defs_dropped[key] {
				stm.view_defs_dropped[key] = true
				log.warn('material ${props.name}: no image unit left for ${name} on GL 4.1 (${last.msg()}); it is off for this material')
			}
			if v := ctx.shader_variant(props.shader_module, defs) {
				return v
			} else {
				last = err
			}
		}
		return last
	}
}
