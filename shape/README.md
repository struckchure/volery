# volery.shape

Bevy 0.20's `bevy_shape`: 2D and 3D primitives, measurements, bounding volumes, ray and volume casts, `ViewFrustum`, `HalfSpace`, polygon simplicity and shape sampling. Spec: [Phase 1](../docs/phases/phase-01-foundation-libraries.md) §3.4. Reference: `.ref/bevy/crates/bevy_shape/src/`.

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

## Conventions

- **Each primitive is a struct with methods.** Bevy's traits become methods with the same names on every type that implements them: `area()` and `perimeter()` (`Measured2d`), `area()` and `volume()` (`Measured3d`), both also V interfaces for heterogeneous lists; `inset(distance)` (`Inset`), `to_ring(thickness)` (`ToRing`). `Primitive2d` and `Primitive3d` are marker traits in Bevy and have no V counterpart; sum types will exist where heterogeneous lists need them (spec §3.4).
- **Field defaults are Bevy's `Default`:** `Circle{}` has radius 0.5, `RegularPolygon{}` is a hexagon of circumradius 0.5, and so on (tested).
- **Constructors are module functions named after the type,** as in `volery.math`: `Circle::new(r)` is `circle(r)`, `Arc2d::from_degrees(r, a)` is `arc2d_from_degrees(r, a)`, `ConvexPolygon::new(v)` is `convex_polygon(v) !ConvexPolygon`. `From` and `TryFrom` impls are `circular_sector_from_arc`, `polygon_from_convex`, `Polygon.to_convex_polygon()`.
- **Errors** follow `volery.math`'s pattern: `ConvexPolygonError` embeds `Error`, has a `kind` (`.concave`) and Bevy's message. `Segment2d.try_direction()` and friends return `math.InvalidDirectionError`; the panicking forms (`direction()`) panic with Bevy's messages.
- **Arithmetic follows Bevy's operation order** with `volery.math.ops` (the pure-V libm), so values match Bevy built with `libm` bit for bit: the ported tests' exact `assert_eq!` values (`28.274334`, `98.34887`, …) hold without tolerance.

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
- **`Extrusion[T]`** is a V generic: `area()` / `volume()` call `T`'s `area()` / `perimeter()`, so an extrusion of a type without them fails to compile when used, as Bevy's `Measured2d` bound does.
- **`ConicalFrustum`** has no constructor in Bevy; use a struct literal.
- **Arithmetic follows Bevy's operation order,** so every exact `assert_eq!` in `dim3.rs` holds without tolerance (`201.06193`, `268.08257`, `85.345`, `101.05296`, `19.251068`, `107.8808`, the triangle normal `[-0.04134491, -0.4134491, 0.90958804]`, …).
- **Tests:** `dim3_test.v` ports all 16 tests of `dim3.rs` with Bevy's names, values and `approx` tolerances, plus 6 of our own (defaults, `Segment3d` constructors and transforms, `Polyline3d`, `Cuboid` constructors and `Plane3d`, outward `Tetrahedron` faces, the `Measured3d` interface). `ray_test.v` ports `intersect_plane_3d` and checks the point form.
