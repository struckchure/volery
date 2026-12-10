# volery.internal.sokol_gfx

Thin bindings to the vendored, unmodified sokol_gfx (`vendor/README.md`). Only `volery.pkg.render` may import this module (`docs/modules.md`).

| File | What |
|---|---|
| `sokol_gfx.c.v` | Backend flags, the backend's object (`#flag @DIR/volery_sokol_<backend>.o`, built by V from the source beside it) and the two header includes |
| `volery_sokol.h`, `volery_sokol.c` | The single include of sokol_gfx.h, with the clash guard; the include that compiles sokol's implementation |
| `volery_sokol_<backend>.c` / `.m` | One translation unit per backend: `volery_sokol.c`, that backend's glue (which reads sokol's internals) and stubs for the others. Compiled once as its own object, not as part of the program's generated C |
| `volery_sokol_glue.h` | Declarations of the glue functions, for the generated C. Add a line here when a glue file gains a function |
| `types.c.v` | Partial `C.sg_*` struct declarations and V aliases (`BufferDesc` = `C.sg_buffer_desc`) |
| `enums.c.v` | Enum mirrors (`PixelFormat`, `LoadAction`, …); `_default` is sokol's zero value |
| `funcs.c.v` | C function declarations and thin wrappers named without `sg_` |

Struct declarations list only the fields Volery sets or reads. Left-out fields are zero, which sokol reads as "use the default", and the real header supplies the layout. V only emits C for declarations that code uses, so `bindings_test.v` touches every binding: a field or function that no longer matches the header fails there. `enums_test.v` compares all 259 enum values with their C constants. `enums.c.v` was generated from the header once; after a re-pin, fix whatever the tests report.

## Backends

Only sokol's dummy backend exists so far: tests use it automatically, other builds pass `-d volery_sokol_dummy`. Metal, D3D11 and GL come with the SDL3 glue (T13).

## Linking with vlib's sokol or gg

Unsupported: both would link a sokol_gfx implementation, and vlib's copy is older. `clash_test.v` pins what happens:

| Order | Result |
|---|---|
| `import sokol.gfx` (or `gg`) before or after `volery.internal.sokol_gfx` | V error: `cannot redeclare C struct C.sg_…` |
| A raw `#include "sokol_gfx.h"` before ours | Our guard: `#error "volery.internal.sokol_gfx: sokol_gfx.h is already included…"` |
| A raw `#include "sokol_gfx.h"` after ours | Builds: the second copy is skipped by sokol's own include guard, and the generated C does not define `SOKOL_IMPL`, so nothing is compiled twice |
