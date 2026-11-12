# volery.pkg.shape

Bevy 0.20's `bevy_shape`: 2D and 3D primitives, measurements, bounding volumes, ray and volume casts, `ViewFrustum`, `HalfSpace`, polygon simplicity and shape sampling. Spec: [Phase 1](../../docs/phases/phase-01-foundation-libraries.md) §3.4. Reference: `.ref/bevy/crates/bevy_shape/src/`.

```sh
v -W -cc cc test shape                          # tools/check.vsh builds shape's tests with cc
v -W -cc cc -d volery_scalar_math test shape    # and again without assembly
```

| Path | What | Bevy |
|---|---|---|
| `shape.v` | `WindingOrder`, `Measured2d`, `Measured3d`, Rust's f32 constants and helpers | `lib.rs` |
| `dim2.v` | 2D primitives and their measurements | `dim2.rs` |
| `inset.v` | `inset` and `to_ring` per primitive | `inset.rs`, `dim2.rs` (`ToRing`) |
| `polygon.v` | `is_polygon_simple` (Shamos–Hoey) | `polygon.rs` |
| `dim3.v` | 3D primitives, their measurements, `Extrusion[T]` | `dim3.rs` |
| `ray.v` | `Ray2d`, `Ray3d` | `ray.rs` |
| `bounded2d.v` | `Aabb2d`, `BoundingCircle`, the `Bounded2d` interface | `bounding/bounded2d/mod.rs`, `bounding/mod.rs` |
| `bounded2d_impls.v` | `aabb_2d` / `bounding_circle` for every 2D primitive | `bounding/bounded2d/primitive_impls.rs` |
| `raycast2d.v` | `RayCast2d`, `AabbCast2d`, `BoundingCircleCast` | `bounding/raycast2d.rs` |
| `bounded3d.v` | `Aabb3d`, `BoundingSphere`, the `Bounded3d` interface | `bounding/bounded3d/mod.rs` |
| `bounded3d_impls.v` | `aabb_3d` / `bounding_sphere` for every 3D primitive Bevy bounds | `bounding/bounded3d/primitive_impls.rs` |
| `bounded3d_extrusion.v` | `BoundedExtrusion`, extrusion bounds for the 2D primitives, `Extrusion[T]` as `Bounded3d` | `bounding/bounded3d/extrusion.rs` |
| `raycast3d.v` | `RayCast3d`, `AabbCast3d`, `BoundingSphereCast` | `bounding/raycast3d.rs` |
| `frustum.v` | `HalfSpace`, `ViewFrustum` | `half_space.rs`, `view_frustum.rs` |
| `sampling.v` | `sample_interior` / `sample_boundary` for every primitive Bevy samples, `ShapeSample2d` / `ShapeSample3d`, the `interior_dist` / `boundary_dist` wrappers, rand's sampling helpers | `sampling/shape_sampling.rs` |
| `mesh_sampling.v` | `UniformMeshSampler`, `WeightedAliasIndex` (Walker/Vose alias table), `WeightedError` | `sampling/mesh_sampling.rs`, `rand_distr`'s `weighted_alias.rs` |

## Conventions

- **Each primitive is a struct with methods.** Bevy's traits become methods with the same names on every type that implements them: `area()` and `perimeter()` (`Measured2d`), `area()` and `volume()` (`Measured3d`), both also V interfaces for heterogeneous lists; `inset(distance)` (`Inset`), `to_ring(thickness)` (`ToRing`). `Primitive2d` and `Primitive3d` are marker traits in Bevy and have no V counterpart; sum types will exist where heterogeneous lists need them (spec §3.4).
- **Field defaults are Bevy's `Default`:** `Circle{}` has radius 0.5, `RegularPolygon{}` is a hexagon of circumradius 0.5, and so on (tested).
- **Constructors are module functions named after the type,** as in `volery.pkg.math`: `Circle::new(r)` is `circle(r)`, `Arc2d::from_degrees(r, a)` is `arc2d_from_degrees(r, a)`, `ConvexPolygon::new(v)` is `convex_polygon(v) !ConvexPolygon`. `From` and `TryFrom` impls are `circular_sector_from_arc`, `polygon_from_convex`, `Polygon.to_convex_polygon()`.
- **Errors** follow `volery.pkg.math`'s pattern: `ConvexPolygonError` embeds `Error`, has a `kind` (`.concave`) and Bevy's message. `Segment2d.try_direction()` and friends return `math.InvalidDirectionError`; the panicking forms (`direction()`) panic with Bevy's messages.
- **Arithmetic follows Bevy's operation order** with `volery.pkg.math.ops` (the pure-V libm), so values match Bevy built with `libm` bit for bit: the ported tests' exact `assert_eq!` values (`28.274334`, `98.34887`, …) hold without tolerance.

## Parity notes and divergences

### 2D primitives, polygon simplicity, inset (T7a)

- **Coverage:** every type and method of `dim2.rs` (`Circle`, `Arc2d`, `CircularSector`, `CircularSegment`, `Ellipse`, `Annulus`, `Rhombus`, `Plane2d`, `Line2d`, `Segment2d`, `Polyline2d`, `Triangle2d`, `Rectangle`, `Polygon`, `ConvexPolygon`, `RegularPolygon`, `Capsule2d`, `Ring[P]`), `inset.rs` and `polygon.rs`, checked by script against Bevy's sources. `Ray2d` comes forward from T7b because `Segment2d.from_ray_and_length` needs it.
- **`Ring[P]`** is a V generic: `ring_from_primitive_and_thickness[P]` calls `P.inset`, and `area` / `perimeter` call `P`'s, so a ring of a type without them fails to compile when used, as Bevy's trait bounds would.
- **`RegularPolygon.vertices(rotation)`** returns an array rather than an iterator.
- **`Segment2d.transformed`** takes an `Isometry2d` (Bevy's `impl Into<Isometry2d>`).
- **`Polygon`, `Polyline2d` and `ConvexPolygon`** copy the vertex array they are given.
- **Triangle inset of a clockwise triangle grows it,** as in Bevy: `find_inset_point` divides by the sine of a signed half angle (`angle_to`, `inset.rs:31`), so the offset changes sign with the winding order. Ported as is and pinned by `test_inset_clockwise_triangle_grows_as_in_bevy`.
- **The polygon sweep line keeps Bevy's `BTreeMap` behaviour.** Bevy's key order compares only `left.y`, then `right.y`, so two edges at the same heights are one key: the map keeps the first edge's key and replaces its value. `polygon.v` reproduces this with a sorted array (and Rust's stable event sort with an insertion index), so degenerate inputs give Bevy's answer.
- **Tests:** `dim2_test.v` ports all 22 tests of `dim2.rs` (5 in `arc_tests`, 17 in `tests`) with Bevy's names, values and `approx` tolerances, plus 5 of our own (defaults, `Segment2d` constructors and transforms, `Polyline2d`, `ConvexPolygon` and its error, the `Measured2d` interface). `polygon_test.v` ports both `polygon.rs` tests plus equal-height edges, a bow-tie and `total_cmp`. `ray_test.v` ports `intersect_plane_2d`. `inset.rs` has no tests; `inset_test.v` checks that an inset by `d` lowers the inradius by exactly `d` for each primitive, and the ring measurements.
- **Not ported:** `Reflect` and `serde` derives.

### 3D primitives, `Extrusion`, `Ray3d` (T7b)

- **Coverage:** every type and method of `dim3.rs` (`Sphere`, `Plane3d`, `InfinitePlane3d`, `Line3d`, `Segment3d`, `Polyline3d`, `Cuboid`, `Cylinder`, `Capsule3d`, `Cone`, `ConicalFrustum`, `TorusKind`, `Torus`, `Triangle3d`, `Tetrahedron`, `Extrusion[T]`) and `Ray3d` from `ray.rs`, checked by script against Bevy's sources. `Default` impls are field defaults (tested), `FromIterator` is `polyline3d(vertices)`, and `Segment3d`'s `From<[Vec3; 2]>` / `From<(Vec3, Vec3)>` are `Segment3d{[a, b]!}` / `segment3d(a, b)`.
- **`impl Into<Isometry3d>` parameters take an `Isometry3d`** (`InfinitePlane3d.signed_distance` / `project_point`, `Segment3d.transformed`), as T7a's `Segment2d.transformed` does; a translation is `math.isometry3d_from_translation(v.to_vec3a())`. `Isometry3d` works in `Vec3A`, so `Segment3d.transformed` converts the endpoints with `to_vec3a()` / `to_vec3()`.
- **`InfinitePlane3d::new<T: TryInto<Dir3>>`** is `infinite_plane3d(normal Vec3)`, which panics as Bevy's `expect` does; with a `Dir3` there is nothing to check, so it is a literal, `InfinitePlane3d{normal: d}`.
- **`Triangle3d.largest_side()`** returns two values rather than a tuple; `Tetrahedron.faces()` returns a fixed array `[4]Triangle3d`.
- **`Extrusion[T]`** is a V generic: `area()` / `volume()` call `T`'s `area()` / `perimeter()` when `T` is `Measured2d` (Bevy's bound). V instantiates every method of a generic struct it uses, so since T8b (which needs `Extrusion[Polyline2d]`, bounded but not measured) an extrusion of a shape without measurements compiles and its `area()` / `volume()` panic, where Rust rejects the call at compile time.
- **`ConicalFrustum`** has no constructor in Bevy; use a struct literal.
- **Arithmetic follows Bevy's operation order,** so every exact `assert_eq!` in `dim3.rs` holds without tolerance (`201.06193`, `268.08257`, `85.345`, `101.05296`, `19.251068`, `107.8808`, the triangle normal `[-0.04134491, -0.4134491, 0.90958804]`, …).
- **Tests:** `dim3_test.v` ports all 16 tests of `dim3.rs` with Bevy's names, values and `approx` tolerances, plus 6 of our own (defaults, `Segment3d` constructors and transforms, `Polyline3d`, `Cuboid` constructors and `Plane3d`, outward `Tetrahedron` faces, the `Measured3d` interface). `ray_test.v` ports `intersect_plane_3d` and checks the point form.

### 2D bounding volumes and casts (T8a)

- **Coverage:** every public item of `bounding/bounded2d/mod.rs`, `bounded2d/primitive_impls.rs` and `raycast2d.rs`, checked by script against Bevy's sources: `Aabb2d`, `BoundingCircle`, `RayCast2d`, `AabbCast2d`, `BoundingCircleCast`, and `aabb_2d` / `bounding_circle` for all 18 types Bevy implements `Bounded2d` for (`Ring[P]` included, through `P`'s).
- **Bevy's bounding traits in V:**
  - **`Bounded2d`** is a V interface (`aabb_2d(Isometry2d) Aabb2d`, `bounding_circle(Isometry2d) BoundingCircle`), as `Measured2d` is, so heterogeneous lists of shapes work; every 2D primitive satisfies it (tested).
  - **`BoundingVolume`** has associated types (`HalfSize` is `Vec2` for a box and `f32` for a circle; `Translation`, `Rotation`), which a V interface cannot express. Its methods are methods with Bevy's names on each volume: `center`, `half_size`, `visible_area`, `contains`, `merge`, `grow`, `shrink`, `scale_around_center`, `transformed_by` / `transform_by`, `translated_by` / `translate_by`, `rotated_by` / `rotate_by`. `BoundingCircle` has both the field `center` and Bevy's `center()`.
  - **`IntersectsVolume<V>`** is implemented several times per type, and V cannot overload a method by argument type, so it is `intersects_aabb(Aabb2d)` and `intersects_circle(BoundingCircle)` on each volume and cast (T8b adds the 3D forms).
- **Constructors:** `Aabb2d::new(center, half_size)` is `aabb2d(…)`, `BoundingCircle::new` is `bounding_circle(center, radius)`, `from_point_cloud` is `aabb2d_from_point_cloud(isometry, points)` / `bounding_circle_from_point_cloud`, `RayCast2d::new` / `from_ray` are `ray_cast2d` / `ray_cast2d_from_ray`, likewise `aabb_cast2d*` and `bounding_circle_cast*`. `RayCast2d`'s cached reciprocal direction is private, as in Bevy (`direction_recip()`).
- **Parameters:** `impl Into<Rot2>` takes a `Rot2` (Bevy's tests pass an angle; ours `math.rot2_radians(a)`), `impl Into<HalfSize>` takes the half-size type, `impl Into<Isometry2d>` an `Isometry2d`.
- **Debug checks:** Bevy's `debug_assert!`s (non-negative half-sizes and radii, `grow`/`shrink` keeping `min <= max`) run in non-`-prod` builds, as in `volery.pkg.math`.
- **NaN handling:** the slab test and the triangle's box use Rust's NaN-ignoring `f32::max`/`min` (`fmax`/`fmin`), so a ray parallel to an axis, whose reciprocal direction is infinite, gives NaN times on that axis that are dropped (spec §3.4; tested). Vector `min`/`max` keep glam's rule, as Bevy's do.
- **Bevy's exact comparisons kept:** `Plane2d`'s box tests the rotated normal against the axes with `==`, so a quarter turn of +Y (not exactly -X in f32) gives an unbounded box (tested).
- **Arithmetic follows Bevy's operation order,** so every exact `assert_eq!` holds without tolerance (`1.2928932`, `0.29289323`, `1.0606601`, `hypot(2, 2)` corners, …).
- **Tests:** `bounded2d_test.v` ports all 24 tests of `bounded2d/mod.rs` (13 in `aabb2d_tests`, 11 in `bounding_circle_tests`), names prefixed `aabb2d_` / `bounding_circle_` because the two modules reuse names, plus 2 of our own (the volume methods Bevy's tests do not reach, point clouds, `center()`). `bounded2d_impls_test.v` ports all 16 of `primitive_impls.rs` (prefixed `bounded2d_`), plus 1 that puts every primitive in a `[]Bounded2d` and checks `ConvexPolygon`, `Ring`, whole-circle arcs and the plane comparison. `raycast2d_test.v` ports all 8 of `raycast2d.rs`, plus 1 for the cached reciprocal and an axis-parallel ray along a box edge.
- **Not ported:** `Reflect` / `serde` derives and `Debug` output.

### 3D bounding volumes, casts, `ViewFrustum`, `HalfSpace` (T8b)

In Bevy 0.20 this code is in `crates/bevy_shape/src/bounding/` (`bounded3d/mod.rs`, `bounded3d/primitive_impls.rs`, `bounded3d/extrusion.rs`, `raycast3d.rs`) and `crates/bevy_shape/src/` (`half_space.rs`, `view_frustum.rs`).

- **Coverage:** every public item of those files, checked by script against Bevy's sources: `Aabb3d`, `BoundingSphere`, `Bounded3d`, `BoundedExtrusion`, `RayCast3d`, `AabbCast3d`, `BoundingSphereCast`, `HalfSpace`, `ViewFrustum`, and `aabb_3d` / `bounding_sphere` for the 12 primitives Bevy bounds (`Sphere`, `InfinitePlane3d`, `Line3d`, `Segment3d`, `Polyline3d`, `Cuboid`, `Cylinder`, `Capsule3d`, `Cone`, `ConicalFrustum`, `Torus`, `Triangle3d`) and for `Extrusion[T]` of the 10 shapes Bevy implements `BoundedExtrusion` for (`Circle`, `Ellipse`, `Line2d`, `Segment2d`, `Polyline2d`, `Triangle2d`, `Rectangle`, `Polygon`, `RegularPolygon`, `Capsule2d`) and rings of them. As in Bevy, `Plane3d` and `Tetrahedron` have no bounds.
- **The bounding traits follow T8a:** `Bounded3d` is a V interface (every bounded primitive and `Extrusion[Circle]`, `Extrusion[Ring[Circle]]` satisfy it; tested); `BoundingVolume`'s methods are methods with Bevy's names on each volume (`Aabb3d`'s half-size is a `Vec3A`, `BoundingSphere`'s an `f32`; rotations are `Quat`, translations `Vec3A`); `IntersectsVolume` is `intersects_aabb(Aabb3d)` / `intersects_sphere(BoundingSphere)`.
- **`BoundedExtrusion`** is a V interface with Bevy's two methods; each of the 10 shapes and `Ring[P]` has them. Bevy's default methods are public functions over any `Bounded2d`, `bounded_extrusion_aabb_3d(shape, half_depth, isometry)` and `bounded_extrusion_bounding_sphere(…)`, so a shape of your own gets extrusion bounds by adding the two methods and calling them. None of Bevy's shapes uses the default box; a test checks it agrees with the circle, rectangle and triangle overrides within 1e-5.
- **Bounds only where Bevy has them, checked at compile time, enforced at run time:** Rust implements `Bounded3d` for `Extrusion<T>` only when `T: BoundedExtrusion`, and `BoundedExtrusion` for `Ring<T>` only when `T` is. V instantiates every method of a generic struct it uses (a `Ring[Rhombus]` exists for insetting), so these methods pick their body with `$if T is BoundedExtrusion` and otherwise panic when called. The same applies to `Extrusion[T].area()` / `volume()` and `Measured2d` (T7b note above).
- **Everything is in `Vec3A`,** as Bevy's volumes are. Bevy's `impl Into<Vec3A>` / `impl Into<Dir3A>` parameters take a `Vec3A` / `Dir3A` (`v.to_vec3a()`, `d.to_dir3a()`), and point clouds are `[]Vec3A`; `ray_cast3d_from_ray` and friends convert a `Ray3d` (`Vec3`, `Dir3`). `impl Into<Isometry3d>` takes an `Isometry3d` (Bevy's tests pass a bare translation or rotation; ours `math.isometry3d_from_translation(…)` / `math.isometry3d(…)`).
- **Constructors:** `aabb3d(center, half_size)`, `aabb3d_from_min_max`, `aabb3d_from_point_cloud(isometry, points)`, `aabb3d_from_cuboid` (Bevy's `From<Cuboid>`), `bounding_sphere(center, radius)`, `bounding_sphere_from_point_cloud`, `ray_cast3d` / `ray_cast3d_from_ray`, `aabb_cast3d*`, `bounding_sphere_cast*`, `half_space(normal_d)` (normalizes, as Bevy's `new`), `view_frustum_from_clip_from_world` / `…_custom_far`; `HalfSpace::intersection_point` is `half_space_intersection_point(a, b, c)`; `ViewFrustum::NEAR_PLANE_IDX` / `FAR_PLANE_IDX` are `view_frustum_near_plane_idx` / `view_frustum_far_plane_idx`. `RayCast3d`'s fields are read-only (`pub:`) because the cached reciprocal must match the direction; Bevy's are public and mutable.
- **NaN handling:** `RayCast3d.aabb_intersection_at` uses Rust's NaN-ignoring `f32::max`/`min` over the three slab times (spec §3.4, `raycast3d.rs:61-64`), so a ray parallel to an axis through a box face works (tested).
- **`ViewFrustum.corners()` returns `?[]math.Vec3`** (always 8 corners) where Bevy returns `Option<[Vec3; 8]>`: V miscompiles `x := f() or { … }` when `f` returns an option of a fixed array of a generic struct instance such as `math.Vec3` (the C assigns the array to one element). Pinned in `spikes/v_capabilities/compile_test.v` (`test_option_of_fixed_array_of_generic_struct_or_block_fails`); `if x := f()` and `== none` work.
- **Bevy behaviour kept:** `BoundingSphere.closest_point` measures the direction to an outside point from the origin, not the center (exact only for spheres at the origin, as Bevy's tests use); `Triangle3d.bounding_sphere` applies only the isometry's translation, not its rotation; `InfinitePlane3d`'s box compares the rotated normal to the axes with `==`.
- **Zero values:** `HalfSpace{}` and `ViewFrustum{}` are Bevy's `Default` (all zeros); `HalfSpace`'s field is private, as in Bevy.
- **Arithmetic follows Bevy's operation order,** so every exact `assert_eq!` holds without tolerance (`1.0606601`, `1.2884705`, the rotated ellipse extrusion `[2.709784, 1.3801551, 2.436141]`, the 7-gon `[1.9498558, 2.7584014, 2.7584019]`, `10.111875`, …).
- **Tests:** `bounded3d_test.v` ports all 24 tests of `bounded3d/mod.rs` (13 `aabb3d_tests`, 11 `bounding_sphere_tests`; names prefixed), plus 1 of our own (constructors, conversions, point clouds). `bounded3d_impls_test.v` ports all 13 of `primitive_impls.rs` (prefixed `bounded3d_`) and all 10 of `extrusion.rs` (prefixed `extrusion_`), plus 4 (the `Bounded3d` interface over every bounded shape, ring extrusions, the default box against the overrides, an extrusion without bounds still compiling). `raycast3d_test.v` ports all 8 of `raycast3d.rs`, plus 1 (an axis-parallel ray, the `from_ray` constructors). `frustum_test.v` ports all 4 of `view_frustum.rs` and the 1 of `half_space.rs`, plus 2 (normalization and accessors; a reverse-Z perspective frustum and a custom far plane). All pass with and without assembly.
- **Not ported:** `Reflect` / `serde` derives and `Debug` output.

### Sampling (T9)

- **Coverage:** every `ShapeSample` impl of `sampling/shape_sampling.rs` (`Circle`, `CircularSector`, `Annulus`, `Rhombus`, `Rectangle`, `Triangle2d`, `Capsule2d`, `Sphere`, `Cuboid`, `Triangle3d`, `Tetrahedron`, `Cylinder`, `Capsule3d`, `Extrusion[T]`) and `UniformMeshSampler` from `sampling/mesh_sampling.rs`, each method with Bevy's arithmetic and the same order of random draws.
- **Randomness is vlib's `rand.PRNG` interface** (spec §3.4): `c.sample_interior(mut rng)` takes any vlib generator (`rand.wyrand`, `rand.pcg32`, …) seeded however the caller likes. Rust's `rand` 0.10 calls Bevy makes are private helpers with rand's algorithms: `random_range(a..b)` and `a..=b` (`u * (b - a) + a`, u from the top 23 bits of a u32), `random_bool(p)` (Bernoulli, `u64 < p * 2^64`), `random::<bool>()` (the top bit of a u32), `WeightedIndex` (cumulative weights, `Uniform::new(0, total)` with rand's shrunken scale, `partition_point`), and `rand_distr`'s `WeightedAliasIndex` (Vose's method with its LIFO lists, pairwise weight sum and clamping). Sequences differ from Rust's generators (ChaCha8 in Bevy's tests), so the same seed does not give Bevy's points.
- **Traits:** `ShapeSample` is two V interfaces, `ShapeSample2d` (`Vec2`) and `ShapeSample3d` (`Vec3`), because its output is an associated type. `interior_dist()` / `boundary_dist()` are `interior_dist_2d(shape)`, `boundary_dist_2d`, `interior_dist_3d`, `boundary_dist_3d`, returning `InteriorOf2d[T]` and friends with `sample(mut rng)` and `sample_iter(mut rng, n)` (Rust's `sample_iter(rng).take(n)`; iterators are arrays, as in `curve`).
- **`Extrusion[T]`** samples when `T` is a `ShapeSample2d` (and, for the boundary, `Measured2d`); for other base shapes the methods compile and panic, as T8b's extrusion bounds do (Bevy rejects them at compile time).
- **`UniformMeshSampler`:** `uniform_mesh_sampler(triangles) !UniformMeshSampler` (Bevy's `try_new`), `sample`, `sample_iter`. Errors are `WeightedError` with `rand_distr`'s kinds and messages (`.invalid_input`, `.invalid_weight`, `.insufficient_non_zero`; `.overflow` exists for parity but is integer-only in `rand_distr`). The alias table is public as `weighted_alias_index(weights)`.
- **Panics as in Bevy:** an empty range (`random_range(a..a)`, e.g. sampling an `Extrusion` of depth 0 or the arc of a `CircularSector` with half-angle 0) panics with rand's "cannot sample empty range"; an invalid probability panics with rand's `p=… is outside range [0.0, 1.0]`. Shapes without area or volume return the origin (or vertex) where Bevy does.
- **Not provided here:** `bevy_math`'s `sampling/standard.rs` (random `Dir2`, `Dir3`, `Dir3A`, `Rot2`, `Quat` through `StandardUniform` / `FromRng`), which belongs to `volery.pkg.math` and no Phase 1 task lists.
- **Tests (`sampling_test.v`, 27):** Bevy's `circle_interior_sampling` and `circle_boundary_sampling` with the same setup (5000 points, Bevy's boxes and wedges), each count checked against its expected value within 5 standard deviations instead of ChaCha8's exact counts (Bevy's own counts pass the same check). Our own: rand's helpers (ranges, the shrunken uniform scale, Bernoulli, sign bit, `WeightedIndex`, the alias table and its errors), then for every shape that each sample lies in or on it and that the shares a uniform sampler implies hold (inner disk a quarter, inner ball an eighth, Archimedes' uniform z, sides and faces by length and area, caps against sides, centroids as means), the interfaces, the distribution wrappers (Bevy's doc example) and `UniformMeshSampler` (Bevy's tetrahedron example, faces by area, its errors). Seeds are fixed, so runs are repeatable; all pass with and without assembly.

## Benchmark (T17)

`v run tools/bench.vsh shape` (`bench/raycast.v`): the `Aabb3d` ray slab test of the spec §6 set, `RayCast3d.aabb_intersection_at` with `-prod -nocache`, best of 9, Apple M4, 2026-11-12. The same with and without assembly (the test has no square root).

| Operation | ms |
|---|---|
| 1 ray × 1M boxes | 5.7–7.1 |
| 1M rays × 1 box (a fifth of them parallel to the y–z plane) | 5.8–7.8 |

Not vectorised: each box is one out-of-line call (the function returns `?f32`), with scalar arithmetic and branch-free selects for Rust's NaN-ignoring `max`/`min`. Revisit with Phase 9's picking benchmarks.
