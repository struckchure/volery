module main

import math as stdmath
import os
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.shape
import volery.pkg.transform

// The view model: a rig parented to the camera holds both guns, the power
// cell they load, the muzzle flash and two low-poly arms. Positions in this
// file are in the rig's space (metres, -Z forward), unless they say "model":
// the Kenney blasters' own units, which `to_rig` converts.

// to_rig converts a point on a blaster model (turned to face -Z, scaled by
// `gun_scale`) to the rig's space.
fn to_rig(x f32, y f32, z f32) math.Vec3 {
	return math.Vec3{-x * gun_scale, y * gun_scale, -z * gun_scale}
}

// GunPose says where the hands and the power cell go on one gun.
struct GunPose {
	grip    math.Vec3 // bottom centre of the grip: the right hand
	support math.Vec3 // under the barrel: the left hand
	slot    math.Vec3 // centre of the power cell
	muzzle  math.Vec3
}

fn gun_pose(k int) GunPose {
	return if k == 0 {
		GunPose{
			grip:    to_rig(0, 0.03, -0.45)
			support: to_rig(0.1, 0.32, 0.42)
			slot:    to_rig(0, -0.06, 0.12)
			muzzle:  to_rig(0, 0.47, 1.25)
		}
	} else {
		GunPose{
			grip:    to_rig(0, 0.03, -0.45)
			support: to_rig(0.1, 0.14, 0.55)
			slot:    to_rig(0, -0.06, -0.08)
			muzzle:  to_rig(0, 0.45, 0.95)
		}
	}
}

// The hands and the cell were drawn for a gun scaled 0.15; they grow with it.
const hand_scale = gun_scale / 0.15
const cell_size = math.Vec3{0.032, 0.05, 0.026}.mul_scalar(hand_scale)
// Shoulders are in the camera's space, so the arms bend as the gun moves.
const right_shoulder = math.Vec3{0.34, -0.62, 0.12}
const left_shoulder = math.Vec3{-0.22, -0.62, 0.02}
const right_wrist = math.Vec3{0.022, -0.012, 0.042}
const left_wrist = math.Vec3{-0.015, -0.028, 0.038}
// hip_yaw turns the muzzle in towards the crosshair, showing the gun's left side.
const hip_yaw = f32(0.12)
// support_roll turns the left hand so its thumb shows on the gun's left side.
const support_roll = f32(-0.3)

// Arm is a hand (a pivot with the glove's boxes below it) and a forearm
// that runs from the wrist to a shoulder off screen.
struct Arm {
mut:
	hand    ecs.Entity
	forearm ecs.Entity
	wrist   math.Vec3
}

struct Viewmodel {
mut:
	rig      ecs.Entity
	right    Arm
	left     Arm
	cell     ecs.Entity
	dropped  bool
	inserted bool
	jolt     f32
	sleeve   asset.Handle[pbr.StandardMaterial]
	glove    asset.Handle[pbr.StandardMaterial]
	pad      asset.Handle[pbr.StandardMaterial]
	metal    asset.Handle[pbr.StandardMaterial]
	glow     asset.Handle[pbr.StandardMaterial]
	tube     asset.Handle[mesh.Mesh]
}

// part spawns one box of a hand or the cell, as a child of `parent`.
fn (mut g Game) part(mut w ecs.World, parent ecs.Entity, mat asset.Handle[pbr.StandardMaterial], size math.Vec3, at math.Vec3) !ecs.Entity {
	e := w.spawn(mesh.Mesh3d{g.fx.cube})
	w.insert(e, pbr.MeshMaterial3d[pbr.StandardMaterial]{mat})!
	w.insert(e, transform.from_translation(at).with_scale(size))!
	w.insert(e, ecs.ChildOf{parent})!
	return e
}

fn (mut g Game) arm(mut w ecs.World, wrist math.Vec3) !Arm {
	hand := w.spawn(transform.from_scale(math.vec3_splat(hand_scale)))
	w.insert(hand, camera.Visibility.inherited)!
	w.insert(hand, ecs.ChildOf{g.vm.rig})!
	forearm := w.spawn(mesh.Mesh3d{g.vm.tube})
	w.insert(forearm, pbr.MeshMaterial3d[pbr.StandardMaterial]{g.vm.sleeve})!
	w.insert(forearm, transform.Transform{})!
	w.insert(forearm, ecs.ChildOf{g.vm.rig})!
	return Arm{
		hand:    hand
		forearm: forearm
		wrist:   wrist
	}
}

fn spawn_viewmodel(mut w ecs.World, mut g Game, cam ecs.Entity) ! {
	mut meshes := asset.Assets[mesh.Mesh]{
		store: w.resource[asset.Assets[mesh.Mesh]]().store
	}
	mut materials := asset.Assets[pbr.StandardMaterial]{
		store: w.resource[asset.Assets[pbr.StandardMaterial]]().store
	}
	g.vm.tube = meshes.add(mesh.cylinder(shape.Cylinder{ radius: 1, half_height: 0.5 },
		mesh.CylinderMeshOptions{ resolution: 7 }))
	g.vm.sleeve = materials.add(pbr.StandardMaterial{
		base_color:           color.srgb(0.3, 0.33, 0.2)
		perceptual_roughness: 1
	})
	g.vm.glove = materials.add(pbr.StandardMaterial{
		base_color:           color.srgb(0.13, 0.12, 0.11)
		perceptual_roughness: 0.75
	})
	g.vm.pad = materials.add(pbr.StandardMaterial{
		base_color:           color.srgb(0.62, 0.52, 0.36)
		perceptual_roughness: 0.9
	})
	g.vm.metal = materials.add(pbr.StandardMaterial{
		base_color:           color.srgb(0.16, 0.17, 0.2)
		metallic:             0.6
		perceptual_roughness: 0.4
	})
	g.vm.glow = materials.add(pbr.StandardMaterial{
		base_color: color.srgb(0.3, 0.9, 1)
		emissive:   color.LinearRgba{2, 10, 14, 1}.mul_scalar(g.look.light_scale)
	})
	rig := w.spawn(transform.from_translation(g.weapons[0].hip_offset))
	w.insert(rig, camera.Visibility.inherited)!
	w.insert(rig, ecs.ChildOf{cam})!
	g.vm.rig = rig
	for k, wp in g.weapons {
		e := g.scene(mut w, wp.model, transform.Transform{}.with_rotation(math.quat_from_rotation_y(f32(stdmath.pi))).with_scale(math.vec3_splat(gun_scale)))!
		w.insert(e, ecs.ChildOf{rig})!
		w.insert(e, if k == 0 { camera.Visibility.inherited } else { camera.Visibility.hidden })!
		g.weapons[k].entity = e
	}
	// The power cell: a dark case with a glowing band.
	g.vm.cell = w.spawn(transform.from_translation(gun_pose(0).slot).with_scale(cell_size))
	w.insert(g.vm.cell, mesh.Mesh3d{g.fx.cube})!
	w.insert(g.vm.cell, pbr.MeshMaterial3d[pbr.StandardMaterial]{g.vm.metal})!
	w.insert(g.vm.cell, ecs.ChildOf{rig})!
	g.part(mut w, g.vm.cell, g.vm.glow, math.Vec3{1.08, 0.22, 1.08}, math.Vec3{0, -0.2, 0})!
	// Right hand, its pivot at the bottom centre of the grip: a fist around
	// the lower grip, knuckle pads, the thumb over the top.
	g.vm.right = g.arm(mut w, right_wrist)!
	rh := g.vm.right.hand
	g.part(mut w, rh, g.vm.glove, math.Vec3{0.084, 0.05, 0.08}, math.Vec3{0.004, 0.022, 0.004})!
	g.part(mut w, rh, g.vm.pad, math.Vec3{0.07, 0.022, 0.012}, math.Vec3{0.002, 0.026, -0.04})!
	g.part(mut w, rh, g.vm.glove, math.Vec3{0.016, 0.018, 0.058}, math.Vec3{-0.043, 0.055, -0.004})!
	g.part(mut w, rh, g.vm.glove, math.Vec3{0.05, 0.04, 0.05}, math.Vec3{0.026, -0.006, 0.04})!
	g.part(mut w, rh, g.vm.pad, math.Vec3{0.012, 0.03, 0.04}, math.Vec3{0.049, 0.024, 0.01})!
	// Left hand, its pivot on the palm's top: the palm under the barrel,
	// fingers up the right side, the thumb on the left.
	g.vm.left = g.arm(mut w, left_wrist)!
	lh := g.vm.left.hand
	g.part(mut w, lh, g.vm.glove, math.Vec3{0.074, 0.022, 0.082}, math.Vec3{0, -0.011, 0})!
	g.part(mut w, lh, g.vm.glove, math.Vec3{0.016, 0.044, 0.07}, math.Vec3{0.045, 0.01, -0.004})!
	g.part(mut w, lh, g.vm.pad, math.Vec3{0.006, 0.03, 0.06}, math.Vec3{0.054, 0.012, -0.004})!
	g.part(mut w, lh, g.vm.glove, math.Vec3{0.016, 0.03, 0.05}, math.Vec3{-0.045, 0.004, 0.01})!
	g.part(mut w, lh, g.vm.glove, math.Vec3{0.05, 0.035, 0.045}, math.Vec3{-0.012, -0.03, 0.035})!
	// Muzzle flash and its light ride on the rig too.
	g.flash = w.spawn(mesh.Mesh3d{g.fx.sphere})
	w.insert(g.flash, pbr.MeshMaterial3d[pbr.StandardMaterial]{g.fx.flash})!
	w.insert(g.flash, transform.from_translation(gun_pose(0).muzzle).with_scale(math.vec3_splat(0.04)))!
	w.insert(g.flash, ecs.ChildOf{rig})!
	w.insert(g.flash, camera.Visibility.hidden)!
	g.flash_light = w.spawn(light.PointLight{
		color:     color.srgb(1, 0.75, 0.4)
		intensity: 0
		range:     12
	})
	w.insert(g.flash_light, transform.from_xyz(0.03, 0.05, -0.6))!
	w.insert(g.flash_light, ecs.ChildOf{rig})!
}

// Key is the left hand's pose at time `u` of a reload (0 to 1).
struct Key {
	u    f32
	pos  math.Vec3
	roll f32
}

fn smooth(t f32) f32 {
	x := clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
}

// left_hand_reload is the left hand's position and roll during a reload:
// to the cell, pull it, drop it, fetch a new one from below, push it in,
// slap it home, back to the barrel.
fn left_hand_reload(p GunPose, u f32) (math.Vec3, f32) {
	grab := p.slot - math.Vec3{0, cell_size.y / 2, 0}
	out := grab - math.Vec3{0, 0.06, -0.01}
	low := grab + math.Vec3{-0.06, -0.3, 0.1}
	keys := [
		Key{0, p.support, support_roll},
		Key{0.12, grab, 0},
		Key{0.22, out, 0},
		Key{0.3, low, 0.3},
		Key{0.42, low, 0.3},
		Key{0.55, out, 0},
		Key{0.64, grab, 0},
		Key{0.7, grab - math.Vec3{0, 0.05, 0}, 0},
		Key{0.74, grab + math.Vec3{0, 0.006, 0}, 0},
		Key{0.8, grab - math.Vec3{0, 0.02, 0}, 0},
		Key{0.95, p.support, support_roll},
		Key{1, p.support, support_roll},
	]
	for k in 1 .. keys.len {
		a, b := keys[k - 1], keys[k]
		if u <= b.u {
			t := smooth((u - a.u) / (b.u - a.u))
			return a.pos.lerp(b.pos, t), a.roll + (b.roll - a.roll) * t
		}
	}
	return p.support, support_roll
}

// place_arm puts the hand at `pos` with `rot` and stretches the forearm
// from the wrist to the shoulder.
fn place_arm(mut w ecs.World, a Arm, pos math.Vec3, rot math.Quat, shoulder math.Vec3) {
	if mut t := w.get_mut[transform.Transform](a.hand) {
		mut tf := t.get_mut()
		tf.translation = pos
		tf.rotation = rot
	}
	wrist := pos + rot.mul_vec3(a.wrist.mul_scalar(hand_scale))
	d := shoulder - wrist
	len := d.length()
	if mut t := w.get_mut[transform.Transform](a.forearm) {
		mut tf := t.get_mut()
		tf.translation = wrist + d.mul_scalar(0.5)
		tf.rotation = math.quat_from_rotation_arc(math.vec3_y, d.mul_scalar(1 / len))
		tf.scale = math.Vec3{0.034 * hand_scale, len, 0.034 * hand_scale}
	}
}

// update_viewmodel poses the rig at `off` (tilted by `tilt`), the hands,
// the arms, the power cell and the muzzle flash.
fn (mut g Game) update_viewmodel(mut w ecs.World, base math.Vec3, base_tilt f32, dt f32) ! {
	wp := g.weapons[g.current]
	pose := gun_pose(g.current)
	mut off := base
	mut pitch := base_tilt
	mut roll := f32(0)
	mut yaw_ := hip_yaw * (1 - g.aim)
	mut left := pose.support
	mut left_roll := support_roll
	mut cell := pose.slot
	mut cell_shown := true
	g.vm.jolt = approach(g.vm.jolt, 0, dt * 6)
	if g.reloading > 0 {
		u := 1 - g.reloading / wp.reload
		// Turn the gun over to show the cell, then back.
		k := smooth(u / 0.12) * (1 - smooth((u - 0.86) / 0.14))
		// Roll it onto its right side and swing the muzzle left, so the
		// underside with the cell faces you.
		roll = -1.05 * k
		pitch += 0.12 * k
		yaw_ += 0.4 * k
		off = off + math.Vec3{-0.1 * k, 0.09 * k, 0.04 * k}
		left, left_roll = left_hand_reload(pose, u)
		held := left - math.Vec3{0, -cell_size.y / 2, 0}
		if u >= 0.12 && u < 0.24 {
			cell = held
		} else if u >= 0.24 && u < 0.36 {
			cell_shown = false
			if !g.vm.dropped {
				g.vm.dropped = true
				g.drop_cell(mut w, off, rig_rotation(yaw_, pitch, roll), held)!
			}
		} else if u >= 0.36 && u < 0.64 {
			cell = held
		}
		if u >= 0.73 && !g.vm.inserted {
			g.vm.inserted = true
			g.vm.jolt = 1
			g.play(mut w, 'weapon_change', 0.5)
		}
	} else {
		g.vm.dropped = false
		g.vm.inserted = false
	}
	pitch += g.vm.jolt * 0.06
	off = off + math.Vec3{0, g.vm.jolt * 0.008, 0}
	rig_rot := rig_rotation(yaw_, pitch, roll)
	if mut t := w.get_mut[transform.Transform](g.vm.rig) {
		mut tf := t.get_mut()
		tf.translation = off
		tf.rotation = rig_rot
	}
	inv := rig_rot.inverse()
	place_arm(mut w, g.vm.right, pose.grip, math.quat_from_rotation_x(-0.12), inv.mul_vec3(right_shoulder - off))
	place_arm(mut w, g.vm.left, left, math.quat_from_rotation_z(left_roll), inv.mul_vec3(left_shoulder - off))
	if mut t := w.get_mut[transform.Transform](g.vm.cell) {
		mut tf := t.get_mut()
		tf.translation = cell
		tf.scale = if cell_shown { cell_size } else { math.vec3_splat(0.0001) }
	}
	g.flash_t -= dt
	on := g.flash_t > 0
	if mut t := w.get_mut[transform.Transform](g.flash) {
		mut tf := t.get_mut()
		tf.translation = pose.muzzle
		tf.scale = math.vec3_splat(if on { rf(0.03, 0.055) } else { f32(0.01) })
	}
	w.insert(g.flash, if on { camera.Visibility.inherited } else { camera.Visibility.hidden })!
	if mut l := w.get_mut[light.PointLight](g.flash_light) {
		want := if on { 60000 * g.look.light_scale } else { f32(0) }
		if l.get().intensity != want {
			l.get_mut().intensity = want
		}
	}
}

fn rig_rotation(yaw f32, pitch f32, roll f32) math.Quat {
	return math.quat_from_rotation_y(yaw).mul_quat(math.quat_from_rotation_x(pitch)).mul_quat(math.quat_from_rotation_z(roll))
}

// drop_cell throws the spent cell out into the world, where it falls.
fn (mut g Game) drop_cell(mut w ecs.World, off math.Vec3, rig math.Quat, at math.Vec3) ! {
	cam := g.player.rotation()
	p := g.player.eye() + cam.mul_vec3(off + rig.mul_vec3(at))
	v := cam.mul_vec3(math.Vec3{-0.4, -1.2, -0.3})
	g.particle(mut w, p, v, cell_size, g.vm.metal, 6, true, false)!
}

// Viewmodel test (FPS_VIEWTEST=1): no zombies; stand still, reload each gun
// and save screenshots of the hip pose, the sights and the reload's phases.
const viewtest_shots = [
	ViewShot{0.8, 'hip', 0, false, false},
	ViewShot{1.6, 'aim', 0, true, false},
	ViewShot{2.6, 'reload-10', 0, false, true},
	ViewShot{2.9, 'reload-25', 0, false, false},
	ViewShot{3.2, 'reload-40', 0, false, false},
	ViewShot{3.6, 'reload-58', 0, false, false},
	ViewShot{3.9, 'reload-72', 0, false, false},
	ViewShot{4.1, 'reload-80', 0, false, false},
	ViewShot{5.6, 'blaster-hip', 1, false, false},
	ViewShot{6.4, 'blaster-aim', 1, true, false},
	ViewShot{7.4, 'blaster-reload-30', 1, false, true},
]!

struct ViewShot {
	t      f32
	name   string
	weapon int
	aim    bool
	reload bool
}

fn (mut g Game) viewtest_controls() Controls {
	mut c := Controls{}
	g.player.pitch = -0.05
	g.break_t = 1e9
	for s in viewtest_shots {
		if g.time < s.t {
			c.weapon = s.weapon
			c.aim = s.aim
			if s.reload {
				// Start the reload so this shot lands 10% (or 30%) in.
				wp := g.weapons[s.weapon]
				lead := wp.reload * if s.name.ends_with('30') { f32(0.3) } else { f32(0.1) }
				if g.time >= s.t - lead && g.reloading <= 0 {
					g.weapons[s.weapon].ammo = 0
					c.reload = true
				}
			}
			break
		}
	}
	if g.reloading > 0 {
		c.weapon = -1
	}
	return c
}

fn (mut g Game) viewtest_capture(mut w ecs.World) {
	if g.shot_index < viewtest_shots.len && g.time >= viewtest_shots[g.shot_index].t {
		os.mkdir_all('build') or {}
		w.spawn(render.Screenshot{
			path: 'build/fps-view-${viewtest_shots[g.shot_index].name}.png'
		})
		g.shot_index++
	}
	if g.shot_index == viewtest_shots.len && g.time > viewtest_shots[viewtest_shots.len - 1].t + 0.5 {
		w.write_message(app.AppExit.success())
		g.shot_index++
	}
}
