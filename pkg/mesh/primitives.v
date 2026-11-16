module mesh

import math as vmath
import volery.pkg.math
import volery.pkg.math.ops
import volery.pkg.shape

// Meshing of `volery.shape` primitives (Bevy's `primitives/`). Bevy's
// `Meshable` trait and builder structs become one function per primitive
// with `@[params]` options: `mesh.sphere(s, sectors: 64)`.

const pi32 = f32(vmath.pi)

fn triangle_mesh(positions [][3]f32, normals [][3]f32, uvs [][2]f32, indices []u32) Mesh {
	return Mesh.new(.triangle_list, image_default_usage())
		.with_inserted_attribute(attribute_position, float32x3(positions))
		.with_inserted_attribute(attribute_normal, float32x3(normals))
		.with_inserted_attribute(attribute_uv_0, float32x2(uvs))
		.with_inserted_indices(indices_u32(indices))
}

// cuboid meshes a cuboid: 24 vertices, a flat normal and UVs per face
// (Bevy's `CuboidMeshBuilder`).
pub fn cuboid(c shape.Cuboid) Mesh {
	mn := c.half_size.neg()
	mx := c.half_size
	vs := [
		// front
		[mn.x, mn.y, mx.z, 0, 0, 1, 0, 0],
		[mx.x, mn.y, mx.z, 0, 0, 1, 1, 0],
		[mx.x, mx.y, mx.z, 0, 0, 1, 1, 1],
		[mn.x, mx.y, mx.z, 0, 0, 1, 0, 1],
		// back
		[mn.x, mx.y, mn.z, 0, 0, -1, 1, 0],
		[mx.x, mx.y, mn.z, 0, 0, -1, 0, 0],
		[mx.x, mn.y, mn.z, 0, 0, -1, 0, 1],
		[mn.x, mn.y, mn.z, 0, 0, -1, 1, 1],
		// right
		[mx.x, mn.y, mn.z, 1, 0, 0, 0, 0],
		[mx.x, mx.y, mn.z, 1, 0, 0, 1, 0],
		[mx.x, mx.y, mx.z, 1, 0, 0, 1, 1],
		[mx.x, mn.y, mx.z, 1, 0, 0, 0, 1],
		// left
		[mn.x, mn.y, mx.z, -1, 0, 0, 1, 0],
		[mn.x, mx.y, mx.z, -1, 0, 0, 0, 0],
		[mn.x, mx.y, mn.z, -1, 0, 0, 0, 1],
		[mn.x, mn.y, mn.z, -1, 0, 0, 1, 1],
		// top
		[mx.x, mx.y, mn.z, 0, 1, 0, 1, 0],
		[mn.x, mx.y, mn.z, 0, 1, 0, 0, 0],
		[mn.x, mx.y, mx.z, 0, 1, 0, 0, 1],
		[mx.x, mx.y, mx.z, 0, 1, 0, 1, 1],
		// bottom
		[mx.x, mn.y, mx.z, 0, -1, 0, 0, 0],
		[mn.x, mn.y, mx.z, 0, -1, 0, 1, 0],
		[mn.x, mn.y, mn.z, 0, -1, 0, 1, 1],
		[mx.x, mn.y, mn.z, 0, -1, 0, 0, 1],
	]
	mut p := [][3]f32{cap: 24}
	mut n := [][3]f32{cap: 24}
	mut uv := [][2]f32{cap: 24}
	for v in vs {
		p << [f32(v[0]), v[1], v[2]]!
		n << [f32(v[3]), v[4], v[5]]!
		uv << [f32(v[6]), v[7]]!
	}
	mut idx := []u32{cap: 36}
	for f in 0 .. 6 {
		b := u32(f * 4)
		idx << [b, b + 1, b + 2, b + 2, b + 3, b]
	}
	return triangle_mesh(p, n, uv, idx)
}

// SphereMeshOptions are the UV sphere's sectors and stacks.
@[params]
pub struct SphereMeshOptions {
pub:
	sectors u32 = 32
	stacks  u32 = 18
}

// sphere meshes a UV sphere (Bevy's `SphereMeshBuilder::uv`). Bevy's
// default is an icosphere; Volery's default is the UV sphere with Bevy's
// UV defaults (32 sectors, 18 stacks).
pub fn sphere(s shape.Sphere, o SphereMeshOptions) Mesh {
	sectors := o.sectors
	stacks := o.stacks
	length_inv := 1 / s.radius
	sector_step := 2 * pi32 / f32(sectors)
	stack_step := pi32 / f32(stacks)
	mut p := [][3]f32{}
	mut n := [][3]f32{}
	mut uv := [][2]f32{}
	for i in 0 .. stacks + 1 {
		stack_angle := pi32 / 2 - f32(i) * stack_step
		xy := s.radius * ops.cos(stack_angle)
		z := s.radius * ops.sin(stack_angle)
		for j in 0 .. sectors + 1 {
			sector_angle := f32(j) * sector_step
			x := xy * ops.cos(sector_angle)
			y := xy * ops.sin(sector_angle)
			p << [x, y, z]!
			n << [x * length_inv, y * length_inv, z * length_inv]!
			uv << [f32(j) / f32(sectors), f32(i) / f32(stacks)]!
		}
	}
	mut idx := []u32{}
	for i in 0 .. stacks {
		mut k1 := i * (sectors + 1)
		mut k2 := k1 + sectors + 1
		for _ in 0 .. sectors {
			if i != 0 {
				idx << [k1, k2, k1 + 1]
			}
			if i != stacks - 1 {
				idx << [k1 + 1, k2, k2 + 1]
			}
			k1++
			k2++
		}
	}
	return triangle_mesh(p, n, uv, idx)
}

// PlaneMeshOptions are the plane's subdivisions.
@[params]
pub struct PlaneMeshOptions {
pub:
	subdivisions_x u32
	subdivisions_z u32
}

// plane meshes a `Plane3d` (Bevy's `PlaneMeshBuilder`).
pub fn plane(pl shape.Plane3d, o PlaneMeshOptions) Mesh {
	zc := o.subdivisions_z + 2
	xc := o.subdivisions_x + 2
	rot := math.quat_from_rotation_arc(math.vec3_y, pl.normal.as_vec3())
	size := pl.half_size.mul_scalar(2)
	nn := pl.normal.as_vec3()
	mut p := [][3]f32{}
	mut n := [][3]f32{}
	mut uv := [][2]f32{}
	for z in 0 .. zc {
		for x in 0 .. xc {
			tx := f32(x) / f32(xc - 1)
			tz := f32(z) / f32(zc - 1)
			pos := rot.mul_vec3(math.Vec3{(-0.5 + tx) * size.x, 0, (-0.5 + tz) * size.y})
			p << arr3(pos)
			n << arr3(nn)
			uv << [tx, tz]!
		}
	}
	mut idx := []u32{}
	for z in 0 .. zc - 1 {
		for x in 0 .. xc - 1 {
			q := z * xc + x
			idx << [q + xc + 1, q + 1, q + xc, q, q + xc, q + 1]
		}
	}
	return triangle_mesh(p, n, uv, idx)
}

// CircleMeshOptions is the circle's vertex count.
@[params]
pub struct CircleMeshOptions {
pub:
	resolution u32 = 32
}

// circle meshes a circle as a fan (Bevy's `CircleMeshBuilder`).
pub fn circle(c shape.Circle, o CircleMeshOptions) Mesh {
	return ellipse(shape.Ellipse{math.Vec2{c.radius, c.radius}}, o)
}

// ellipse meshes an ellipse as a fan with a vertex at the top (Bevy's
// `EllipseMeshBuilder`).
pub fn ellipse(e shape.Ellipse, o CircleMeshOptions) Mesh {
	res := o.resolution
	start := pi32 / 2
	step := 2 * pi32 / f32(res)
	mut p := [][3]f32{}
	mut uv := [][2]f32{}
	for i in 0 .. res {
		theta := start + f32(i) * step
		sin, cos := ops.sin_cos(theta)
		p << [cos * e.half_size.x, sin * e.half_size.y, 0]!
		uv << [f32(0.5) * (cos + 1), 1 - f32(0.5) * (sin + 1)]!
	}
	mut idx := []u32{}
	for i in 1 .. res - 1 {
		idx << [u32(0), i, i + 1]
	}
	n := [][3]f32{len: int(res), init: [f32(0), 0, 1]!}
	return triangle_mesh(p, n, uv, idx)
}

// rectangle meshes a rectangle facing +Z (Bevy's `RectangleMeshBuilder`).
pub fn rectangle(r shape.Rectangle) Mesh {
	hw := r.half_size.x
	hh := r.half_size.y
	p := [[hw, hh, f32(0)]!, [-hw, hh, f32(0)]!, [-hw, -hh, f32(0)]!, [hw, -hh, f32(0)]!]
	n := [][3]f32{len: 4, init: [f32(0), 0, 1]!}
	uv := [[f32(1), 0]!, [f32(0), 0]!, [f32(0), 1]!, [f32(1), 1]!]
	return triangle_mesh(p, n, uv, [u32(0), 1, 2, 0, 2, 3])
}

// triangle3d meshes a triangle with its face normal (Bevy's
// `Triangle3dMeshBuilder`, without its UV projection).
pub fn triangle3d(t shape.Triangle3d) Mesh {
	a := arr3(t.vertices[0])
	b := arr3(t.vertices[1])
	c := arr3(t.vertices[2])
	nrm := triangle_normal(a, b, c)
	return triangle_mesh([a, b, c], [nrm, nrm, nrm], [[f32(0), 0]!, [f32(1), 0]!, [f32(0.5), 1]!], [
		u32(0),
		1,
		2,
	])
}
