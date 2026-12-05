module render

import volery.internal.sokol_gfx as sg
import volery.pkg.image
import log

// Capability is a device feature an effect can depend on. Bevy asks the
// same of wgpu's `Features`, `Limits` and `DownlevelFlags` (for example
// `DownlevelFlags::COMPUTE_SHADERS` for SSAO, `FRAGMENT_WRITABLE_STORAGE`
// for order-independent transparency).
@[flag]
pub enum Capability {
	// compute shaders and dispatch
	compute
	// storage buffers bound to the vertex or fragment stage
	storage_buffers
	// storage buffers written from a fragment shader
	fragment_storage_write
	// storage images written from a compute shader
	storage_images
	// multisampled textures bound for sampling
	msaa_texture_bindings
	// dual-source blending
	dual_source_blending
	// additive blending into R32F targets (EXT_float_blend on WebGL2)
	float32_blend
}

// RenderCapabilities is what the device supports, read from sokol once the
// device is set up (Bevy's `RenderAdapter` features and limits, reduced to
// what Volery's effects check). On macOS GL 4.1 there is no compute or
// storage, and a fragment stage samples at most 16 textures (D15).
pub struct RenderCapabilities {
pub:
	backend  sg.Backend
	features Capability
	// max_fragment_images is how many textures one shader stage may sample
	// (sokol's `max_texture_bindings_per_stage`, at most 32).
	max_fragment_images int
	// max_storage_buffers is how many storage buffers one stage may bind.
	max_storage_buffers int
	// max_color_attachments is how many colour targets a pass may have.
	max_color_attachments int
	// compressed_image_formats are the block-compressed families the device
	// samples (Bevy's `CompressedImageFormats`).
	compressed_image_formats image.CompressedImageFormats
}

// RenderCapabilities.from maps sokol's features and limits.
pub fn RenderCapabilities.from(backend sg.Backend, f sg.Features, l sg.Limits) RenderCapabilities {
	mut c := Capability.zero()
	// On GLES3 the shaders are GLSL ES 3.00 (`dialect_for`), which has no
	// compute or storage even where the device runs ES 3.1+ and sokol
	// reports `compute`.
	if f.compute && backend != .gles3 {
		// sokol's `compute` covers compute shaders, storage buffers in every
		// stage (written from fragment shaders too) and storage images.
		c.set(.compute | .storage_buffers | .fragment_storage_write | .storage_images)
	}
	if f.msaa_texture_bindings {
		c.set(.msaa_texture_bindings)
	}
	if f.dual_source_blending {
		c.set(.dual_source_blending)
	}
	return RenderCapabilities{
		backend:               backend
		features:              c
		max_fragment_images:   l.max_texture_bindings_per_stage
		max_storage_buffers:   l.max_storage_buffer_bindings_per_stage
		max_color_attachments: l.max_color_attachments
	}
}

// with returns the capabilities plus `extra` (features sokol reports per
// pixel format rather than in `sg_features`).
pub fn (c RenderCapabilities) with(extra Capability) RenderCapabilities {
	mut f := c.features
	f.set(extra)
	return RenderCapabilities{
		...c
		features: f
	}
}

// has reports whether the device has every capability in `needs`.
pub fn (c &RenderCapabilities) has(needs Capability) bool {
	return c.features.all(needs)
}

// missing lists the capabilities in `needs` the device lacks.
pub fn (c &RenderCapabilities) missing(needs Capability) []string {
	mut out := []string{}
	$for v in Capability.values {
		if needs.has(v.value) && !c.features.has(v.value) {
			out << v.name
		}
	}
	return out
}

// supports reports whether the device can run `effect`, which needs every
// capability in `needs`. The first time an effect is refused it is logged
// once, naming what is missing; the effect is then off for this device, as
// Bevy switches such effects off on WebGL2 (D15).
pub fn (mut ctx RenderContext) supports(effect string, needs Capability) bool {
	if ctx.capabilities.has(needs) {
		return true
	}
	if effect !in ctx.refused_effects {
		ctx.refused_effects[effect] = true
		log.warn('${effect} is off: the ${ctx.capabilities.backend} device lacks ${ctx.capabilities.missing(needs).join(', ')}')
	}
	return false
}

// renderable_filterable reports whether texture format `f` can be a colour
// attachment and filtered when sampled (effects that render LUTs with
// fragment shaders where there is no compute, D15; RGBA16F needs
// EXT_color_buffer_half_float on GLES3).
pub fn renderable_filterable(f TextureFormat) bool {
	info := sg.query_pixelformat(f.pixel_format())
	return info.render && info.filter
}

// filterable reports whether texture format `f` can be filtered when
// sampled (RGBA32F needs OES_texture_float_linear on GLES3 and WebGL2).
pub fn filterable(f TextureFormat) bool {
	return sg.query_pixelformat(f.pixel_format()).filter
}
