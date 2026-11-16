module camera

import volery.pkg.ecs

fn test_nested_projection_defaults_and_required_camera_are_finite() {
	projection := Projection{}
	assert projection.perspective.near == f32(0.1)
	assert projection.perspective.fov > 0
	assert projection.get_clip_from_view().is_finite()
	mut world := ecs.World.new()
	entity := world.spawn(Camera3d{})
	stored := world.get[Projection](entity)?
	assert stored.perspective.near == f32(0.1)
	assert stored.perspective.fov > 0
	assert stored.get_clip_from_view().is_finite()
	cam := world.get[Camera](entity)?
	assert cam.output_mode.clear_color.kind == .none
}
