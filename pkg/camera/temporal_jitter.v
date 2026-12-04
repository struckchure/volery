module camera

import volery.pkg.math

// TemporalJitter is a subpixel offset to jitter a perspective camera's
// frustum by (Bevy's `TemporalJitter`). Useful for temporal rendering
// techniques; temporal anti-aliasing sets it each frame.
pub struct TemporalJitter {
pub mut:
	// offset is in the range [-0.5, 0.5].
	offset math.Vec2
}

// jitter_projection offsets `clip_from_view` by the jitter, in pixels of a
// `view_size` view (Bevy's `TemporalJitter::jitter_projection`):
// https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/blob/d7531ae47d8b36a5d4025663e731a47a38be882f/docs/techniques/media/super-resolution-temporal/jitter-space.svg
pub fn (j TemporalJitter) jitter_projection(clip_from_view math.Mat4, view_size math.Vec2) math.Mat4 {
	mut jitter := math.Vec2{j.offset.x * 2 / view_size.x, j.offset.y * -2 / view_size.y}
	// orthographic
	if clip_from_view.w_axis.w == 1 {
		jitter = math.Vec2{jitter.x * clip_from_view.x_axis.x * 0.5, jitter.y * clip_from_view.y_axis.y * 0.5}
	}
	mut m := clip_from_view
	m.z_axis.x += jitter.x
	m.z_axis.y += jitter.y
	return m
}

// MipBias is a mip bias to apply when sampling material textures (Bevy's
// `MipBias`). Often used with anti-aliasing post-process effects to reduce
// textures' blurriness; the default is -1.
pub struct MipBias {
pub mut:
	bias f32 = -1
}
