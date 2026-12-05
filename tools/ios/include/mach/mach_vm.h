// The iOS SDKs refuse <mach/mach_vm.h> (`#error mach_vm.h unsupported`),
// which V's C output includes on every Apple target (nothing in it is
// called on iOS). tools/platform.vsh puts this directory on the include
// path of iOS builds, ahead of the SDK.
#pragma once
