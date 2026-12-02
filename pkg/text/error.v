module text

// TextErrorKind lists the ways text layout can fail (Bevy's `TextError`
// variants).
pub enum TextErrorKind {
	no_such_font              // a `Font` handle has no loaded asset (retry next frame)
	no_such_font_family       // a family name is not registered (retry next frame)
	failed_to_add_glyph       // a glyph did not fit a fresh atlas
	failed_to_get_glyph_image // the rasteriser produced no image
	missing_atlas_layout
	missing_atlas_texture
	inconsistent_atlas_state // a glyph was added but is not found
	degenerate_scale_factor  // scale factor <= 0
}

// TextError is a text layout error (Bevy's `TextError`).
pub struct TextError {
	Error
pub:
	kind   TextErrorKind
	detail string // the family name or glyph id, when relevant
}

// msg describes the error as Bevy's `Display` does.
pub fn (e TextError) msg() string {
	return match e.kind {
		.no_such_font { 'font not found' }
		.no_such_font_family { 'No such font family "${e.detail}"' }
		.failed_to_add_glyph { 'failed to add glyph to newly-created atlas ${e.detail}' }
		.failed_to_get_glyph_image { 'failed to get scaled glyph image for cache key: ${e.detail}' }
		.missing_atlas_layout { 'missing texture atlas layout for the font' }
		.missing_atlas_texture { 'missing texture for the font atlas' }
		.inconsistent_atlas_state { 'failed to find glyph in atlas after it was added' }
		.degenerate_scale_factor { 'scale factor <= 0' }
	}
}

// is_retryable reports whether the error means "try again next frame" (a
// font or family that has not loaded yet, or a zero scale factor).
pub fn (e TextError) is_retryable() bool {
	return e.kind in [.no_such_font, .no_such_font_family, .degenerate_scale_factor]
}

fn text_error(kind TextErrorKind, detail string) IError {
	return TextError{
		kind:   kind
		detail: detail
	}
}
