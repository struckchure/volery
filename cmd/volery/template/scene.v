module main

import math as stdmath
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.shape
import volery.pkg.transform

// SpawnScene builds the starter scene from procedural meshes on startup.
struct SpawnScene {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s SpawnScene) run() ! {
	mut meshes := s.meshes.get_mut()
	mut materials := s.materials.get_mut()
	// Ground.
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{25, 25}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.srgb_u8(96, 128, 80)
		})})
		.insert(transform.from_xyz(0, 0, 0))
	// Posts make movement easier to see.
	post := meshes.add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{0.3, 1, 0.3}
	}))
	stone := materials.add(pbr.StandardMaterial{
		base_color: color.srgb_u8(180, 170, 160)
	})
	for i in 0 .. 8 {
		angle := f32(i) * f32(stdmath.pi) / 4
		s.commands.spawn(mesh.Mesh3d{post})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{stone})
			.insert(transform.from_xyz(f32(stdmath.cos(angle)) * 10, 1, f32(stdmath.sin(angle)) * 10))
	}
	// Player's cube.
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.cuboid(shape.Cuboid{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.srgb_u8(124, 144, 255)
		})})
		.insert(transform.from_xyz(0, 0.5, 0))
		.insert(Player{})
	// Sun.
	s.commands.spawn(light.DirectionalLight{
		illuminance:         8000
		shadow_maps_enabled: true
	})
		.insert(transform.from_xyz(4, 10, 6).looking_at(math.Vec3{}, math.vec3_y))
	// Camera.
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(0, camera_height, camera_distance).looking_at(math.Vec3{},
			math.vec3_y))
		.insert(Follow{})
}
