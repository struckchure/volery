# Standalone light gizmo bridge

`LightGizmoPlugin` installs Transform, Visibility and CPU Gizmo plugins when
absent. It never imports PBR/material/render code and works headlessly.
For GPU drawing, separately add `render.RenderPlugin` and
`gizmos_render.GizmoRenderPlugin`.

Mark a directional/point/spot light with `LightGizmo{}` or opt all lights in
with `LightGizmoConfig{all_lights: true}`. Explicit disabled markers override
global opt-in. Hidden/inherited-hidden lights do not emit geometry.

Group style controls width/joints/bias/enabled; entity render layers control
the effective mask, matching physical-light extraction. Point range/radius
and spot cone dimensions remain world-meter quantities under scaled parents.
Spot rings lie on the range sphere; directional arrows face normalized -Z.
Invalid physical values or nonfinite world endpoints skip the entire light.
Global opt-in includes transformless lights at identity.

Ported from preserved `.cache/phase67-reference/light_gizmos/gizmos.v`.
Tests and bounded `examples/gizmos/light_gizmos.v` are supplied but not run by
this worker because the compiler/native slot is reserved.
