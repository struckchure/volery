/* volery_freetype.c: glue over FreeType (vendor/freetype, unmodified); see
 * volery_freetype.h. */
#include <ft2build.h>
#include FT_FREETYPE_H
#include FT_MULTIPLE_MASTERS_H
#include FT_TRUETYPE_TABLES_H

#include "volery_freetype.h"

void* volery_ft_library_new(void) {
	FT_Library lib = NULL;
	if (FT_Init_FreeType(&lib) != 0) {
		return NULL;
	}
	return lib;
}

void volery_ft_library_free(void* lib) {
	if (lib) {
		FT_Done_FreeType((FT_Library)lib);
	}
}

void* volery_ft_face_new(void* lib, const uint8_t* data, int64_t len, int32_t index, int32_t* error) {
	FT_Face face = NULL;
	FT_Error e = FT_New_Memory_Face((FT_Library)lib, data, (FT_Long)len, index, &face);
	*error = e;
	return e == 0 ? face : NULL;
}

void volery_ft_face_free(void* face) {
	if (face) {
		FT_Done_Face((FT_Face)face);
	}
}

void volery_ft_face_info_get(void* f, volery_ft_face_info* out) {
	FT_Face face = (FT_Face)f;
	TT_OS2* os2 = (TT_OS2*)FT_Get_Sfnt_Table(face, FT_SFNT_OS2);
	out->num_faces = (int32_t)face->num_faces;
	out->num_glyphs = (int32_t)face->num_glyphs;
	out->units_per_em = face->units_per_EM;
	out->ascender = face->ascender;
	out->descender = face->descender;
	out->height = face->height;
	out->underline_position = face->underline_position;
	out->underline_thickness = face->underline_thickness;
	out->strikeout_position = os2 && os2->version != 0xFFFFu ? os2->yStrikeoutPosition : 0;
	out->strikeout_size = os2 && os2->version != 0xFFFFu ? os2->yStrikeoutSize : 0;
	out->weight = os2 && os2->version != 0xFFFFu ? os2->usWeightClass : 400;
	out->width = os2 && os2->version != 0xFFFFu ? os2->usWidthClass : 5;
	out->italic = (face->style_flags & FT_STYLE_FLAG_ITALIC) != 0;
	out->scalable = FT_IS_SCALABLE(face) != 0;
	out->color = FT_HAS_COLOR(face) != 0;
	out->num_axes = 0;
	if (FT_HAS_MULTIPLE_MASTERS(face)) {
		FT_MM_Var* mm = NULL;
		if (FT_Get_MM_Var(face, &mm) == 0) {
			out->num_axes = (int32_t)mm->num_axis;
			FT_Done_MM_Var(face->glyph->library, mm);
		}
	}
	out->family = face->family_name ? face->family_name : "";
	out->style = face->style_name ? face->style_name : "";
}

uint32_t volery_ft_glyph_index(void* face, uint32_t codepoint) {
	return FT_Get_Char_Index((FT_Face)face, codepoint);
}

int32_t volery_ft_axes(void* f, volery_ft_axis* out, int32_t cap) {
	FT_Face face = (FT_Face)f;
	if (!FT_HAS_MULTIPLE_MASTERS(face)) {
		return 0;
	}
	FT_MM_Var* mm = NULL;
	if (FT_Get_MM_Var(face, &mm) != 0) {
		return 0;
	}
	int32_t n = (int32_t)mm->num_axis;
	for (int32_t i = 0; i < n && i < cap; i++) {
		out[i].tag = (uint32_t)mm->axis[i].tag;
		out[i].minimum = mm->axis[i].minimum / 65536.0f;
		out[i].def = mm->axis[i].def / 65536.0f;
		out[i].maximum = mm->axis[i].maximum / 65536.0f;
	}
	FT_Done_MM_Var(face->glyph->library, mm);
	return n;
}

int32_t volery_ft_set_variations(void* face, const float* coords, int32_t n) {
	FT_Fixed fixed[64];
	if (n > 64) {
		n = 64;
	}
	for (int32_t i = 0; i < n; i++) {
		fixed[i] = (FT_Fixed)(coords[i] * 65536.0f);
	}
	return FT_Set_Var_Design_Coordinates((FT_Face)face, (FT_UInt)n, n ? fixed : NULL);
}

int32_t volery_ft_render(void* f, uint32_t glyph, float size_px, int32_t hinting, volery_ft_glyph* out) {
	FT_Face face = (FT_Face)f;
	FT_Error e = FT_Set_Char_Size(face, 0, (FT_F26Dot6)(size_px * 64.0f + 0.5f), 72, 72);
	if (e != 0) {
		return e;
	}
	FT_Int32 flags = FT_LOAD_RENDER | FT_LOAD_COLOR;
	flags |= hinting ? FT_LOAD_TARGET_LIGHT : FT_LOAD_NO_HINTING;
	e = FT_Load_Glyph(face, glyph, flags);
	if (e != 0) {
		return e;
	}
	FT_GlyphSlot slot = face->glyph;
	out->width = (int32_t)slot->bitmap.width;
	out->rows = (int32_t)slot->bitmap.rows;
	out->pitch = slot->bitmap.pitch;
	out->left = slot->bitmap_left;
	out->top = slot->bitmap_top;
	out->bgra = slot->bitmap.pixel_mode == FT_PIXEL_MODE_BGRA;
	out->buffer = slot->bitmap.buffer;
	out->advance_x = slot->advance.x / 64.0f;
	if (!out->bgra && slot->bitmap.pixel_mode != FT_PIXEL_MODE_GRAY && out->width > 0) {
		return -1; /* only 8-bit coverage and BGRA are produced by the modules we build */
	}
	return 0;
}
