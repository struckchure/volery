#include "volery_coretext.h"

#ifdef __APPLE__
#include <CoreFoundation/CoreFoundation.h>
#include <CoreText/CoreText.h>

static int copy_cfstring(CFStringRef s, char *out, int cap) {
	if (s == NULL || cap <= 0) {
		return 0;
	}
	return CFStringGetCString(s, out, cap, kCFStringEncodingUTF8) ? 1 : 0;
}

// descriptor_family_and_path reads a descriptor's family name and file path.
static int descriptor_family_and_path(CTFontDescriptorRef d, char *family, int family_cap, char *path, int path_cap) {
	int ok = 0;
	CFStringRef fam = (CFStringRef)CTFontDescriptorCopyAttribute(d, kCTFontFamilyNameAttribute);
	CFURLRef url = (CFURLRef)CTFontDescriptorCopyAttribute(d, kCTFontURLAttribute);
	if (fam != NULL && url != NULL && copy_cfstring(fam, family, family_cap)
		&& CFURLGetFileSystemRepresentation(url, true, (UInt8 *)path, path_cap)) {
		ok = 1;
	}
	if (fam != NULL) CFRelease(fam);
	if (url != NULL) CFRelease(url);
	return ok;
}

int volery_ct_list_fonts(volery_ct_font_cb cb, void *ud) {
	CTFontCollectionRef coll = CTFontCollectionCreateFromAvailableFonts(NULL);
	if (coll == NULL) {
		return 0;
	}
	CFArrayRef descs = CTFontCollectionCreateMatchingFontDescriptors(coll);
	int n = 0;
	if (descs != NULL) {
		CFIndex count = CFArrayGetCount(descs);
		char family[512];
		char path[4096];
		for (CFIndex i = 0; i < count; i++) {
			CTFontDescriptorRef d = (CTFontDescriptorRef)CFArrayGetValueAtIndex(descs, i);
			if (descriptor_family_and_path(d, family, sizeof family, path, sizeof path)) {
				cb(ud, family, path);
				n++;
			}
		}
		CFRelease(descs);
	}
	CFRelease(coll);
	return n;
}

// font_covers reports whether `f` maps every UTF-16 unit of `str` to a glyph.
static int font_covers(CTFontRef f, CFStringRef str) {
	CFIndex n = CFStringGetLength(str);
	if (n <= 0 || n > 64) {
		return 0;
	}
	UniChar chars[64];
	CGGlyph glyphs[64];
	CFStringGetCharacters(str, CFRangeMake(0, n), chars);
	return CTFontGetGlyphsForCharacters(f, chars, glyphs, n) ? 1 : 0;
}

int volery_ct_fallbacks(const char *utf8, int len, const char *base_family, volery_ct_font_cb cb, void *ud) {
	CFStringRef str = CFStringCreateWithBytes(NULL, (const UInt8 *)utf8, len, kCFStringEncodingUTF8, false);
	if (str == NULL) {
		return 0;
	}
	CTFontRef base = NULL;
	if (base_family != NULL && base_family[0] != 0) {
		CFStringRef name = CFStringCreateWithCString(NULL, base_family, kCFStringEncodingUTF8);
		base = CTFontCreateWithName(name, 12.0, NULL);
		CFRelease(name);
	} else {
		base = CTFontCreateUIFontForLanguage(kCTFontUIFontSystem, 12.0, NULL);
	}
	int n = 0;
	char family[512];
	char path[4096];
	if (base != NULL) {
		// CoreText's own pick first, then the base font's cascade list.
		CTFontRef f = CTFontCreateForString(base, str, CFRangeMake(0, CFStringGetLength(str)));
		if (f != NULL) {
			CTFontDescriptorRef d = CTFontCopyFontDescriptor(f);
			if (d != NULL) {
				if (font_covers(f, str) && descriptor_family_and_path(d, family, sizeof family, path, sizeof path)) {
					cb(ud, family, path);
					n++;
				}
				CFRelease(d);
			}
			CFRelease(f);
		}
		CFArrayRef cascade = CTFontCopyDefaultCascadeListForLanguages(base, NULL);
		if (cascade != NULL) {
			CFIndex count = CFArrayGetCount(cascade);
			for (CFIndex i = 0; i < count; i++) {
				CTFontDescriptorRef d = (CTFontDescriptorRef)CFArrayGetValueAtIndex(cascade, i);
				CTFontRef cf = CTFontCreateWithFontDescriptor(d, 12.0, NULL);
				if (cf == NULL) {
					continue;
				}
				CTFontDescriptorRef full = CTFontCopyFontDescriptor(cf);
				if (full != NULL) {
					if (font_covers(cf, str) && descriptor_family_and_path(full, family, sizeof family, path, sizeof path)) {
						cb(ud, family, path);
						n++;
					}
					CFRelease(full);
				}
				CFRelease(cf);
			}
			CFRelease(cascade);
		}
		CFRelease(base);
	}
	CFRelease(str);
	return n;
}

#else

int volery_ct_list_fonts(volery_ct_font_cb cb, void *ud) {
	(void)cb;
	(void)ud;
	return 0;
}

int volery_ct_fallbacks(const char *utf8, int len, const char *base_family, volery_ct_font_cb cb, void *ud) {
	(void)utf8; (void)len; (void)base_family; (void)cb; (void)ud;
	return 0;
}

#endif
