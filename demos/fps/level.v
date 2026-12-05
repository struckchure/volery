module main

import math as stdmath
import rand
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.gltf_scene
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.shape
import volery.pkg.transform
import volery.pkg.world_serialization

// The town is a grid of Kenney city tiles, `tile` metres each. Roads run
// along the rows and columns in `road_lines`; the border ring is buildings
// and trees, so the arena is closed.
const tile = f32(6)
const grid = 11
const road_lines = [1, 5, 9]!
const half_extent = tile * f32(grid) / 2
const sky_color = color.srgb(0.53, 0.75, 0.95)

// Box is an axis-aligned collider: buildings, trees and cover.
struct Box {
	min math.Vec3
	max math.Vec3
}

fn (b Box) contains_xz(p math.Vec3, pad f32) bool {
	return p.x > b.min.x - pad && p.x < b.max.x + pad && p.z > b.min.z - pad && p.z < b.max.z + pad
}

// push_out moves the circle at `p` (radius `r`) out of the box in XZ.
fn (b Box) push_out(p math.Vec3, r f32, feet f32) math.Vec3 {
	if feet >= b.max.y || !b.contains_xz(p, r) {
		return p
	}
	left := p.x - (b.min.x - r)
	right := (b.max.x + r) - p.x
	back := p.z - (b.min.z - r)
	front := (b.max.z + r) - p.z
	m := min4(left, right, back, front)
	if m == left {
		return math.Vec3{b.min.x - r, p.y, p.z}
	}
	if m == right {
		return math.Vec3{b.max.x + r, p.y, p.z}
	}
	if m == back {
		return math.Vec3{p.x, p.y, b.min.z - r}
	}
	return math.Vec3{p.x, p.y, b.max.z + r}
}

// ray returns the distance along the ray to the box, if it is hit.
fn (b Box) ray(o math.Vec3, d math.Vec3) ?f32 {
	mut t0 := f32(-1e9)
	mut t1 := f32(1e9)
	for axis in 0 .. 3 {
		oa, da, lo, hi := match axis {
			0 { o.x, d.x, b.min.x, b.max.x }
			1 { o.y, d.y, b.min.y, b.max.y }
			else { o.z, d.z, b.min.z, b.max.z }
		}
		if stdmath.abs(da) < 1e-6 {
			if oa < lo || oa > hi {
				return none
			}
			continue
		}
		mut ta := (lo - oa) / da
		mut tb := (hi - oa) / da
		if ta > tb {
			ta, tb = tb, ta
		}
		t0 = if ta > t0 { ta } else { t0 }
		t1 = if tb < t1 { tb } else { t1 }
		if t0 > t1 {
			return none
		}
	}
	if t1 < 0 {
		return none
	}
	return if t0 > 0 { t0 } else { f32(0) }
}

// normal_at is the outward normal of the face nearest to `p`, a point on the box.
fn (b Box) normal_at(p math.Vec3) math.Vec3 {
	faces := [
		[p.x - b.min.x, -1, 0, 0]!,
		[b.max.x - p.x, 1, 0, 0]!,
		[p.y - b.min.y, 0, -1, 0]!,
		[b.max.y - p.y, 0, 1, 0]!,
		[p.z - b.min.z, 0, 0, -1]!,
		[b.max.z - p.z, 0, 0, 1]!,
	]!
	mut best := faces[0]
	for f in faces {
		if stdmath.abs(f[0]) < stdmath.abs(best[0]) {
			best = f
		}
	}
	return math.Vec3{best[1], best[2], best[3]}
}

fn min4(a f32, b f32, c f32, d f32) f32 {
	return f32(stdmath.min(stdmath.min(a, b), stdmath.min(c, d)))
}

// rnd is a random int in [0, n).
fn rnd(n int) int {
	return rand.intn(n) or { 0 }
}

// rf is a random float in [a, b).
fn rf(a f32, b f32) f32 {
	return rand.f32_in_range(a, b) or { a }
}

fn is_road(i int) bool {
	return i in road_lines
}

// tile_center is the world position of tile (i, j).
fn tile_center(i int, j int) math.Vec3 {
	return math.Vec3{(f32(i) + 0.5) * tile - half_extent, 0, (f32(j) + 0.5) * tile - half_extent}
}

fn yaw(a f32) math.Quat {
	return math.quat_from_rotation_y(a)
}

const quarter = f32(stdmath.pi / 2)

// SetupLevel builds the town, the sky, the sun and the player's camera.
struct SetupLevel {
mut:
	world ecs.WorldAccess
}

fn (mut s SetupLevel) run() ! {
	mut w := s.world.get_mut()
	mut g := w.resource_ptr[Game]()
	rand.seed([u32(7), u32(1977)])
	w.insert_resource(light.GlobalAmbientLight{
		color:      color.srgb(0.75, 0.85, 1.0)
		brightness: g.look.ambient
	})
	// The sun: a low, warm light so the buildings cast long shadows. With the
	// atmosphere it is real sunlight, reddened by the air it crosses.
	sun := w.spawn(light.DirectionalLight{
		color:               if g.look.atmosphere {
			color.color_white
		} else {
			color.srgb(1.0, 0.96, 0.88)
		}
		illuminance:         g.look.sun_lux
		shadow_maps_enabled: true
	})
	w.insert(sun, transform.Transform{}.looking_to(g.look.sun_dir, math.vec3_y))!
	w.insert(sun, light.CascadeShadowConfig{
		num_cascades:            3
		maximum_distance:        90
		first_cascade_far_bound: 14
	})!
	setup_sky(mut w, mut g)!
	// Ground beyond the town, so the horizon is not empty.
	mut meshes := asset.Assets[mesh.Mesh]{
		store: w.resource[asset.Assets[mesh.Mesh]]().store
	}
	mut materials := asset.Assets[pbr.StandardMaterial]{
		store: w.resource[asset.Assets[pbr.StandardMaterial]]().store
	}
	ground := w.spawn(mesh.Mesh3d{meshes.add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{400, 400}
	}, mesh.PlaneMeshOptions{}))})
	w.insert(ground, pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
		base_color:           color.srgb(0.55, 0.68, 0.42)
		perceptual_roughness: 1
	})})!
	w.insert(ground, transform.from_xyz(0, -0.02, 0))!
	// Shared meshes and materials for bullets, blood and casings.
	g.fx = Fx{
		cube:   meshes.add(mesh.cuboid(shape.Cuboid{ half_size: math.Vec3{0.5, 0.5, 0.5} }))
		sphere: meshes.add(mesh.sphere(shape.Sphere{ radius: 0.5 }, mesh.SphereMeshOptions{}))
		blood:  materials.add(pbr.StandardMaterial{
			base_color:           color.srgb(0.45, 0.03, 0.02)
			perceptual_roughness: 0.4
		})
		goo:    materials.add(pbr.StandardMaterial{
			base_color:           color.srgb(0.25, 0.35, 0.1)
			perceptual_roughness: 0.6
		})
		dust:   materials.add(pbr.StandardMaterial{
			base_color:           color.srgb(0.62, 0.58, 0.5)
			perceptual_roughness: 1
		})
		brass:  materials.add(pbr.StandardMaterial{
			base_color:           color.srgb(0.85, 0.65, 0.25)
			metallic:             0.9
			perceptual_roughness: 0.3
		})
		flash:  materials.add(pbr.StandardMaterial{
			base_color: color.srgb(1, 0.8, 0.35)
			emissive:   color.LinearRgba{40, 24, 6, 1}.mul_scalar(g.look.light_scale)
			unlit:      true
		})
	}
	setup_decals(mut w, mut g)!
	build_town(mut w, mut g)!
	spawn_clouds(mut w, mut g)!
	// The player's camera, with the quality's effects.
	cam := w.spawn(camera.Camera3d{})
	w.insert(cam, transform.from_translation(g.player.eye()))!
	w.insert(cam, camera.Projection.from_perspective(camera.PerspectiveProjection{
		fov:  hip_fov
		near: 0.05
	}))!
	setup_camera_effects(mut w, g, cam)!
	g.camera = cam
	spawn_viewmodel(mut w, mut g, cam)!
	g.load_sounds(w)
	g.build_nav()
}

// scene spawns a glTF model's first scene (the parent asset is kept loaded,
// so each model is decoded once however many times it is placed).
fn (mut g Game) scene(mut w ecs.World, path string, t transform.Transform) !ecs.Entity {
	server := w.resource[asset.AssetServer]()
	if path !in g.models {
		g.models[path] = server.load[gltf_scene.GltfSceneAsset](path)
	}
	h := server.load[world_serialization.WorldAsset]('${path}#Scene0')
	e := w.spawn(world_serialization.WorldAssetRoot{h})
	w.insert(e, t)!
	return e
}

// city places a city-kit tile scaled to `tile` metres.
fn (mut g Game) city(mut w ecs.World, name string, i int, j int, rot f32) ! {
	g.scene(mut w, 'models/city/${name}.glb', transform.from_translation(tile_center(i, j)).with_rotation(yaw(rot)).with_scale(math.vec3_splat(tile)))!
}

// add_box adds a collider centred at `c` with half extents (hx, hz) and height h.
fn (mut g Game) add_box(c math.Vec3, hx f32, hz f32, h f32) {
	g.colliders << Box{
		min: math.Vec3{c.x - hx, c.y, c.z - hz}
		max: math.Vec3{c.x + hx, c.y + h, c.z + hz}
	}
}

const buildings = ['building-small-a', 'building-small-b', 'building-small-c', 'building-small-d',
	'building-garage']!
const building_heights = [f32(0.95), 1.63, 1.75, 1.0, 0.55]!

fn build_town(mut w ecs.World, mut g Game) ! {
	for i in 0 .. grid {
		for j in 0 .. grid {
			c := tile_center(i, j)
			border := i == 0 || j == 0 || i == grid - 1 || j == grid - 1
			if border {
				// Buildings face the town; the corners are trees.
				corner := (i == 0 || i == grid - 1) && (j == 0 || j == grid - 1)
				if corner || rnd(5) == 0 {
					g.city(mut w, 'grass-trees-tall', i, j, quarter * f32(rnd(4)))!
					g.add_box(c, tile * 0.45, tile * 0.45, 8)
					continue
				}
				facing := if j == 0 {
					f32(0)
				} else if j == grid - 1 {
					f32(stdmath.pi)
				} else if i == 0 {
					quarter
				} else {
					-quarter
				}
				k := rnd(buildings.len)
				g.city(mut w, buildings[k], i, j, facing)!
				g.add_box(c, tile * 0.5, tile * 0.5, building_heights[k] * tile)
				continue
			}
			ri, rj := is_road(i), is_road(j)
			if ri && rj {
				g.city(mut w, 'road-intersection', i, j, 0)!
			} else if ri || rj {
				name := if (i + j) % 2 == 0 { 'road-straight-lightposts' } else { 'road-straight' }
				g.city(mut w, name, i, j, if rj { quarter } else { 0 })!
			} else {
				block_tile(mut w, mut g, i, j)!
			}
		}
	}
	// Concrete barriers on the roads, for cover.
	for _ in 0 .. 22 {
		mut i := 1 + rnd(grid - 2)
		mut j := road_lines[rnd(road_lines.len)]
		if rnd(2) == 0 {
			i, j = j, i
		}
		c := tile_center(i, j) + math.Vec3{rf(-2, 2), 0, rf(-2, 2)}
		if c.length() < 6 {
			continue
		}
		along_x := rnd(2) == 0
		name := if rnd(3) == 0 { 'wall-high' } else { 'wall-low' }
		s := f32(1.4)
		g.scene(mut w, 'models/fps/${name}.glb', transform.from_translation(c).with_rotation(yaw(if along_x {
			0
		} else {
			quarter
		})).with_scale(math.vec3_splat(s)))!
		hx, hz := if name == 'wall-high' { f32(0.75), f32(0.35) } else { f32(1.1), f32(0.35) }
		h := if name == 'wall-high' { f32(1.7) } else { f32(0.8) }
		if along_x {
			g.add_box(c, hx * s, hz * s, h * s)
		} else {
			g.add_box(c, hz * s, hx * s, h * s)
		}
	}
}

// block_tile fills a tile inside a block: houses on the block's edges facing
// the road, a fountain or trees in the middle, pavement elsewhere.
fn block_tile(mut w ecs.World, mut g Game, i int, j int) ! {
	c := tile_center(i, j)
	bi := (i - 1) % 4 // 1..3 inside a block
	bj := (j - 1) % 4
	if bi == 2 && bj == 2 {
		if (i + j) % 4 == 2 {
			g.city(mut w, 'pavement-fountain', i, j, 0)!
			g.add_box(c, 1.6, 1.6, 1.5)
		} else {
			g.city(mut w, 'grass-trees', i, j, 0)!
			g.add_box(c, 1.8, 1.8, 6)
		}
		return
	}
	roll := rnd(10)
	if roll < 4 {
		// Face the nearest road.
		facing := if bj == 1 {
			f32(0)
		} else if bj == 3 {
			f32(stdmath.pi)
		} else if bi == 1 {
			quarter
		} else {
			-quarter
		}
		k := rnd(buildings.len)
		g.city(mut w, buildings[k], i, j, facing)!
		g.add_box(c, tile * 0.42, tile * 0.42, building_heights[k] * tile)
	} else if roll < 6 {
		g.city(mut w, 'grass', i, j, 0)!
		for _ in 0 .. 3 {
			p := c + math.Vec3{rf(-2.5, 2.5), 0.05, rf(-2.5, 2.5)}
			g.scene(mut w, 'models/fps/grass.glb', transform.from_translation(p).with_scale(math.vec3_splat(1.1)))!
		}
	} else {
		g.city(mut w, 'pavement', i, j, 0)!
	}
}

// spawn_clouds puts low-poly clouds in the sky: clusters of flattened white
// spheres, kept out of the fog so they stay white.
fn spawn_clouds(mut w ecs.World, mut g Game) ! {
	mut meshes := asset.Assets[mesh.Mesh]{
		store: w.resource[asset.Assets[mesh.Mesh]]().store
	}
	mut materials := asset.Assets[pbr.StandardMaterial]{
		store: w.resource[asset.Assets[pbr.StandardMaterial]]().store
	}
	puff := meshes.add(mesh.sphere(shape.Sphere{ radius: 1 }, mesh.SphereMeshOptions{
		sectors: 7
		stacks:  5
	}))
	white := materials.add(pbr.StandardMaterial{
		base_color:  color.srgb(1, 1, 1)
		emissive:    color.LinearRgba{900, 900, 950, 1}.mul_scalar(g.look.light_scale)
		fog_enabled: false
	})
	for k in 0 .. 18 {
		a := f32(k) / 18 * f32(stdmath.tau) + rf(-0.15, 0.15)
		r := rf(90, 170)
		c := math.Vec3{r * f32(stdmath.cos(a)), rf(55, 80), r * f32(stdmath.sin(a))}
		size := rf(5, 9)
		for _ in 0 .. 3 + rnd(4) {
			p := c + math.Vec3{rf(-2, 2) * size, rf(-0.3, 0.4) * size, rf(-0.8, 0.8) * size}
			s := size * rf(0.7, 1.3)
			e := w.spawn(mesh.Mesh3d{puff})
			w.insert(e, pbr.MeshMaterial3d[pbr.StandardMaterial]{white})!
			w.insert(e, transform.from_translation(p).with_rotation(yaw(rf(0, 3))).with_scale(math.Vec3{s * 1.3, s * 0.55, s}))!
		}
	}
}

// Nav is a grid of 1 m cells over the town with the distance (in cells) to
// the player, for the zombies to walk downhill on.
const nav_cells = int(half_extent * 2)

struct Nav {
mut:
	blocked []bool
	dist    []int
}

fn nav_index(p math.Vec3) int {
	x := int(p.x + half_extent)
	z := int(p.z + half_extent)
	if x < 0 || z < 0 || x >= nav_cells || z >= nav_cells {
		return -1
	}
	return z * nav_cells + x
}

fn nav_center(idx int) math.Vec3 {
	return math.Vec3{f32(idx % nav_cells) + 0.5 - half_extent, 0, f32(idx / nav_cells) + 0.5 - half_extent}
}

fn (mut g Game) build_nav() {
	g.nav.blocked = []bool{len: nav_cells * nav_cells}
	g.nav.dist = []int{len: nav_cells * nav_cells, init: -1}
	for idx in 0 .. g.nav.blocked.len {
		p := nav_center(idx)
		for b in g.colliders {
			if b.max.y > 0.5 && b.contains_xz(p, 0.45) {
				g.nav.blocked[idx] = true
				break
			}
		}
	}
}

// flood recomputes the distance field from the player's cell.
fn (mut g Game) flood() {
	for k in 0 .. g.nav.dist.len {
		g.nav.dist[k] = -1
	}
	start := nav_index(g.player.pos)
	if start < 0 {
		return
	}
	mut queue := [start]
	g.nav.dist[start] = 0
	mut head := 0
	for head < queue.len {
		cur := queue[head]
		head++
		cx, cz := cur % nav_cells, cur / nav_cells
		for d in [[1, 0], [-1, 0], [0, 1], [0, -1]] {
			nx, nz := cx + d[0], cz + d[1]
			if nx < 0 || nz < 0 || nx >= nav_cells || nz >= nav_cells {
				continue
			}
			n := nz * nav_cells + nx
			if g.nav.dist[n] >= 0 || g.nav.blocked[n] {
				continue
			}
			g.nav.dist[n] = g.nav.dist[cur] + 1
			queue << n
		}
	}
}

// nav_step returns the direction a zombie at `p` walks to reach the player.
fn (g &Game) nav_step(p math.Vec3) math.Vec3 {
	to_player := (g.player.pos - p).with_y(0)
	idx := nav_index(p)
	if idx < 0 || g.nav.dist[idx] < 0 || to_player.length() < 3 {
		return to_player.normalize_or_zero()
	}
	cx, cz := idx % nav_cells, idx / nav_cells
	mut best := idx
	mut best_d := g.nav.dist[idx]
	for dz in -1 .. 2 {
		for dx in -1 .. 2 {
			nx, nz := cx + dx, cz + dz
			if nx < 0 || nz < 0 || nx >= nav_cells || nz >= nav_cells {
				continue
			}
			n := nz * nav_cells + nx
			// Diagonals only when both sides are open, so corners are not cut.
			if dx != 0 && dz != 0 && (g.nav.blocked[cz * nav_cells + nx]
				|| g.nav.blocked[nz * nav_cells + cx]) {
				continue
			}
			d := g.nav.dist[n]
			if d >= 0 && d < best_d {
				best, best_d = n, d
			}
		}
	}
	return (nav_center(best) - p).with_y(0).normalize_or(to_player.normalize_or_zero())
}

// spawn_point picks a road cell far from the player.
fn (g &Game) spawn_point() math.Vec3 {
	for _ in 0 .. 50 {
		mut i := road_lines[rnd(road_lines.len)]
		mut j := 1 + rnd(grid - 2)
		if rnd(2) == 0 {
			i, j = j, i
		}
		p := tile_center(i, j) + math.Vec3{rf(-2, 2), 0, rf(-2, 2)}
		idx := nav_index(p)
		if idx >= 0 && !g.nav.blocked[idx] && p.distance(g.player.pos) > 22 {
			return p
		}
	}
	return tile_center(1, 1)
}
