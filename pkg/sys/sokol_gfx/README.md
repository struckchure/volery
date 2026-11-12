# volery.pkg.sys.sokol_gfx

Thin bindings to the vendored, unmodified sokol_gfx (`thirdparty/sokol/PIN`). Only `volery.pkg.render` may import this module (`docs/modules.md`).

| File | What |
|---|---|
| `sokol_gfx.c.v` | Backend flags and the include of `volery_sokol.c` |
| `volery_sokol.h`, `volery_sokol.c` | The single include of sokol_gfx.h, with the clash guard; the implementation translation unit |
| `types.c.v` | Partial `C.sg_*` struct declarations and V aliases (`BufferDesc` = `C.sg_buffer_desc`) |
| `enums.c.v` | Enum mirrors (`PixelFormat`, `LoadAction`, …); `_default` is sokol's zero value |
| `funcs.c.v` | C function declarations and thin wrappers named without `sg_` |

Struct declarations list only the fields Volery sets or reads. Left-out fields are zero, which sokol reads as "use the default", and the real header supplies the layout. V only emits C for declarations that code uses, so `bindings_test.v` touches every binding: a field or function that no longer matches the header fails there. `enums_test.v` compares all 259 enum values with their C constants. `enums.c.v` was generated from the header once; after a re-pin, fix whatever the tests report.

## Backends

Only sokol's dummy backend exists so far: tests use it automatically, other builds pass `-d volery_sokol_dummy`. Metal, D3D11 and GL come with the SDL3 glue (T13).

## Linking with vlib's sokol or gg

Unsupported: both compile sokol_gfx into the same C file, and vlib's copy is older. Every order fails the build (`clash_test.v`):

| Order | Result |
|---|---|
| `import sokol.gfx` (or `gg`) before or after `volery.pkg.sys.sokol_gfx` | V error: `cannot redeclare C struct C.sg_…` |
| A raw `#include "sokol_gfx.h"` before ours | Our guard: `#error "volery.pkg.sys.sokol_gfx: sokol_gfx.h is already included…"` |
| A raw `#include "sokol_gfx.h"` after ours | C error: `typedef redefinition` inside sokol_gfx.h. The second copy skips its declarations (same include guard) but compiles the implementation again, because `SOKOL_IMPL` is still defined. Our guard cannot see an include that comes later |
