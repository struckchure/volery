// The iOS SDKs have no <sys/ptrace.h>, which V's C output includes on every
// Unix-like target (nothing in it is called on iOS). tools/platform.vsh puts
// this directory on the include path of iOS builds.
#pragma once
