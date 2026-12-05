// Forced into the program's C file by tools/platform.vsh (`-include`) for
// iOS builds: declarations V's C output uses but leaves to its helper
// sources, which C99 clang refuses to call undeclared.
#pragma once
// V's thirdparty/ios/ios.m: println and eprintln go to NSLog on iOS.
void WrappedNSLog(const char* message, ...);
