// volery_coretext: system font discovery with CoreText (macOS). On other
// systems every function reports nothing.
#ifndef VOLERY_CORETEXT_H
#define VOLERY_CORETEXT_H

typedef void (*volery_ct_font_cb)(void *ud, const char *family, const char *path);

// volery_ct_list_fonts calls `cb` once per installed font face with its family
// name and file path, and returns the number of faces reported.
int volery_ct_list_fonts(volery_ct_font_cb cb, void *ud);

// volery_ct_fallbacks calls `cb` with each installed font that covers all of
// `utf8` (a grapheme), best first: CoreText's pick for it (CTFontCreateForString
// from `base_family`, "" for the system UI font), then the base font's cascade
// list. A path may repeat. Returns the number of fonts reported.
int volery_ct_fallbacks(const char *utf8, int len, const char *base_family, volery_ct_font_cb cb, void *ud);

#endif
