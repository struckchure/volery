// Ported from frozen Phase 6–7 source (azm30nebw2pf), integration slice I2.
module gizmos

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.transform

// Writable system parameter. Copies share buffers, but selection stays local.
pub struct Gizmos {
mut:
	buffer_access ecs.ResMut[GizmoFrame]
	config_access ecs.Res[GizmoConfigStore]
	frame         &GizmoFrame       = unsafe { nil }
	configs       &GizmoConfigStore = unsafe { nil }
	group         string            = default_group
	transform     math.Affine3      = math.affine3t_identity[f32]()
}

// system_param marks `Gizmos` as SystemParam; it is never called.
pub fn (_ Gizmos) system_param() {}

// init_param registers exclusive frame access and shared configuration access.
pub fn (mut g Gizmos) init_param(mut w ecs.World, mut meta ecs.SystemMeta, field ecs.FieldInfo) ! {
	g.buffer_access.init_param(mut w, mut meta, field)!
	g.config_access.init_param(mut w, mut meta, field)!
}

// fetch_param binds the drawing context to the current world's resources.
pub fn (mut g Gizmos) fetch_param(mut w ecs.World, meta &ecs.SystemMeta, field ecs.FieldInfo) ! {
	g.buffer_access.fetch_param(mut w, meta, field)!
	g.config_access.fetch_param(mut w, meta, field)!
	g.frame = g.buffer_access.get_mut()
	g.configs = g.config_access.get()
}

// Installs CPU traversal and frame clearing, not a render bridge.
pub struct GizmoPlugin {}

// build installs CPU resources, ordered retained traversal and Last-stage clearing.
pub fn (p GizmoPlugin) build(mut a app.App) {
	a.init_resource[GizmoFrame]()
	a.init_resource[GizmoConfigStore]()
	if a.world().contains_resource[asset.AssetServer]() {
		asset.init_asset[GizmoAsset](mut a)
	}
	a.add_systems(app.post_update, ecs.system(DrawRetainedGizmos{}).in_set(ecs.set(GizmoSystems.draw))
		.after(ecs.set(transform.TransformSystems.propagate))
		.after(ecs.set(camera.VisibilitySystems.calculate_bounds)))
	a.add_systems(app.last, ecs.system(ClearGizmos{}))
}

// finish initializes the asset store when AssetPlugin was added after GizmoPlugin.
pub fn (p GizmoPlugin) finish(mut a app.App) {
	if a.world().contains_resource[asset.AssetServer]() {
		asset.init_asset[GizmoAsset](mut a)
	}
}

pub enum GizmoSystems {
	draw
}

// Consumers inspect in PostUpdate or explicitly order before clearing in Last.
pub struct ClearGizmos {
mut:
	frame ecs.ResMut[GizmoFrame]
}

// run discards this frame's geometry while leaving group configuration intact.
pub fn (mut s ClearGizmos) run() ! {
	mut frame := s.frame.get_mut()
	frame.clear()
}
