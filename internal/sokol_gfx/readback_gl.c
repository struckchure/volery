// GL readback (spec §3.9): attach the texture to a temporary framebuffer,
// glReadPixels, and flip the rows to a top-left origin. Included after
// volery_sokol.c, so sokol has already pulled in the GL headers. Restores
// the framebuffer binding; the caller resets sokol's state cache.
#include <stdlib.h>
#include <string.h>

// On Windows sokol loads GL through its own loader, which declares neither
// glReadPixels nor GL_PACK_ALIGNMENT. Both are GL 1.1, exported directly
// by opengl32.dll.
#if defined(_SOKOL_USE_WIN32_GL_LOADER)
__declspec(dllimport) void __stdcall glReadPixels(GLint x, GLint y, GLsizei width, GLsizei height,
    GLenum format, GLenum type, void* pixels);
#endif
#ifndef GL_PACK_ALIGNMENT
#define GL_PACK_ALIGNMENT 0x0D05
#endif

bool volery_gl_read_image(uint32_t texture, uint32_t target, int width, int height, unsigned char* out) {
    GLint prev_fb = 0;
    glGetIntegerv(GL_FRAMEBUFFER_BINDING, &prev_fb);
    GLuint fb = 0;
    glGenFramebuffers(1, &fb);
    glBindFramebuffer(GL_FRAMEBUFFER, fb);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, (GLenum)target, texture, 0);
    bool ok = glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE;
    if (ok) {
        glPixelStorei(GL_PACK_ALIGNMENT, 1);
        glReadBuffer(GL_COLOR_ATTACHMENT0);
        glReadPixels(0, 0, width, height, GL_RGBA, GL_UNSIGNED_BYTE, out);
        ok = glGetError() == GL_NO_ERROR;
    }
    glBindFramebuffer(GL_FRAMEBUFFER, (GLuint)prev_fb);
    glDeleteFramebuffers(1, &fb);
    if (ok) {
        // GL rows start at the bottom; flip to top-left.
        size_t row = (size_t)width * 4;
        unsigned char* tmp = (unsigned char*)malloc(row);
        for (int y = 0; y < height / 2; y++) {
            unsigned char* a = out + (size_t)y * row;
            unsigned char* b = out + (size_t)(height - 1 - y) * row;
            memcpy(tmp, a, row);
            memcpy(a, b, row);
            memcpy(b, tmp, row);
        }
        free(tmp);
    }
    return ok;
}
