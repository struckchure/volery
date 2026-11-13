// Port of bevy_core_pipeline/src/tonemapping/lut_bindings.wesl (Bevy
// 0.20.1): the tonemapping 3D LUT and its sampler. Bevy takes the binding
// indices from the `TONEMAPPING_LUT_*_BINDING_INDEX` defs; Volery's slots
// are fixed (shader/slots.v ranges, `render.tonemapping_lut_view_slot` and
// `render.tonemapping_lut_sampler_slot`): the last view and sampler slots
// of group 0, so the tonemapping pass and mesh shaders with
// TONEMAP_IN_SHADER bind it in the same place.

layout(binding = 15) uniform texture3D dt_lut_texture;
layout(binding = 5) uniform sampler dt_lut_sampler;
