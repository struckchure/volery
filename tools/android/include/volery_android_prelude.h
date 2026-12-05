// Forced into the program's C file by tools/platform.vsh (`-include`) for
// Android builds: declarations V's C output uses but leaves to its helper
// sources, which C99 clang refuses to call undeclared.
#pragma once
// V's vlib/builtin/android_print.c: println and eprintln go to logcat.
int android_print(void* stream, const char* format, ...);
