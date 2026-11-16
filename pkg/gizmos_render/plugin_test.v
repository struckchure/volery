module gizmos_render

import volery.pkg.app
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.gizmos
import volery.pkg.math
import volery.pkg.render

struct DrawTestGizmos {
mut:
	g gizmos.Gizmos
}

fn (mut s DrawTestGizmos) run() ! {
	s.g.line(math.Vec3{0, 0, 0.5}, math.Vec3{0.5, 0, 0.5}, color.srgb(1, 0, 0))
}

fn test_snapshot_preserves_frame_before_last_and_refreshes_live_config() {
	mut a := app.App.new()
	a.add_plugins(render.RenderPlugin{})
	a.add_plugins(GizmoRenderPlugin{})
	assert a.is_plugin_added[gizmos.GizmoPlugin]()
	st := &GizmoRenderState{}
	// Probe the production handoff using an observable destination.
	a.add_systems(app.post_update, ecs.system(SnapshotGizmos{ state: voidptr(st) })
		.after(ecs.set(gizmos.GizmoSystems.draw)))
	a.add_systems(app.post_update, ecs.system(DrawTestGizmos{})
		.in_set(ecs.set(gizmos.GizmoSystems.draw)))
	a.update()
	assert a.world().resource[gizmos.GizmoFrame]().groups.len == 0
	assert st.frame.len == 1
	assert st.frame[0].data.segments.len == 1
	previous := st.frame[0]
	mut configs := a.world_mut().resource_mut[gizmos.GizmoConfigStore]()
	configs.get_mut().set(gizmos.default_group, gizmos.GizmoConfig{ line_width: 9, joints: .round })
	a.update()
	assert st.frame[0].config.line_width == 9
	assert st.frame[0].config.joints == .round
	assert previous.config.line_width == 1
	assert previous.data.segments.len == 1
	configs = a.world_mut().resource_mut[gizmos.GizmoConfigStore]()
	configs.get_mut().set(gizmos.default_group, gizmos.GizmoConfig{ enabled: false })
	a.update()
	assert st.frame.len == 0
	assert st.views.len == 0 // no device/windows; CPU-only use stays valid
}
