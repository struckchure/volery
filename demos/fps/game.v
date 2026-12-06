module main

import math as stdmath
import os
import time
import volery.pkg.animation
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.audio
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.gltf_scene
import volery.pkg.input
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

const hip_fov = f32(stdmath.pi / 180 * 75)
const aim_fov = f32(stdmath.pi / 180 * 50)
const eye_height = f32(1.65)
const gun_scale = f32(0.22)
const player_radius = f32(0.35)
const gravity = f32(-18)

// The zombie model is about 7.4 units tall and faces +Z.
const zombie_scale = f32(0.245)
const zombie_radius = f32(0.4)

// Clip order in zombie.glb.
const clip_attack = 0
const clip_idle = 3
const clip_run = 4
const clip_walk = 5
const zombie_clips = 6

enum Phase {
	playing
	dead
}

struct Player {
mut:
	pos       math.Vec3
	vel_y     f32
	yaw       f32
	pitch     f32
	on_ground bool = true
	health    f32  = 100
	bob       f32
	moving    f32
}

fn (p &Player) eye() math.Vec3 {
	return p.pos + math.Vec3{0, eye_height, 0}
}

fn (p &Player) rotation() math.Quat {
	return math.quat_from_rotation_y(p.yaw).mul_quat(math.quat_from_rotation_x(p.pitch))
}

fn (p &Player) forward() math.Vec3 {
	return p.rotation().mul_vec3(math.Vec3{0, 0, -1})
}

// Weapon is one of the two guns.
struct Weapon {
	name       string
	model      string
	sound      string
	automatic  bool
	interval   f32
	damage     f32
	magazine   int
	spread     f32
	reload     f32
	kick       f32
	hip_offset math.Vec3
	ads_offset math.Vec3
mut:
	entity  ecs.Entity
	ammo    int
	reserve int
}

fn default_weapons() []Weapon {
	return [
		Weapon{
			name:       'REPEATER'
			model:      'models/fps/blaster-repeater.glb'
			sound:      'sounds/blaster_repeater.ogg'
			automatic:  true
			interval:   0.1
			damage:     34
			magazine:   30
			spread:     0.014
			reload:     2.2
			kick:       0.012
			hip_offset: math.Vec3{0.21, -0.25, -0.58}
			ads_offset: math.Vec3{0.05, -0.235, -0.5}
			ammo:       30
			reserve:    150
		},
		Weapon{
			name:       'BLASTER'
			model:      'models/fps/blaster.glb'
			sound:      'sounds/blaster.ogg'
			automatic:  false
			interval:   0.25
			damage:     90
			magazine:   8
			spread:     0.004
			reload:     1.9
			kick:       0.03
			hip_offset: math.Vec3{0.21, -0.25, -0.56}
			ads_offset: math.Vec3{0.05, -0.23, -0.48}
			ammo:       8
			reserve:    48
		},
	]
}

enum ZState {
	walking
	attacking
	dying
	dead
}

struct Zombie {
mut:
	root      ecs.Entity
	player    ?ecs.Entity
	pos       math.Vec3
	heading   f32
	health    f32
	speed     f32
	runner    bool
	state     ZState
	timer     f32
	clip      int = -1
	fall      f32
	flinch    f32
	hit_dealt bool
}

// Particle is a short-lived cube: blood, dust, a spent casing, a bullet hole.
struct Particle {
mut:
	e       ecs.Entity
	pos     math.Vec3
	vel     math.Vec3
	size    math.Vec3
	spin    f32
	angle   f32
	life    f32
	ttl     f32
	gravity bool
	shrink  bool
}

struct Fx {
mut:
	cube   asset.Handle[mesh.Mesh]
	sphere asset.Handle[mesh.Mesh]
	blood  asset.Handle[pbr.StandardMaterial]
	goo    asset.Handle[pbr.StandardMaterial]
	dust   asset.Handle[pbr.StandardMaterial]
	brass  asset.Handle[pbr.StandardMaterial]
	flash  asset.Handle[pbr.StandardMaterial]
}

// Game is the whole game state: one resource, read and written by the
// game's systems through the world.
struct Game {
mut:
	autopilot     bool
	viewtest      bool
	phase         Phase
	time          f32
	player        Player
	weapons       []Weapon
	current       int
	fire_cd       f32
	reloading     f32
	switching     f32
	aim           f32
	recoil        f32
	punch         f32
	flash_t       f32
	flash         ecs.Entity
	flash_light   ecs.Entity
	camera        ecs.Entity
	grabbed       bool
	zombies       []Zombie
	particles     []Particle
	colliders     []Box
	nav           Nav
	nav_timer     f32
	wave          int
	to_spawn      int
	spawn_cd      f32
	break_t       f32
	kills         int
	score         int
	shots         int
	hits          int
	hit_marker    f32
	hurt          f32
	banner        string
	banner_t      f32
	models        map[string]asset.Handle[gltf_scene.GltfSceneAsset]
	zombie_scene  asset.Handle[gltf_scene.GltfSceneAsset]
	graph         asset.Handle[animation.AnimationGraph]
	clips         []animation.AnimationNodeIndex
	sounds        map[string]asset.Handle[audio.AudioSource]
	fx            Fx
	vm            Viewmodel
	shot_index    int
	ambience_on   bool
	paused        bool
	fire_armed    bool
	zombie_ready  bool
	autopilot_aim f32
	quality       Quality
	fx_on         Effects
	look          Look
	decals        Decals
	medium        asset.StrongHandle[light.ScatteringMedium]
	dof_on        bool
	// Wall-clock frame times in milliseconds, kept by the autopilot.
	frame_ms   []f64
	last_frame time.Time
	// touch is the touch controls' state (touch.v).
	touch TouchState
	// lifecycle reads `window.AppLifecycle`: the game pauses when the app
	// goes to the background or the web page is hidden.
	lifecycle ecs.MessageCursor
	// lock_seen: the browser has granted the pointer lock (web.v).
	lock_seen bool
}

fn Game.new(autopilot bool) Game {
	quality := quality_from_env()
	effects := effects_for(quality)
	return Game{
		quality:   quality
		fx_on:     effects
		look:      look_for(effects)
		autopilot: autopilot
		viewtest:  os.getenv('FPS_VIEWTEST') == '1'
		weapons:   default_weapons()
		break_t:   if autopilot { f32(1) } else { f32(3) }
		// Phones and tablets start with the touch controls on.
		touch:     TouchState{
			active: $if ios || android { !autopilot } $else { false }
		}
	}
}

// Controls is one frame of player intent, from the devices or the autopilot.
struct Controls {
mut:
	move    math.Vec2
	look    math.Vec2
	sprint  bool
	jump    bool
	fire    bool
	trigger bool
	aim     bool
	reload  bool
	weapon  int = -1
	restart bool
}

fn (mut g Game) load_sounds(w &ecs.World) {
	server := w.resource[asset.AssetServer]()
	for name in ['blaster', 'blaster_repeater', 'enemy_hurt', 'enemy_destroy', 'enemy_attack',
		'weapon_change', 'ambience'] {
		g.sounds[name] = server.load[audio.AudioSource]('sounds/${name}.ogg')
	}
}

fn (g &Game) play(mut w ecs.World, name string, volume f32) {
	if os.getenv('FPS_MUTE') == '1' {
		return
	}
	h := g.sounds[name] or { return }
	e := w.spawn(audio.AudioPlayer.new(h))
	w.insert(e, audio.PlaybackSettings{
		mode:   if name == 'ambience' {
			audio.PlaybackMode.loop
		} else {
			audio.PlaybackMode.despawn
		}
		volume: audio.Volume.linear(volume)
		speed:  if name == 'enemy_hurt' { 0.8 + f32(rnd(40)) / 100 } else { f32(1) }
	}) or {}
}

// GameLoop runs a frame of the game: input, the player, the guns, the
// zombies, the waves and the effects.
struct GameLoop {
mut:
	world ecs.WorldAccess
}

fn (mut s GameLoop) run() ! {
	mut w := s.world.get_mut()
	mut g := w.resource_ptr[Game]()
	dt := f32(stdmath.min(w.resource[vtime.Time[vtime.Empty]]().delta_secs(), 0.05))
	g.time += dt
	// Start the ambience once; restarting a round keeps the loop already playing.
	if !g.ambience_on && g.time > 0.5 && g.sounds.len > 0 {
		g.ambience_on = true
		g.play(mut w, 'ambience', 0.35)
		if !g.autopilot && !g.viewtest {
			g.banner = if g.touch.active { 'TAP TO PLAY' } else { 'CLICK TO PLAY' }
			g.banner_t = 4
		}
	}
	g.follow_lifecycle(mut w)
	c := if g.viewtest {
		g.viewtest_controls()
	} else if g.autopilot {
		g.autopilot_controls(dt)
	} else {
		g.device_controls(mut w)
	}
	g.update_touch_hud(mut w)!
	attach_zombie_players(mut w, mut g)!
	// The HUD says PAUSED while the mouse is free, so the world stands still.
	paused := !g.grabbed && !g.autopilot && !g.viewtest
	g.set_paused(mut w, paused)
	if paused {
		if g.phase != .playing && c.restart {
			g.restart(mut w)
		}
		g.update_view(mut w, 0)!
		g.banner_t -= dt
		return
	}
	if g.phase == .playing {
		g.update_player(c, dt)
		g.update_weapons(mut w, c, dt)!
		g.update_waves(mut w, dt)!
		g.nav_timer -= dt
		if g.nav_timer <= 0 {
			g.flood()
			g.nav_timer = 0.25
		}
	} else if c.restart {
		g.restart(mut w)
	} else {
		// Slump to the ground.
		g.player.pitch = g.player.pitch * 0.95 + 0.4 * 0.05
		g.player.pos.y = g.player.pos.y * 0.9 - 1.2 * 0.1
	}
	g.update_zombies(mut w, dt)!
	g.update_particles(mut w, dt)
	g.update_view(mut w, dt)!
	g.update_aim_focus(mut w)!
	g.hit_marker = f32(stdmath.max(0, g.hit_marker - dt))
	g.hurt = f32(stdmath.max(0, g.hurt - dt * 1.5))
	g.banner_t -= dt
	if g.viewtest {
		g.viewtest_capture(mut w)
	} else if g.autopilot {
		g.record_frame_time()
		g.autopilot_capture(mut w)
	}
}

// follow_lifecycle pauses the game when the app is suspended (iOS and
// Android in the background, a hidden web page): it lets the mouse go, or
// waits for a tap, as after Esc.
fn (mut g Game) follow_lifecycle(mut w ecs.World) {
	messages := w.resource[ecs.Messages[window.AppLifecycle]]()
	for l in g.lifecycle.read(messages) {
		if l in [.will_suspend, .suspended] && g.grabbed {
			if g.touch.active {
				g.grabbed = false
			} else {
				g.set_grab(mut w, false)
			}
		}
	}
}

fn (mut g Game) device_controls(mut w ecs.World) Controls {
	if c := g.touch_controls(mut w) {
		return c
	}
	keys := w.resource[input.ButtonInput[input.KeyCode]]()
	buttons := w.resource[input.ButtonInput[input.MouseButton]]()
	motion := w.resource[input.AccumulatedMouseMotion]()
	mut c := Controls{}
	if !g.grabbed {
		if buttons.just_pressed(.left) {
			g.set_grab(mut w, true)
			// The click that grabs the mouse is not a shot.
			g.fire_armed = false
		}
		c.restart = keys.just_pressed(.enter)
		return c
	}
	if keys.just_pressed(.escape) || g.pointer_lock_lost() {
		g.set_grab(mut w, false)
		return c
	}
	c.move = math.Vec2{axis(keys.pressed(.key_d), keys.pressed(.key_a)), axis(keys.pressed(.key_w),
		keys.pressed(.key_s))}
	c.look = motion.delta
	c.sprint = keys.pressed(.shift_left)
	c.jump = keys.just_pressed(.space)
	if !buttons.pressed(.left) {
		g.fire_armed = true
	}
	c.fire = g.fire_armed && buttons.pressed(.left)
	c.trigger = g.fire_armed && buttons.just_pressed(.left)
	c.aim = buttons.pressed(.right)
	c.reload = keys.just_pressed(.key_r)
	c.restart = keys.just_pressed(.enter)
	if keys.just_pressed(.digit1) {
		c.weapon = 0
	} else if keys.just_pressed(.digit2) {
		c.weapon = 1
	}
	return c
}

fn axis(pos bool, neg bool) f32 {
	return (if pos { f32(1) } else { f32(0) }) - if neg { f32(1) } else { f32(0) }
}

fn (mut g Game) set_grab(mut w ecs.World, grab bool) {
	for item in w.entities_with[window.PrimaryWindow]() {
		w.insert(item.entity, window.CursorOptions{
			visible:   !grab
			grab_mode: if grab { window.CursorGrabMode.locked } else { window.CursorGrabMode.@none }
		}) or {}
	}
	g.grabbed = grab
	if !grab {
		g.lock_seen = false
	}
	if grab && g.banner == 'CLICK TO PLAY' {
		g.banner_t = 0
	}
}

fn (mut g Game) update_player(c Controls, dt f32) {
	mut p := &g.player
	sens := if g.aim > 0.5 { f32(0.0012) } else { f32(0.0022) }
	p.yaw -= c.look.x * sens
	p.pitch = clamp(p.pitch - c.look.y * sens, -1.45, 1.45)
	// Recoil climbs the view; it settles back by itself.
	p.pitch = clamp(p.pitch + g.recoil * dt * 14, -1.45, 1.45)
	g.recoil *= f32(stdmath.max(0, 1 - dt * 12))
	speed := if c.sprint && c.move.y > 0 && g.aim < 0.5 { f32(7.5) } else { f32(4.5) } * (1 - g.aim * 0.4)
	fwd := math.Vec3{-f32(stdmath.sin(p.yaw)), 0, -f32(stdmath.cos(p.yaw))}
	right := math.Vec3{-fwd.z, 0, fwd.x}
	mut wish := fwd.mul_scalar(c.move.y) + right.mul_scalar(c.move.x)
	if wish.length() > 1 {
		wish = wish.normalize()
	}
	mut pos := p.pos + wish.mul_scalar(speed * dt)
	if c.jump && p.on_ground {
		p.vel_y = 6.2
		p.on_ground = false
	}
	p.vel_y += gravity * dt
	pos.y += p.vel_y * dt
	// Stand on boxes that are low enough to land on (the cover walls).
	mut floor := f32(0)
	for b in g.colliders {
		if b.contains_xz(pos, player_radius * 0.5) && b.max.y <= p.pos.y + 0.05 && b.max.y > floor {
			floor = b.max.y
		}
	}
	if pos.y <= floor {
		pos.y = floor
		p.vel_y = 0
		p.on_ground = true
	}
	for b in g.colliders {
		pos = b.push_out(pos, player_radius, pos.y)
	}
	lim := half_extent - 1
	pos.x = clamp(pos.x, -lim, lim)
	pos.z = clamp(pos.z, -lim, lim)
	moved := (pos - p.pos).with_y(0).length() / f32(stdmath.max(dt, 0.0001))
	p.moving = p.moving * 0.85 + f32(stdmath.min(moved / 7.5, 1)) * 0.15
	if p.on_ground {
		p.bob += moved * dt * 1.6
	}
	p.pos = pos
}

fn clamp(v f32, lo f32, hi f32) f32 {
	return if v < lo {
		lo
	} else if v > hi {
		hi
	} else {
		v
	}
}

fn (mut g Game) update_weapons(mut w ecs.World, c Controls, dt f32) ! {
	g.fire_cd -= dt
	g.aim = approach(g.aim, if c.aim && g.reloading <= 0 { f32(1) } else { f32(0) }, dt * 7)
	if g.switching > 0 {
		g.switching -= dt
		return
	}
	if c.weapon >= 0 && c.weapon != g.current {
		w.insert(g.weapons[g.current].entity, camera.Visibility.hidden)!
		g.current = c.weapon
		w.insert(g.weapons[g.current].entity, camera.Visibility.inherited)!
		g.reloading = 0
		g.switching = 0.35
		g.play(mut w, 'weapon_change', 0.6)
		return
	}
	mut wp := &g.weapons[g.current]
	if g.reloading > 0 {
		g.reloading -= dt
		if g.reloading <= 0 {
			n := imin(wp.magazine - wp.ammo, wp.reserve)
			wp.ammo += n
			wp.reserve -= n
		}
		return
	}
	if (c.reload && wp.ammo < wp.magazine && wp.reserve > 0)
		|| (wp.ammo == 0 && wp.reserve > 0 && (c.trigger || g.autopilot)) {
		g.reloading = wp.reload
		g.play(mut w, 'weapon_change', 0.7)
		return
	}
	pulled := if wp.automatic { c.fire } else { c.trigger }
	if !pulled || g.fire_cd > 0 || wp.ammo <= 0 {
		return
	}
	g.fire_cd = wp.interval
	wp.ammo--
	g.shots++
	g.recoil += wp.kick
	g.player.yaw += f32(rnd(100) - 50) / 50 * wp.kick * 0.25
	g.punch = 1
	g.flash_t = 0.05
	g.play(mut w, if wp.automatic { 'blaster_repeater' } else { 'blaster' }, 0.55)
	g.fire(mut w, wp.damage, wp.spread * (1 - g.aim * 0.8) * (1 + g.player.moving))!
	g.eject_casing(mut w)!
}

fn imin(a int, b int) int {
	return if a < b { a } else { b }
}

fn approach(v f32, target f32, step f32) f32 {
	return if v < target {
		f32(stdmath.min(target, v + step))
	} else {
		f32(stdmath.max(target, v - step))
	}
}

// fire casts a ray from the eye and applies the hit.
fn (mut g Game) fire(mut w ecs.World, damage f32, spread f32) ! {
	o := g.player.eye()
	rot := g.player.rotation()
	d := rot.mul_vec3(math.Vec3{rf(-spread, spread), rf(-spread, spread), -1}).normalize()
	mut best := f32(200)
	mut kind := 0 // 0 nothing, 1 world, 2 zombie
	mut target := -1
	mut head := false
	mut normal := math.vec3_y
	if d.y < 0 {
		best = -o.y / d.y
		kind = 1
	}
	for b in g.colliders {
		if t := b.ray(o, d) {
			if t < best {
				best, kind = t, 1
				normal = b.normal_at(o + d.mul_scalar(t))
			}
		}
	}
	for k, z in g.zombies {
		if z.state != .walking && z.state != .attacking {
			continue
		}
		// A body capsule and a head sphere.
		if t := ray_capsule(o, d, z.pos + math.Vec3{0, 0.3, 0}, z.pos + math.Vec3{0, 1.35, 0},
			0.33)
		{
			if t < best {
				best, kind, target, head = t, 2, k, false
			}
		}
		if t := ray_sphere(o, d, z.pos + math.Vec3{0, 1.6, 0} + z.facing().mul_scalar(0.12),
			0.22)
		{
			if t < best {
				best, kind, target, head = t, 2, k, true
			}
		}
	}
	p := o + d.mul_scalar(best)
	if kind == 1 {
		g.burst(mut w, p, d.mul_scalar(-1), g.fx.dust, 6, 2.5)!
		if g.fx_on.decals {
			g.spawn_decal(mut w, false, p, normal, rf(0.12, 0.16))!
		} else {
			g.particle(mut w, p - d.mul_scalar(0.02), math.Vec3{}, math.vec3_splat(0.07), g.fx.goo,
				8, false, false)!
		}
	} else if kind == 2 {
		mut z := &g.zombies[target]
		dmg := if head { damage * 2.5 } else { damage }
		z.health -= dmg
		z.flinch = 0.25
		g.hits++
		g.hit_marker = if head { f32(0.3) } else { f32(0.18) }
		g.burst(mut w, p, d.mul_scalar(-1) + math.Vec3{0, 0.6, 0}, g.fx.blood, if head {
			14
		} else {
			8
		}, 3.5)!
		// Blood on the ground behind the zombie.
		splat := z.pos + d.with_y(0).normalize_or_zero().mul_scalar(rf(0.3, 1.1)) +
			math.Vec3{rf(-0.3, 0.3), 0, rf(-0.3, 0.3)}
		g.spawn_decal(mut w, true, splat, math.vec3_y, rf(0.9, 1.5) * if head {
			f32(1.3)
		} else {
			f32(1)
		})!
		if z.health <= 0 {
			z.state = .dying
			z.timer = 0
			g.kills++
			g.score += if head { 150 } else { 100 }
			g.play(mut w, 'enemy_destroy', 0.6)
			if pe := z.player {
				if mut pl := w.get_mut[animation.AnimationPlayer](pe) {
					pl.get_mut().pause_all()
				}
			}
		} else {
			g.score += 10
			g.play(mut w, 'enemy_hurt', 0.5)
		}
	}
}

fn ray_sphere(o math.Vec3, d math.Vec3, c math.Vec3, r f32) ?f32 {
	oc := o - c
	b := oc.dot(d)
	cc := oc.dot(oc) - r * r
	h := b * b - cc
	if h < 0 {
		return none
	}
	t := -b - f32(stdmath.sqrt(h))
	return if t > 0 { t } else { none }
}

// ray_capsule intersects the ray with the capsule from a to b.
fn ray_capsule(o math.Vec3, d math.Vec3, a math.Vec3, b math.Vec3, r f32) ?f32 {
	ba := b - a
	oa := o - a
	baba := ba.dot(ba)
	bard := ba.dot(d)
	baoa := ba.dot(oa)
	rdoa := d.dot(oa)
	oaoa := oa.dot(oa)
	qa := baba - bard * bard
	qb := baba * rdoa - baoa * bard
	qc := baba * oaoa - baoa * baoa - r * r * baba
	h := qb * qb - qa * qc
	if h >= 0 && qa > 1e-6 {
		t := (-qb - f32(stdmath.sqrt(h))) / qa
		y := baoa + t * bard
		if y > 0 && y < baba && t > 0 {
			return t
		}
	}
	mut best := ?f32(none)
	for c in [a, b] {
		if t := ray_sphere(o, d, c, r) {
			if bt := best {
				if t < bt {
					best = t
				}
			} else {
				best = t
			}
		}
	}
	return best
}

fn (mut g Game) eject_casing(mut w ecs.World) ! {
	rot := g.player.rotation()
	wp := g.weapons[g.current]
	off := wp.hip_offset.lerp(wp.ads_offset, g.aim) + math.Vec3{0.05, 0.08, -0.1}
	p := g.player.eye() + rot.mul_vec3(off)
	v := rot.mul_vec3(math.Vec3{rf(1.5, 2.5), rf(2, 3), rf(-0.3, 0.3)})
	g.particle(mut w, p, v, math.Vec3{0.025, 0.025, 0.07}, g.fx.brass, 2.5, true, false)!
}

fn (mut g Game) burst(mut w ecs.World, p math.Vec3, n math.Vec3, mat asset.Handle[pbr.StandardMaterial], count int, speed f32) ! {
	for _ in 0 .. count {
		v := (n.normalize_or_zero() + math.Vec3{rf(-1, 1), rf(-0.5, 1), rf(-1, 1)}).mul_scalar(speed * rf(0.3,
			1))
		s := rf(0.03, 0.08)
		g.particle(mut w, p, v, math.vec3_splat(s), mat, rf(0.4, 0.9), true, true)!
	}
}

fn (mut g Game) particle(mut w ecs.World, p math.Vec3, v math.Vec3, size math.Vec3, mat asset.Handle[pbr.StandardMaterial], ttl f32, grav bool, shrink bool) ! {
	if g.particles.len > 400 {
		despawn_one(mut w, g.particles[0].e)
		g.particles.delete(0)
	}
	e := w.spawn(mesh.Mesh3d{g.fx.cube})
	w.insert(e, pbr.MeshMaterial3d[pbr.StandardMaterial]{mat})!
	w.insert(e, transform.from_translation(p).with_scale(size))!
	g.particles << Particle{
		e:       e
		pos:     p
		vel:     v
		size:    size
		spin:    rf(-12, 12)
		ttl:     ttl
		gravity: grav
		shrink:  shrink
	}
}

fn (mut g Game) update_particles(mut w ecs.World, dt f32) {
	mut keep := []Particle{cap: g.particles.len}
	for mut p in g.particles {
		p.life += dt
		if p.life >= p.ttl {
			despawn_one(mut w, p.e)
			continue
		}
		if p.gravity {
			p.vel.y += gravity * 0.7 * dt
			p.pos = p.pos + p.vel.mul_scalar(dt)
			p.angle += p.spin * dt
			if p.pos.y < p.size.y * 0.5 {
				p.pos.y = p.size.y * 0.5
				p.vel = math.Vec3{p.vel.x * 0.4, -p.vel.y * 0.3, p.vel.z * 0.4}
				p.spin *= 0.5
			}
		}
		k := if p.shrink { 1 - p.life / p.ttl } else { f32(1) }
		if mut t := w.get_mut[transform.Transform](p.e) {
			mut tf := t.get_mut()
			tf.translation = p.pos
			tf.rotation = math.quat_from_rotation_y(p.angle).mul_quat(math.quat_from_rotation_x(p.angle * 0.7))
			tf.scale = p.size.mul_scalar(k)
		}
		keep << p
	}
	g.particles = keep
}

// update_view places the camera and the gun in the player's hands.
fn (mut g Game) update_view(mut w ecs.World, dt f32) ! {
	p := g.player
	g.punch = approach(g.punch, 0, dt * 9)
	bob := f32(stdmath.sin(p.bob)) * p.moving * (1 - g.aim * 0.8)
	if mut t := w.get_mut[transform.Transform](g.camera) {
		mut tf := t.get_mut()
		tf.translation = p.eye() + math.Vec3{0, f32(stdmath.abs(bob)) * 0.06, 0}
		tf.rotation = math.quat_from_rotation_y(p.yaw).mul_quat(math.quat_from_rotation_x(p.pitch +
			g.punch * 0.012))
	}
	if mut pr := w.get_mut[camera.Projection](g.camera) {
		fov := hip_fov + (aim_fov - hip_fov) * g.aim
		if stdmath.abs(pr.get().perspective.fov - fov) > 0.0001 {
			pr.get_mut().perspective.fov = fov
		}
	}
	wp := g.weapons[g.current]
	mut off := wp.hip_offset.lerp(wp.ads_offset, g.aim)
	off = off + math.Vec3{bob * 0.012, -f32(stdmath.abs(bob)) * 0.01, g.punch * 0.035}
	tilt := g.punch * 0.12
	if g.switching > 0 {
		off = off + math.Vec3{0, -0.35 * g.switching, 0}
	}
	if g.phase == .dead {
		off = off + math.Vec3{0, -0.5, 0}
	}
	g.update_viewmodel(mut w, off, tilt, dt)!
}

// update_waves starts waves and spawns their zombies.
fn (mut g Game) update_waves(mut w ecs.World, dt f32) ! {
	alive := g.zombies.filter(it.state == .walking || it.state == .attacking).len
	if g.to_spawn == 0 && alive == 0 {
		if g.break_t <= 0 {
			g.break_t = 4
			if g.wave > 0 {
				g.banner = 'WAVE ${g.wave} CLEARED'
				g.banner_t = 2.5
				for mut wp in g.weapons {
					wp.reserve += wp.magazine * 2
				}
			}
		}
		g.break_t -= dt
		if g.break_t <= 0 {
			g.wave++
			g.to_spawn = 4 + g.wave * 3
			g.banner = 'WAVE ${g.wave}'
			g.banner_t = 2.5
			g.player.health = f32(stdmath.min(100, g.player.health + 25))
		}
		return
	}
	g.spawn_cd -= dt
	if g.to_spawn > 0 && g.spawn_cd <= 0 && alive < 14 {
		g.spawn_cd = f32(stdmath.max(0.4, 1.6 - f32(g.wave) * 0.15))
		g.to_spawn--
		g.spawn_zombie(mut w)!
	}
}

fn (mut g Game) spawn_zombie(mut w ecs.World) ! {
	if !g.zombie_ready {
		g.zombie_ready = true
		server := w.resource[asset.AssetServer]()
		g.zombie_scene = server.load[gltf_scene.GltfSceneAsset]('models/zombie/zombie.glb')
		mut clips := []asset.Handle[animation.AnimationClip]{}
		for k in 0 .. zombie_clips {
			clips << server.load[animation.AnimationClip]('models/zombie/zombie.glb#Animation${k}')
		}
		graph, nodes := animation.animation_graph_from_clips(clips)
		mut graphs := asset.Assets[animation.AnimationGraph]{
			store: w.resource[asset.Assets[animation.AnimationGraph]]().store
		}
		g.graph = graphs.add(graph)
		g.clips = nodes
	}
	p := g.spawn_point()
	runner := g.wave >= 3 && rnd(100) < (g.wave - 2) * 12
	root := g.scene(mut w, 'models/zombie/zombie.glb', transform.from_translation(p).with_scale(math.vec3_splat(zombie_scale)))!
	g.zombies << Zombie{
		root:    root
		pos:     p
		heading: f32(stdmath.atan2(g.player.pos.x - p.x, g.player.pos.z - p.z))
		health:  90 + f32(g.wave) * 12
		speed:   if runner { rf(3.6, 4.4) } else { rf(1.1, 1.7) + f32(g.wave) * 0.06 }
		runner:  runner
	}
}

// attach_zombie_players gives each new zombie's animation player the graph,
// once its scene has spawned.
fn attach_zombie_players(mut w ecs.World, mut g Game) ! {
	for mut z in g.zombies {
		if _ := z.player {
			continue
		}
		pe := find_player(w, z.root) or { continue }
		w.insert(pe, animation.AnimationGraphHandle{g.graph})!
		w.insert(pe, animation.AnimationTransitions{})!
		z.player = pe
		z.clip = -1
		if z.state in [.dying, .dead] {
			// Killed before its scene spawned: hold a still pose to fall in.
			g.set_clip(mut w, mut z, clip_idle, 1)
			if mut pl := w.get_mut[animation.AnimationPlayer](pe) {
				pl.get_mut().pause_all()
			}
		}
	}
}

// set_paused freezes or resumes the zombie animations with the game.
fn (mut g Game) set_paused(mut w ecs.World, paused bool) {
	if g.paused == paused {
		return
	}
	g.paused = paused
	for z in g.zombies {
		if z.state != .walking && z.state != .attacking {
			continue
		}
		pe := z.player or { continue }
		if mut pl := w.get_mut[animation.AnimationPlayer](pe) {
			if paused {
				pl.get_mut().pause_all()
			} else {
				pl.get_mut().resume_all()
			}
		}
	}
}

fn find_player(w &ecs.World, e ecs.Entity) ?ecs.Entity {
	if _ := w.get[animation.AnimationPlayer](e) {
		return e
	}
	for c in w.children(e) {
		if found := find_player(w, c) {
			return found
		}
	}
	return none
}

fn (z &Zombie) facing() math.Vec3 {
	return math.Vec3{f32(stdmath.sin(z.heading)), 0, f32(stdmath.cos(z.heading))}
}

fn (mut g Game) set_clip(mut w ecs.World, mut z Zombie, clip int, speed f32) {
	pe := z.player or { return }
	mut pl := w.get_mut[animation.AnimationPlayer](pe) or { return }
	if z.clip != clip {
		mut tr := w.get_mut[animation.AnimationTransitions](pe) or { return }
		mut a := tr.get_mut().play(mut pl.get_mut(), g.clips[clip], 200 * time.millisecond)
		a.repeat()
		// Each zombie starts its cycle somewhere else, so a crowd is not in step.
		a.seek_to(rf(0, 1))
		z.clip = clip
	}
	if mut a := pl.get_mut().animation(g.clips[clip]) {
		if stdmath.abs(a.speed() - speed) > 0.01 {
			a.set_speed(speed)
		}
	}
}

fn (mut g Game) update_zombies(mut w ecs.World, dt f32) ! {
	mut remove := []int{}
	for k in 0 .. g.zombies.len {
		mut z := &g.zombies[k]
		z.timer += dt
		z.flinch = f32(stdmath.max(0, z.flinch - dt))
		match z.state {
			.walking, .attacking {
				if g.phase == .dead {
					g.set_clip(mut w, mut z, clip_idle, 1)
				} else {
					g.zombie_ai(mut w, mut z, k, dt)
				}
			}
			.dying {
				z.fall = f32(stdmath.min(1, z.fall + dt * 2.2))
				if z.fall >= 1 {
					z.state = .dead
					z.timer = 0
				}
			}
			.dead {
				if z.timer > 12 {
					z.pos.y -= dt * 0.4
				}
				if z.timer > 15 {
					remove << k
				}
			}
		}
		// Fall backwards when killed.
		ease := 1 - (1 - z.fall) * (1 - z.fall)
		rot := math.quat_from_rotation_y(z.heading).mul_quat(math.quat_from_rotation_x(-ease * f32(stdmath.pi / 2)))
		if mut t := w.get_mut[transform.Transform](z.root) {
			mut tf := t.get_mut()
			tf.translation = z.pos + math.Vec3{0, ease * 0.25, 0}
			tf.rotation = rot
		}
	}
	// Keep at most 16 bodies on the ground.
	dead := g.zombies.filter(it.state == .dead).len
	if dead > 16 {
		for k, z in g.zombies {
			if z.state == .dead && k !in remove {
				remove << k
				break
			}
		}
	}
	if remove.len > 0 {
		remove.sort(a > b)
		for k in remove {
			despawn_tree(mut w, g.zombies[k].root)
			g.zombies.delete(k)
		}
	}
}

fn (mut g Game) zombie_ai(mut w ecs.World, mut z Zombie, k int, dt f32) {
	to_player := (g.player.pos - z.pos).with_y(0)
	dist := to_player.length()
	if z.state == .attacking {
		g.set_clip(mut w, mut z, clip_attack, 1.2)
		turn_towards(mut z, to_player, dt * 6)
		// The swing lands half way through the clip.
		if !z.hit_dealt && z.timer > 0.55 {
			z.hit_dealt = true
			if dist < 1.9 {
				g.player.health -= if z.runner { f32(14) } else { f32(10) }
				g.hurt = 1
				g.play(mut w, 'enemy_attack', 0.7)
				if g.player.health <= 0 {
					g.player.health = 0
					g.phase = .dead
					g.banner = 'YOU DIED'
					g.banner_t = 1e9
				}
			}
		}
		if z.timer > 1.1 {
			z.hit_dealt = false
			z.timer = 0
			if dist > 1.7 {
				z.state = .walking
			}
		}
		return
	}
	if dist < 1.35 {
		z.state = .attacking
		z.timer = 0
		z.hit_dealt = false
		return
	}
	dir := g.nav_step(z.pos)
	turn_towards(mut z, dir, dt * if z.runner { f32(8) } else { f32(3) })
	speed := z.speed * (if z.flinch > 0 { f32(0.25) } else { f32(1) })
	mut pos := z.pos + z.facing().mul_scalar(speed * dt)
	// Keep apart from the other zombies and out of the buildings.
	for j, o in g.zombies {
		if j == k || (o.state != .walking && o.state != .attacking) {
			continue
		}
		d := (pos - o.pos).with_y(0)
		l := d.length()
		if l < zombie_radius * 2 && l > 0.0001 {
			pos = pos + d.mul_scalar((zombie_radius * 2 - l) / l * 0.5)
		}
	}
	for b in g.colliders {
		pos = b.push_out(pos, zombie_radius, 0)
	}
	pos.y = 0
	z.pos = pos
	if z.runner {
		g.set_clip(mut w, mut z, clip_run, speed / 4)
	} else {
		g.set_clip(mut w, mut z, clip_walk, speed / 1.3)
	}
}

fn turn_towards(mut z Zombie, dir math.Vec3, max_step f32) {
	if dir.length() < 0.001 {
		return
	}
	target := f32(stdmath.atan2(dir.x, dir.z))
	mut diff := target - z.heading
	for diff > stdmath.pi {
		diff -= f32(stdmath.tau)
	}
	for diff < -stdmath.pi {
		diff += f32(stdmath.tau)
	}
	z.heading += clamp(diff, -max_step, max_step)
}

fn despawn_one(mut w ecs.World, e ecs.Entity) {
	if w.contains(e) {
		w.despawn(e)
	}
}

fn despawn_tree(mut w ecs.World, e ecs.Entity) {
	for c in w.children(e) {
		despawn_tree(mut w, c)
	}
	despawn_one(mut w, e)
}

fn (mut g Game) restart(mut w ecs.World) {
	for z in g.zombies {
		despawn_tree(mut w, z.root)
	}
	g.zombies.clear()
	g.player = Player{}
	cur := g.current
	weapons := default_weapons()
	for k in 0 .. g.weapons.len {
		g.weapons[k].ammo = weapons[k].ammo
		g.weapons[k].reserve = weapons[k].reserve
	}
	g.current = cur
	g.phase = .playing
	g.wave = 0
	g.to_spawn = 0
	g.break_t = 2
	g.kills = 0
	g.score = 0
	g.shots = 0
	g.hits = 0
	g.banner = ''
	g.banner_t = 0
	g.reloading = 0
}

// autopilot_controls turns to the nearest zombie in view and shoots it.
fn (mut g Game) autopilot_controls(dt f32) Controls {
	mut c := Controls{}
	mut best := f32(1e9)
	mut target := math.Vec3{}
	mut found := false
	eye := g.player.eye()
	for z in g.zombies {
		if z.state != .walking && z.state != .attacking {
			continue
		}
		aim := z.pos + math.Vec3{0, 1.2, 0}
		d := aim.distance(eye)
		if d < best && g.clear_line(eye, aim) {
			best, target, found = d, aim, true
		}
	}
	if found {
		to := (target - eye).normalize()
		want_yaw := f32(stdmath.atan2(-to.x, -to.z))
		want_pitch := f32(stdmath.asin(to.y))
		mut dy := want_yaw - g.player.yaw
		for dy > stdmath.pi {
			dy -= f32(stdmath.tau)
		}
		for dy < -stdmath.pi {
			dy += f32(stdmath.tau)
		}
		step := dt * 3
		g.player.yaw += clamp(dy, -step, step)
		g.player.pitch += clamp(want_pitch - g.player.pitch, -step, step)
		c.aim = best > 12
		c.fire = stdmath.abs(dy) < 0.05 && best < 9
		c.trigger = c.fire
		c.move = math.Vec2{f32(stdmath.sin(g.time * 0.7)), if best < 5 { f32(-1) } else { f32(0) }}
	} else {
		g.player.yaw += dt * 0.4
		g.player.pitch *= 0.95
		c.move = math.Vec2{0, 0.3}
	}
	c.weapon = if g.time > 20 && g.time < 24 { 1 } else { -1 }
	c.restart = g.phase == .dead
	return c
}

fn (g &Game) clear_line(a math.Vec3, b math.Vec3) bool {
	d := b - a
	l := d.length()
	n := d.mul_scalar(1 / l)
	for box in g.colliders {
		if t := box.ray(a, n) {
			if t < l {
				return false
			}
		}
	}
	return true
}

const shot_times = [f32(4), 14, 22, 32]!

// autopilot_capture saves screenshots at fixed times and then exits.
fn (mut g Game) autopilot_capture(mut w ecs.World) {
	if g.shot_index < shot_times.len && g.time >= shot_times[g.shot_index] {
		// No PNGs in a browser (the page's harness takes its own), and
		// `FPS_SHOTS=0` skips them for memory runs: encoding one 2560x1440
		// PNG allocates ~118 MB.
		$if !wasm32_emscripten {
			if os.getenv('FPS_SHOTS') != '0' {
				os.mkdir_all('build') or {}
				w.spawn(render.Screenshot{
					path: 'build/fps-${g.shot_index}.png'
				})
			}
		}
		u := gc_heap_usage()
		// A full collection first, so `live` is what is still reachable.
		gc_collect()
		after := gc_heap_usage()
		println('fps: t=${g.time:.1f}s wave ${g.wave} kills ${g.kills} hp ${g.player.health:.0f} zombies ${g.zombies.len} particles ${g.particles.len} heap ${u.heap_size >> 20} MB, live ${(after.heap_size - after.free_bytes) >> 20} MB, allocated ${u.total_bytes >> 20} MB so far')
		g.shot_index++
	}
	// `FPS_AUTOPILOT_SECS` keeps the bot playing longer (waves, restarts).
	end := os.getenv('FPS_AUTOPILOT_SECS').f32()
	if g.shot_index == shot_times.len
		&& g.time > if end > 0 { end } else { shot_times[shot_times.len - 1] + 1 } {
		g.report_frame_times()
		w.write_message(app.AppExit.success())
		g.shot_index++
	}
}

// record_frame_time keeps the wall-clock time between frames, after the
// first two seconds of loading.
fn (mut g Game) record_frame_time() {
	now := time.now()
	if g.time > 2 && g.last_frame.unix() > 0 {
		g.frame_ms << f64(now - g.last_frame) / f64(time.millisecond)
	}
	g.last_frame = now
}

// report_frame_times prints the autopilot's frame-time summary.
fn (g &Game) report_frame_times() {
	if g.frame_ms.len == 0 {
		return
	}
	mut sorted := g.frame_ms.clone()
	sorted.sort()
	mut sum := 0.0
	for v in sorted {
		sum += v
	}
	n := sorted.len
	println('fps: ${n} frames, mean ${sum / n:.2f} ms, median ${sorted[n / 2]:.2f} ms, p95 ${sorted[n * 95 / 100]:.2f} ms, max ${sorted[n - 1]:.2f} ms')
}
