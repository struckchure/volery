module mesh

import math as vmath
import volery.pkg.math
import volery.pkg.math.ops
import volery.pkg.shape

// Meshing of the remaining 3D `volery.shape` primitives (Bevy's
// `primitives/dim3/*.rs`). Vertex order, normals, UVs, indices and default
// resolutions follow Bevy.

// triangle_uv_coords maps a triangle onto UV space without skewing: `ab`
// runs along U, and the rectangle is widened for obtuse triangles (Bevy's
// `triangle3d::uv_coords`).
fn triangle_uv_coords(t shape.Triangle3d) [3][2]f32 {
	a := t.vertices[0]
	b := t.vertices[1]
	c := t.vertices[2]
	main_length := a.distance(b)
	x := (b - a).try_normalize() or { return [[f32(0), 0]!, [f32(1), 0]!, [f32(0), 1]!]! }
	y := c - a
	y_proj := y.project_onto_normalized(x)
	offset := y_proj.dot(x) / main_length
	if offset < 0 {
		total_length := 1 - offset
		return [[ops.abs(offset) / total_length, 0]!, [f32(1), 0]!, [f32(0), 1]!]!
	}
	if offset > 1 {
		return [[f32(0), 0]!, [1 / offset, 0]!, [f32(1), 1]!]!
	}
	return [[f32(0), 0]!, [f32(1), 0]!, [offset, 1]!]!
}

// triangle_normal_vec is the face normal, or zero when degenerate (Bevy's
// `triangle3d::normal_vec`).
fn triangle_normal_vec(t shape.Triangle3d) [3]f32 {
	n := t.normal() or { return [f32(0), 0, 0]! }
	return arr3(n.as_vec3())
}

// CylinderAnchor is the point of the cylinder placed at the origin.
pub enum CylinderAnchor {
	mid_point // the centre
	top       // the centre of the top cap
	bottom    // the centre of the bottom cap
}

// CylinderMeshOptions are the cylinder's vertices around its rim
// (`resolution`), its height segments, whether it has caps and its anchor.
@[params]
pub struct CylinderMeshOptions {
pub:
	resolution u32  = 32
	segments   u32  = 1
	caps       bool = true
	anchor     CylinderAnchor
}

// lateral_indices indexes `segments` bands of `resolution` quads.
fn lateral_indices(resolution u32, segments u32, mut idx []u32) {
	for i in u32(0) .. segments {
		ring := i * (resolution + 1)
		next_ring := (i + 1) * (resolution + 1)
		for j in u32(0) .. resolution {
			idx << [ring + j, next_ring + j, ring + j + 1, next_ring + j, next_ring + j + 1,
				ring + j + 1]
		}
	}
}

// build_cap appends a horizontal disc cap facing up (`top`) or down.
fn build_cap(top bool, radius f32, half_height f32, resolution u32, mut p [][3]f32, mut n [][3]f32, mut uv [][2]f32, mut idx []u32) {
	offset := u32(p.len)
	y := if top { half_height } else { -half_height }
	normal_y := if top { f32(1) } else { f32(-1) }
	w0 := if top { u32(1) } else { u32(0) }
	w1 := if top { u32(0) } else { u32(1) }
	step_theta := 2 * pi32 / f32(resolution)
	for i in u32(0) .. resolution {
		sin, cos := ops.sin_cos(f32(i) * step_theta)
		p << [cos * radius, y, sin * radius]!
		n << [f32(0), normal_y, 0]!
		uv << [f32(0.5) * (cos + 1), 1 - f32(0.5) * (sin + 1)]!
	}
	for i in u32(1) .. resolution - 1 {
		idx << [offset, offset + i + w0, offset + i + w1]
	}
}

fn shift_y(mut p [][3]f32, dy f32) {
	for mut v in p {
		v[1] += dy
	}
}

// cylinder meshes a cylinder along Y (Bevy's `CylinderMeshBuilder`): the
// `segments + 1` rings of `resolution + 1` vertices, then the top and
// bottom caps of `resolution` vertices each.
pub fn cylinder(c shape.Cylinder, o CylinderMeshOptions) Mesh {
	res := o.resolution
	segs := o.segments
	num_rings := segs + 1
	num_vertices := int(res * 2 + num_rings * (res + 1))
	mut p := [][3]f32{cap: num_vertices}
	mut n := [][3]f32{cap: num_vertices}
	mut uv := [][2]f32{cap: num_vertices}
	mut idx := []u32{}
	step_theta := 2 * pi32 / f32(res)
	step_y := 2 * c.half_height / f32(segs)
	for ring in u32(0) .. num_rings {
		y := -c.half_height + f32(ring) * step_y
		for segment in u32(0) .. res + 1 {
			sin, cos := ops.sin_cos(f32(segment) * step_theta)
			p << [c.radius * cos, y, c.radius * sin]!
			n << [cos, 0, sin]!
			uv << [f32(segment) / f32(res), f32(ring) / f32(segs)]!
		}
	}
	lateral_indices(res, segs, mut idx)
	if o.caps {
		build_cap(true, c.radius, c.half_height, res, mut p, mut n, mut uv, mut idx)
		build_cap(false, c.radius, c.half_height, res, mut p, mut n, mut uv, mut idx)
	}
	match o.anchor {
		.top { shift_y(mut p, -c.half_height) }
		.bottom { shift_y(mut p, c.half_height) }
		.mid_point {}
	}
	return triangle_mesh(p, n, uv, idx)
}

// CapsuleUvProfile is how the capsule's texture is stretched over the
// hemispheres and the cylinder.
pub enum CapsuleUvProfile {
	aspect  // the cylinder's share of V matches its share of the height
	uniform // every latitude and ring gets the same share of V
	fixed   // the cylinder takes the middle third of V
}

// Capsule3dMeshOptions are the capsule's cylinder rings (beyond its two
// equators), longitudes, latitudes (even, split across both hemispheres)
// and UV profile.
@[params]
pub struct Capsule3dMeshOptions {
pub:
	rings      u32
	longitudes u32 = 32
	latitudes  u32 = 16
	uv_profile CapsuleUvProfile
}

// capsule3d meshes a capsule along Y (Bevy's `Capsule3dMeshBuilder`,
// itself adapted from Jeremy Behreandt's capsule script).
pub fn capsule3d(c shape.Capsule3d, o Capsule3dMeshOptions) Mesh {
	rings := o.rings
	longitudes := o.longitudes
	latitudes := o.latitudes
	radius := c.radius
	half_length := c.half_length
	calc_middle := rings > 0
	half_lats := latitudes / 2
	half_latsn1 := half_lats - 1
	half_latsn2 := half_lats - 2
	ringsp1 := rings + 1
	lonsp1 := longitudes + 1
	summit := half_length + radius

	// Vertex index offsets.
	vert_offset_north_hemi := longitudes
	vert_offset_north_equator := vert_offset_north_hemi + lonsp1 * half_latsn1
	vert_offset_cylinder := vert_offset_north_equator + lonsp1
	vert_offset_south_equator := if calc_middle {
		vert_offset_cylinder + lonsp1 * rings
	} else {
		vert_offset_cylinder
	}
	vert_offset_south_hemi := vert_offset_south_equator + lonsp1
	vert_offset_south_polar := vert_offset_south_hemi + lonsp1 * half_latsn2
	vert_offset_south_cap := vert_offset_south_polar + lonsp1

	vert_len := int(vert_offset_south_cap + longitudes)
	mut vs := [][3]f32{len: vert_len}
	mut vts := [][2]f32{len: vert_len}
	mut vns := [][3]f32{len: vert_len}

	to_theta := 2 * pi32 / f32(longitudes)
	to_phi := pi32 / f32(latitudes)
	to_tex_horizontal := 1 / f32(longitudes)
	to_tex_vertical := 1 / f32(half_lats)

	vt_aspect_ratio := match o.uv_profile {
		.aspect { radius / (2 * half_length + radius + radius) }
		.uniform { f32(half_lats) / f32(ringsp1 + latitudes) }
		.fixed { f32(1) / 3 }
	}
	vt_aspect_north := 1 - vt_aspect_ratio
	vt_aspect_south := vt_aspect_ratio

	mut theta_cartesian := []math.Vec2{len: int(longitudes)}
	mut rho_theta_cartesian := []math.Vec2{len: int(longitudes)}
	mut s_texture_cache := []f32{len: int(lonsp1)}

	for j in 0 .. int(longitudes) {
		jf := f32(j)
		s_texture_polar := 1 - ((jf + 0.5) * to_tex_horizontal)
		theta_cartesian[j] = math.vec2_from_angle(jf * to_theta)
		rho_theta_cartesian[j] = theta_cartesian[j].mul_scalar(radius)
		// North.
		vs[j] = [f32(0), summit, 0]!
		vts[j] = [s_texture_polar, 1]!
		vns[j] = [f32(0), 1, 0]!
		// South.
		idx := int(vert_offset_south_cap) + j
		vs[idx] = [f32(0), -summit, 0]!
		vts[idx] = [s_texture_polar, 0]!
		vns[idx] = [f32(0), -1, 0]!
	}

	// Equatorial vertices.
	for j in 0 .. int(lonsp1) {
		s_texture := 1 - f32(j) * to_tex_horizontal
		s_texture_cache[j] = s_texture
		j_mod := j % int(longitudes)
		tc := theta_cartesian[j_mod]
		rtc := rho_theta_cartesian[j_mod]
		idxn := int(vert_offset_north_equator) + j
		vs[idxn] = [rtc.x, half_length, -rtc.y]!
		vts[idxn] = [s_texture, vt_aspect_north]!
		vns[idxn] = [tc.x, 0, -tc.y]!
		idxs := int(vert_offset_south_equator) + j
		vs[idxs] = [rtc.x, -half_length, -rtc.y]!
		vts[idxs] = [s_texture, vt_aspect_south]!
		vns[idxs] = [tc.x, 0, -tc.y]!
	}

	// Hemisphere vertices.
	for i in u32(0) .. half_latsn1 {
		ip1f := f32(i) + 1
		phi := ip1f * to_phi
		sin_phi_south, cos_phi_south := ops.sin_cos(phi)
		// The hemispheres are symmetrical.
		cos_phi_north := sin_phi_south
		sin_phi_north := -cos_phi_south
		rho_cos_phi_north := radius * cos_phi_north
		rho_sin_phi_north := radius * sin_phi_north
		z_offset_north := half_length - rho_sin_phi_north
		rho_cos_phi_south := radius * cos_phi_south
		rho_sin_phi_south := radius * sin_phi_south
		z_offset_south := -half_length - rho_sin_phi_south

		t_tex_fac := ip1f * to_tex_vertical
		cmpl_tex_fac := 1 - t_tex_fac
		t_tex_north := cmpl_tex_fac + vt_aspect_north * t_tex_fac
		t_tex_south := cmpl_tex_fac * vt_aspect_south

		i_lonsp1 := i * lonsp1
		vert_curr_lat_north := vert_offset_north_hemi + i_lonsp1
		vert_curr_lat_south := vert_offset_south_hemi + i_lonsp1
		for j in 0 .. int(lonsp1) {
			s_texture := s_texture_cache[j]
			tc := theta_cartesian[j % int(longitudes)]
			idxn := int(vert_curr_lat_north) + j
			vs[idxn] = [rho_cos_phi_north * tc.x, z_offset_north, -rho_cos_phi_north * tc.y]!
			vts[idxn] = [s_texture, t_tex_north]!
			vns[idxn] = [cos_phi_north * tc.x, -sin_phi_north, -cos_phi_north * tc.y]!
			idxs := int(vert_curr_lat_south) + j
			vs[idxs] = [rho_cos_phi_south * tc.x, z_offset_south, -rho_cos_phi_south * tc.y]!
			vts[idxs] = [s_texture, t_tex_south]!
			vns[idxs] = [cos_phi_south * tc.x, -sin_phi_south, -cos_phi_south * tc.y]!
		}
	}

	// Cylinder vertices, excluding both equators.
	if calc_middle {
		to_fac := 1 / f32(ringsp1)
		mut idx_cyl_lat := int(vert_offset_cylinder)
		for h in u32(1) .. ringsp1 {
			fac := f32(h) * to_fac
			cmpl_fac := 1 - fac
			t_texture := cmpl_fac * vt_aspect_north + fac * vt_aspect_south
			z := half_length - 2 * half_length * fac
			for j in 0 .. int(lonsp1) {
				j_mod := j % int(longitudes)
				tc := theta_cartesian[j_mod]
				rtc := rho_theta_cartesian[j_mod]
				vs[idx_cyl_lat] = [rtc.x, z, -rtc.y]!
				vts[idx_cyl_lat] = [s_texture_cache[j], t_texture]!
				vns[idx_cyl_lat] = [tc.x, 0, -tc.y]!
				idx_cyl_lat++
			}
		}
	}

	// Triangle indices: stride 3 for polar triangles, 6 for quads.
	lons3 := longitudes * 3
	lons6 := longitudes * 6
	hemi_lons := half_latsn1 * lons6
	tri_offset_north_hemi := lons3
	tri_offset_cylinder := tri_offset_north_hemi + hemi_lons
	tri_offset_south_hemi := tri_offset_cylinder + ringsp1 * lons6
	tri_offset_south_cap := tri_offset_south_hemi + hemi_lons
	fs_len := tri_offset_south_cap + lons3
	mut tris := []u32{len: int(fs_len)}

	// Polar caps.
	mut k := 0
	mut m := int(tri_offset_south_cap)
	for i in u32(0) .. longitudes {
		tris[k] = i
		tris[k + 1] = vert_offset_north_hemi + i
		tris[k + 2] = vert_offset_north_hemi + i + 1
		tris[m] = vert_offset_south_cap + i
		tris[m + 1] = vert_offset_south_polar + i + 1
		tris[m + 2] = vert_offset_south_polar + i
		k += 3
		m += 3
	}

	// Hemispheres.
	k = int(tri_offset_north_hemi)
	m = int(tri_offset_south_hemi)
	for i in u32(0) .. half_latsn1 {
		i_lonsp1 := i * lonsp1
		vert_curr_lat_north := vert_offset_north_hemi + i_lonsp1
		vert_next_lat_north := vert_curr_lat_north + lonsp1
		vert_curr_lat_south := vert_offset_south_equator + i_lonsp1
		vert_next_lat_south := vert_curr_lat_south + lonsp1
		for j in u32(0) .. longitudes {
			north00 := vert_curr_lat_north + j
			north01 := vert_next_lat_north + j
			north11 := vert_next_lat_north + j + 1
			north10 := vert_curr_lat_north + j + 1
			tris[k] = north00
			tris[k + 1] = north11
			tris[k + 2] = north10
			tris[k + 3] = north00
			tris[k + 4] = north01
			tris[k + 5] = north11
			south00 := vert_curr_lat_south + j
			south01 := vert_next_lat_south + j
			south11 := vert_next_lat_south + j + 1
			south10 := vert_curr_lat_south + j + 1
			tris[m] = south00
			tris[m + 1] = south11
			tris[m + 2] = south10
			tris[m + 3] = south00
			tris[m + 4] = south01
			tris[m + 5] = south11
			k += 6
			m += 6
		}
	}

	// Cylinder.
	k = int(tri_offset_cylinder)
	for i in u32(0) .. ringsp1 {
		vert_curr_lat := vert_offset_north_equator + i * lonsp1
		vert_next_lat := vert_curr_lat + lonsp1
		for j in u32(0) .. longitudes {
			cy00 := vert_curr_lat + j
			cy01 := vert_next_lat + j
			cy11 := vert_next_lat + j + 1
			cy10 := vert_curr_lat + j + 1
			tris[k] = cy00
			tris[k + 1] = cy11
			tris[k + 2] = cy10
			tris[k + 3] = cy00
			tris[k + 4] = cy01
			tris[k + 5] = cy11
			k += 6
		}
	}
	return triangle_mesh(vs, vns, vts, tris)
}

// ConeAnchor is the point of the cone placed at the origin.
pub enum ConeAnchor {
	mid_point // halfway between tip and base
	tip       // the tip
	base      // the centre of the base
}

// ConeMeshOptions are the cone's vertices around its base and its anchor.
@[params]
pub struct ConeMeshOptions {
pub:
	resolution u32 = 32
	anchor     ConeAnchor
}

// cone meshes a cone along Y (Bevy's `ConeMeshBuilder`): the tip, the
// `resolution` lateral base vertices, then the `resolution` base-cap
// vertices. The tip's normal is zero on purpose, as in Bevy: it turns to
// NaN in the fragment shader and keeps the cone smooth without a crease.
pub fn cone(c shape.Cone, o ConeMeshOptions) Mesh {
	res := o.resolution
	half_height := c.height / 2
	num_vertices := int(res * 2 + 1)
	mut p := [][3]f32{cap: num_vertices}
	mut n := [][3]f32{cap: num_vertices}
	mut uv := [][2]f32{cap: num_vertices}
	mut idx := []u32{cap: int(res) * 6 - 6}
	// Tip; the UVs are polar, centred on the tip.
	p << [f32(0), half_height, 0]!
	n << [f32(0), 0, 0]!
	uv << [f32(0.5), 0.5]!
	normal_slope := c.radius / c.height
	normalization_factor := 1 / ops.sqrt(1 + normal_slope * normal_slope)
	step_theta := 2 * pi32 / f32(res)
	for segment in u32(0) .. res {
		sin, cos := ops.sin_cos(f32(segment) * step_theta)
		p << [c.radius * cos, -half_height, c.radius * sin]!
		n << [cos * normalization_factor, normal_slope * normalization_factor,
			sin * normalization_factor]!
		uv << [f32(0.5) + cos * 0.5, f32(0.5) + sin * 0.5]!
	}
	for j in u32(1) .. res {
		idx << [u32(0), j + 1, j]
	}
	idx << [u32(0), 1, res]
	// Base.
	index_offset := u32(p.len)
	for i in u32(0) .. res {
		sin, cos := ops.sin_cos(f32(i) * step_theta)
		p << [cos * c.radius, -half_height, sin * c.radius]!
		n << [f32(0), -1, 0]!
		uv << [f32(0.5) * (cos + 1), 1 - f32(0.5) * (sin + 1)]!
	}
	for i in u32(1) .. res - 1 {
		idx << [index_offset, index_offset + i, index_offset + i + 1]
	}
	match o.anchor {
		.tip { shift_y(mut p, -half_height) }
		.base { shift_y(mut p, half_height) }
		.mid_point {}
	}
	return triangle_mesh(p, n, uv, idx)
}

// ConicalFrustumMeshOptions are the frustum's vertices around its rims and
// its height segments.
@[params]
pub struct ConicalFrustumMeshOptions {
pub:
	resolution u32 = 32
	segments   u32 = 1
}

// conical_frustum meshes a conical frustum along Y (Bevy's
// `ConicalFrustumMeshBuilder`): the lateral rings, then the top and bottom
// caps, laid out like `cylinder`.
pub fn conical_frustum(f shape.ConicalFrustum, o ConicalFrustumMeshOptions) Mesh {
	res := o.resolution
	segs := o.segments
	half_height := f.height / 2
	num_rings := segs + 1
	num_vertices := int(res * 2 + num_rings * (res + 1))
	mut p := [][3]f32{cap: num_vertices}
	mut n := [][3]f32{cap: num_vertices}
	mut uv := [][2]f32{cap: num_vertices}
	mut idx := []u32{}
	step_theta := 2 * pi32 / f32(res)
	step_y := f.height / f32(segs)
	step_radius := (f.radius_top - f.radius_bottom) / f32(segs)
	slope := (f.radius_bottom - f.radius_top) / f.height
	for ring in u32(0) .. num_rings {
		y := -half_height + f32(ring) * step_y
		radius := f.radius_bottom + f32(ring) * step_radius
		for segment in u32(0) .. res + 1 {
			sin, cos := ops.sin_cos(f32(segment) * step_theta)
			p << [radius * cos, y, radius * sin]!
			n << arr3(math.Vec3{cos, slope, sin}.normalize())
			uv << [f32(segment) / f32(res), f32(ring) / f32(segs)]!
		}
	}
	lateral_indices(res, segs, mut idx)
	build_cap(true, f.radius_top, half_height, res, mut p, mut n, mut uv, mut idx)
	build_cap(false, f.radius_bottom, half_height, res, mut p, mut n, mut uv, mut idx)
	return triangle_mesh(p, n, uv, idx)
}

// TorusMeshOptions are the torus's vertices around the tube
// (`minor_resolution`) and around the ring (`major_resolution`), and the
// swept angle range in radians (Bevy's `angle_range`), a full turn by
// default.
@[params]
pub struct TorusMeshOptions {
pub:
	minor_resolution u32 = 24
	major_resolution u32 = 32
	angle_start      f32
	angle_end        f32 = 2 * f32(vmath.pi)
}

// torus meshes a torus in the XZ plane (Bevy's `TorusMeshBuilder`):
// `major_resolution + 1` rings of `minor_resolution + 1` vertices.
pub fn torus(t shape.Torus, o TorusMeshOptions) Mesh {
	major := o.major_resolution
	minor := o.minor_resolution
	n_vertices := int((major + 1) * (minor + 1))
	mut p := [][3]f32{cap: n_vertices}
	mut n := [][3]f32{cap: n_vertices}
	mut uv := [][2]f32{cap: n_vertices}
	segment_stride := (o.angle_end - o.angle_start) / f32(major)
	side_stride := 2 * pi32 / f32(minor)
	for segment in u32(0) .. major + 1 {
		theta := o.angle_start + segment_stride * f32(segment)
		for side in u32(0) .. minor + 1 {
			phi := side_stride * f32(side)
			sin_theta, cos_theta := ops.sin_cos(theta)
			sin_phi, cos_phi := ops.sin_cos(phi)
			radius := t.major_radius + t.minor_radius * cos_phi
			position := math.Vec3{cos_theta * radius, t.minor_radius * sin_phi, sin_theta * radius}
			center := math.Vec3{t.major_radius * cos_theta, 0, t.major_radius * sin_theta}
			p << arr3(position)
			n << arr3((position - center).normalize())
			uv << [f32(segment) / f32(major), f32(side) / f32(minor)]!
		}
	}
	mut idx := []u32{cap: int(major * minor) * 6}
	per_row := minor + 1
	for segment in u32(0) .. major {
		for side in u32(0) .. minor {
			lt := side + segment * per_row
			rt := (side + 1) + segment * per_row
			lb := side + (segment + 1) * per_row
			rb := (side + 1) + (segment + 1) * per_row
			idx << [lt, rt, lb, rt, rb, lb]
		}
	}
	return triangle_mesh(p, n, uv, idx)
}

// tetrahedron meshes a tetrahedron as four unshared faces with flat normals
// facing outward, each UV-mapped like a `Triangle3d` (Bevy's
// `TetrahedronMeshBuilder`).
pub fn tetrahedron(t shape.Tetrahedron) Mesh {
	mut faces := t.faces()
	// A negatively oriented tetrahedron's faces point inward; flip them.
	if vmath.f32_bits(t.signed_volume()) >> 31 == 1 {
		for mut f in faces {
			f.reverse()
		}
	}
	mut p := [][3]f32{cap: 12}
	mut n := [][3]f32{cap: 12}
	mut uv := [][2]f32{cap: 12}
	for face in faces {
		for v in face.vertices {
			p << arr3(v)
		}
		nrm := triangle_normal_vec(face)
		n << [nrm, nrm, nrm]
		for c in triangle_uv_coords(face) {
			uv << c
		}
	}
	return triangle_mesh(p, n, uv, []u32{len: 12, init: u32(index)})
}

// segment3d meshes a segment as a line list (Bevy's
// `Segment3dMeshBuilder`).
pub fn segment3d(s shape.Segment3d) Mesh {
	return line_mesh([arr3(s.vertices[0]), arr3(s.vertices[1])], [u32(0), 1])
}

// polyline3d meshes a polyline as a line list (Bevy's
// `Polyline3dMeshBuilder`).
pub fn polyline3d(pl shape.Polyline3d) Mesh {
	p := pl.vertices.map(arr3(it))
	return line_mesh(p, polyline_indices(pl.vertices.len))
}
