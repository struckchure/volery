# Light data, CPU clustering and shadow mathematics

This module has no renderer or GPU API. Its public light structs are physical
descriptions for consumption by the renderer. Renderer integration and the
optional light-gizmo bridge are separate integration slices, not dependencies
of this module.

## Light data

- Point and spot defaults: white, 1,000,000 lumens, 20 m range, zero emitter
  radius, shadows disabled. A point with nonzero radius describes a spherical
  area emitter; the radius does not increase its influence range.
- Directional default: white, 10,000 lux. Direction is local -Z.
- Global/per-view ambient defaults: white, 80 cd/m².
- Shadow flags/biases and participation markers store intent only.
- Soft shadows (PCSS, T11o) as in Bevy: `DirectionalLight.soft_shadow_size`
  (an optional light size, `none` by default) and, for point and spot lights,
  `soft_shadows_enabled`, which sizes the penumbra by `radius`.
- Point **and spot** intensity converts with `lumens / (4*pi)`, before exposure.
  Spot intensity is Bevy's isotropic-equivalent flux, not cone-integrated flux.
- Spot cone scale/offset validates `0 <= inner <= outer < pi/2`, with a `1e-4`
  denominator floor for equal/nearly equal angles.
- `RectLight` (Bevy's, Phase 11 T11n): a width x height rectangle in the
  local XY plane facing local -Z; white, 1,000,000 lumens over the whole area,
  20 m range, 1 x 1 m. No shadows. Clustered by its range sphere
  (`RectLight.cluster_bounds`); `pbr` shades it with the LTC tables.
- `IrradianceVolume` (T11t): voxels (a 3D image in Bevy's ambient-cube
  layout), intensity, `affects_lightmapped_meshes`; requires `LightProbe`.
- `LightProbe` (falloff) and `ParallaxCorrection` (`none`, `auto`, `custom`
  bounds), Bevy's `bevy_light::probe` (T11s); `light_probe_weight` is Bevy's
  falloff ramp.
- `TransmittedShadowReceiver` (T11q): shadows on the transmitted lobe of
  materials with diffuse transmission.
- Light textures (T11p): `PointLightTexture` (a packed cubemap in a
  `camera.CubemapLayout`), `SpotLightTexture` and `DirectionalLightTexture`
  (`tiled` or one tile), Bevy's masks; only the image's R channel is read.

Data fields retain authored values. Conversion/bounds functions validate the
inputs they consume; the structs themselves do not enforce physical validity.

## CPU baseline

1. Update an existing `camera.Projection` for the view.
2. Build `cluster_grid(projection, ClusterDimensions{})` (16×9×24).
3. Transform local-light positions into camera view space. Use
   `PointLight.cluster_bounds` / `SpotLight.cluster_bounds`, or supply existing
   `camera.Sphere` values. Distances are meters and view forward is -Z.
4. Call `grid.assign_lights(spheres)`. Each output cell holds ascending original
   input indices. Flattening is `x + X*(y + Y*z)` (x right, y up, z deeper).

Perspective slices use logarithmic positive depths and the projection's finite
culling far distance, even though the camera's depth matrix has infinite far.
Orthographic slices are linear and may extend behind the eye. Custom/oblique
projections are rejected rather than silently approximated.

Each cell uses an enclosing AABB and a sphere-to-box distance test, with f64
intermediates and inclusive boundary contact. This is **conservative**, not exact
frustum-cell clipping: slanted perspective edges can produce false positives.
Spots use full range spheres; cone refinement is deferred. There are no false
negatives from replacing a cell/cone with its enclosing box/sphere.

The serial baseline has deterministic ordering. It rejects invalid/nonfinite
geometry, malformed grids, more than 65,536 cells, or more than 256 input local
lights (the shared packed-light-table limit); nothing is silently truncated.
This is a total input-list limit, including lights outside the view, not
per-cluster selection. Directional/ambient lights are not part of this list.

## Shadow mathematics

This module supplies bounded shadow-atlas layer allocation, reverse-Z
point/spot matrices and stabilized directional-cascade fitting. The atlas
allocator uses caller-supplied device limits without creating GPU resources.
Point shadows reserve six contiguous layers; cascade bounds support one to
four geometrically spaced cascades. Cascade fitting accepts eight world-space
slice corners and snaps the light-space center to whole texels.

GPU light upload, shading, shadow generation/filtering, visibility extraction
and debug drawing are outside this module. The filtering enum stores intent;
it does not implement hardware, Gaussian or temporal filtering. CPU cone
refinement, parallel assignment and nearest-light overflow policy remain
deferred. This README does not claim whole-phase acceptance or performance.
