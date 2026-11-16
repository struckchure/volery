module camera

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.mesh
import volery.pkg.transform

fn assert_dual_mesh_visibility_classes(mesh3d_first bool) {
	mut application := app.App.new()
	application.add_plugins(transform.TransformPlugin{})
	application.add_plugins(CameraPlugin{})
	mut world := application.world_mut()
	mut entity := ecs.Entity{}
	if mesh3d_first {
		entity = world.spawn(mesh.Mesh3d{})
		world.insert(entity, mesh.Mesh2d{}) or { panic(err) }
	} else {
		entity = world.spawn(mesh.Mesh2d{})
		world.insert(entity, mesh.Mesh3d{}) or { panic(err) }
	}
	classes := world.get[VisibilityClass](entity) or { panic('missing visibility class') }
	assert visibility_class_id[mesh.Mesh3d]() in classes.ids
	assert visibility_class_id[mesh.Mesh2d]() in classes.ids
	assert classes.ids.len == 2
	application.update()
	classes_after_update := world.get[VisibilityClass](entity) or {
		panic('visibility classes disappeared')
	}
	assert classes_after_update.ids.len == 2
}

fn test_dual_mesh_classes_survive_3d_then_2d_insertion() {
	assert_dual_mesh_visibility_classes(true)
}

fn test_dual_mesh_classes_survive_2d_then_3d_insertion() {
	assert_dual_mesh_visibility_classes(false)
}
