# Renderer-neutral camera controllers

I2 port of frozen Phase 6–7 `camera_controller/` in `azm30nebw2pf`,
preserved by stash `2c84601e11bf900dd8f815c5a76b572683789b6b`.
Uses current-main camera/transform/input/App APIs. No renderer imports,
camera creation, GPU bridge or examples are included.

## Explicit math

- `FreeCamera.update(mut pose, dt, frame)` owns yaw/pitch and world velocity.
  Defaults: 0.2 degrees/pixel, walk/run 5/15, scroll factor 0.04879,
  friction 40. Diagonal held movement is normalized. Pointer deltas apply
  once; held movement integrates seconds. Constant-target exponential velocity
  smoothing is integrated analytically. Zero friction selects immediate target
  velocity. Pitch stops short of poles.
- `PanCamera.update` accepts world XY pan, radians and zoom lines; preserves
  Z and transform scale. Bounded zoom belongs in projection, not transform scale.
- `PanOrbitCamera` retains f64 focus/radius/angles/eye/quaternion using existing
  math types. `set_from_eye` handles coincident points and poles. Updates apply
  orbit, then pan in the new camera plane, then exponential zoom. Callers supply
  world-units-per-pixel. Only `apply_to_transform` narrows to f32, preserving
  transform scale; large-world callers can use `eye` and `rotation` directly.

Updates reject negative/nonfinite dt; zero dt and disabled controls are no-ops.
Per-frame deltas are not multiplied by dt. Positive zoom zooms in. Invalid
updates leave the explicit controller/pose unchanged. Orientation state is
authoritative: initialize angles or `set_from_eye` when adopting an existing
pose. Transforms remain local; parent/global conversion is application-owned.

## Input and App policy

`free_camera_input` reads existing global input resources without consuming
them: WASD + E/Q, Shift run, right mouse look. InputPlugin normalizes scroll
to lines. Explicit callers own focus, capture and routing.

Add `CameraControllerPlugin` alongside `InputPlugin` and `TimePlugin`.
Select an optional `ControllerTarget` in `ActiveCameraController`, explicitly
naming camera, window and `.free`, `.pan` or `.pan_orbit`; attach the matching
controller and camera/projection/transform components. No target is selected
by default and no fallback camera is chosen. `CameraControllerSystems` runs
in Update, after InputPlugin's PreUpdate accumulation.

- The window must be focused/not closing, camera active, window render target
  matching. Implicit window targets require a selected `PrimaryWindow`.
  Image/custom targets and custom projections are not routed. Missing/disabled
  controllers and zero-sized viewports do not move.
- Projection sizing uses physical viewport divided by window scale factor,
  otherwise logical window size. Pan requires orthographic projection and
  treats controller zoom as authoritative projection scale.
- Free controls use right hold or M toggle for hidden/locked capture; Escape
  releases. Movement does not require capture. Prior cursor options are restored
  on release, selection change, disable, camera removal or focus loss. The plugin
  exclusively owns cursor options during capture; OS grab success is backend-owned.
- Pan uses middle drag and wheel. Pan-orbit uses right drag orbit,
  middle/Shift-right pan (pan wins), wheel zoom. Pan conversion uses perspective
  FOV/focus radius or current orthographic extent. Orthographic zoom changes
  projection scale, not transform scale.
- Pan-orbit numpad 1/3/7 snap front/right/top, Ctrl reverses; numpad 5 toggles
  projection with matching extent at focus. Snaps/toggles are immediate.
  Explicit `snap_axis`, `toggle_projection`, `dolly_zoom` remain public; dolly
  zoom preserves apparent focus size and rejects radius-limit violations.

Input motion has no per-window provenance. Applications must choose one input
window/camera and not mix pointer streams. No viewport hit testing is invented.
Window state comes from backend event processing; a `WindowFocused` message
alone does not mutate `Window`.

## Pending rendering and deferred parity

Canonical Phase 5 rendered controller examples and native visual validation
are pending. Historical frozen-source GPU results do not validate this port.
No old RenderPlugin/PbrPlugin workflow is claimed integrated.

This is not full upstream CAD parity: touch/picking, cursor/surface anchors,
depth fallback, cursor-anchored zoom, zoom-through-surface, free-roll,
timed-input smoothing, CAD momentum, animated dolly/look-to, independent
skybox and anchor indicators remain unsupported. Free-camera snaps/reversal
are not provided; explicit snap is pan-orbit only.

Focused commands, only in the coordinated compiler slot:

```sh
v -W test camera_controller
v fmt -verify camera_controller
v vet -W camera_controller
```
