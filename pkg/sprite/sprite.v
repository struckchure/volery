// Ported from frozen Phase 6–7 source (azm30nebw2pf), integration slice I2.
// Renderer-independent data; sprite_render adapts it to canonical mesh phases.
module sprite

import volery.pkg.asset
import volery.pkg.color
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math
import volery.pkg.transform

// Anchor the nested atlas handle's C layout in its defining module. Pinned V
// otherwise omits it for importers that do not install SpritePlugin.
fn init() {
	layout := asset.Handle[image.TextureAtlasLayout]{}
	_ = layout.id.untyped()
}

pub struct TextureAtlas {
pub mut:
	layout asset.Handle[image.TextureAtlasLayout]
	index  int
}

// Anchor is a normalized local Y-up pivot; flips affect sampling, not bounds.
pub struct Anchor {
pub:
	value math.Vec2
}

pub const anchor_center = Anchor{}
pub const anchor_bottom_left = Anchor{math.Vec2{-0.5, -0.5}}
pub const anchor_bottom_center = Anchor{math.Vec2{0, -0.5}}
pub const anchor_bottom_right = Anchor{math.Vec2{0.5, -0.5}}
pub const anchor_center_left = Anchor{math.Vec2{-0.5, 0}}
pub const anchor_center_right = Anchor{math.Vec2{0.5, 0}}
pub const anchor_top_left = Anchor{math.Vec2{-0.5, 0.5}}
pub const anchor_top_center = Anchor{math.Vec2{0, 0.5}}
pub const anchor_top_right = Anchor{math.Vec2{0.5, 0.5}}

pub struct Sprite {
pub mut:
	image         asset.Handle[image.Image]
	texture_atlas ?TextureAtlas
	color         color.Color = color.color_white
	flip_x        bool
	flip_y        bool
	anchor        Anchor
	custom_size   ?math.Vec2
	rect          ?math.Rect
	image_mode    SpriteImageMode = Auto{}
}

// required supplies the existing transform and visibility component chain.
pub fn (s Sprite) required() []ecs.Required {
	return [ecs.require(transform.Transform{}), ecs.require(camera.Visibility.inherited),
		ecs.require(camera.VisibilityClass{})]
}

// Sprite.from_image creates an auto-sized sprite referencing an image asset.
pub fn Sprite.from_image(handle asset.Handle[image.Image]) Sprite {
	return Sprite{ image: handle }
}

// Sprite.from_atlas_image selects a cell from an existing image/layout pair.
pub fn Sprite.from_atlas_image(handle asset.Handle[image.Image], atlas TextureAtlas) Sprite {
	return Sprite{ image: handle, texture_atlas: atlas }
}

// source_rect uses top-left pixel coordinates. Explicit rects are relative to
// the selected atlas cell, not clipped to it. Missing/invalid atlases fail.
pub fn (s Sprite) source_rect(image_size ?math.Vec2, layout ?image.TextureAtlasLayout) !math.Rect {
	mut base := math.Rect{}
	if atlas := s.texture_atlas {
		l := layout or { return error('sprite atlas layout is unavailable') }
		if atlas.index < 0 || atlas.index >= l.textures.len {
			return error('sprite atlas index is out of range')
		}
		r := l.textures[atlas.index]
		base = math.Rect{ min: math.Vec2{f32(r[0]), f32(r[1])}, max: math.Vec2{f32(r[2]), f32(r[3])} }
	}
	if rect := s.rect {
		base = rect.translate(base.min)
	} else if s.texture_atlas == none {
		size := image_size or { return error('sprite image size is unavailable') }
		base = math.Rect{ max: size }
	}
	if !base.min.is_finite() || !base.max.is_finite() {
		return error('sprite source rectangle must be finite')
	}
	validate_size(base.size())!
	return base
}

// size returns the footprint before aspect-preserving fit. Custom sizes work
// before image/layout assets load.
pub fn (s Sprite) size(image_size ?math.Vec2, layout ?image.TextureAtlasLayout) !math.Vec2 {
	if size := s.custom_size {
		validate_size(size)!
		return size
	}
	return s.source_rect(image_size, layout)!.size()
}

// calculate_bounds_2d returns the conservative local Y-up footprint, not world bounds.
pub fn calculate_bounds_2d(s Sprite, image_size ?math.Vec2, layout ?image.TextureAtlasLayout) !math.Rect {
	size := s.size(image_size, layout)!
	return anchored_rect(size, s.anchor)
}

fn anchored_rect(size math.Vec2, anchor Anchor) !math.Rect {
	if !anchor.value.is_finite() {
		return error('sprite anchor must be finite')
	}
	bounds := math.rect_from_center_size(math.Vec2{-anchor.value.x * size.x, -anchor.value.y * size.y},
		size)
	if !bounds.min.is_finite() || !bounds.max.is_finite() {
		return error('sprite bounds exceed finite coordinates')
	}
	return bounds
}

fn validate_size(size math.Vec2) ! {
	if !size.is_finite() || size.x < 0 || size.y < 0 {
		return error('sprite size must be finite and non-negative')
	}
}
