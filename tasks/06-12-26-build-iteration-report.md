# Desktop build iteration results

Apple M4, macOS 26.5.2, 16 GiB, sequential builds (`VJOBS=1`), prepared
engine dependencies. The CLI branch is based on CLI23 (`b7d09fc`).
Production, web, iOS, Android, Linux and Windows builds are not part of
these measurements.

## BI1: verified no-op CLI builds

The CLI originally exposed its local executable receipt through `--reuse`
for these measurements. Eligible macOS development builds now use it by
default; `--nocache` bypasses it. This is not a compiler cache. The checked
inputs include V's current source and native dependency report, embedded
files, shader tables, the compiler and patches, the Xcode toolchain, the
compilation flags and the executable.
The CLI recomputes the dependency list before a hit, so a new source
file is not invisible to an old receipt. A failed or unverified build
does not publish a receipt. Release and cross-platform builds don't use
this path.

The prepared four-file starter in an offline project copy took **57.47 s**
to build and record its first receipt, **4.24 s** for an unchanged
`volery build --reuse`, and **6.22 s** for `volery run --reuse` including
Metal startup and a scripted exit after eight frames. The two hits did
not run the compiler past dependency discovery. Reuse does extra input
verification on a miss and is not intended to make the first build faster.
Editing the title rebuilt the binary in **58.41 s** and embedded the new string. An
invalid source edit failed compilation rather than launching or reporting
the old binary as up to date. Restoring the source hit the last successful
receipt again.

After making reuse the default, a fresh macOS starter took **54.38 s**
to compile and record its receipt (excluding toolchain setup). The
next plain `volery build` took **4.16 s** and reported `Up to date`.
Plain `volery run` also hit the receipt and exited after eight Metal
frames. `volery build --no-setup --nocache` bypassed the receipt and
built in **47.16 s**.

`v -nocache -W test cmd/volery` passed all three test files with the
pinned V. Formatting and changed-file vet passed. Whole CLI vet still
reports a missing public-function doc comment in the unchanged
`serve.v`. No full engine check or CI run was started.

## BI2: existing V specialization caches do not cover this program

The pinned V previously took 48.4 s from an empty module cache, 48.5 s
unchanged and 47.5 s after a title edit. The unmodified starter parsed 783
V files, ~528k AST nodes. Monomorphization took 31–32 s and C compilation
and linking took under 3 s.

To isolate the cold-graph limit from other rejection conditions, compile
a private copy of pinned V with a one-line change at the
`v3_large_cache_population` call in `vlib/v/driver/driver.v`: pass
`compiler_tree_input || os.getenv('VOLERY_EXPERIMENT_LARGE_CACHE') == '1'`.
This lets the starter try the existing large-graph population route and
does **not** change its memory guard or native input validation. Build
the unmodified starter, a title edit, and the same title edit plus an
`IterationMarker` component inserted on the player, in the same
directory with the same output and fresh private `V3CACHE`.

| Scratch compiler run | Wall | Monomorphization | Peak footprint |
|---|---:|---:|---:|
| Initial build | 48.66 s | 31.87 s | 3.80 GB |
| Title edit | 48.08 s | 32.07 s | 3.80 GB |
| Add ECS component | 47.48 s | 31.59 s | 3.80 GB |

All three built. The second binary contains the new title; the third
contains the new component name. All three fell back before specialization:
`native C inputs require compilation without header inspection`, with
`internal/wuffs` named by the compiler. This path refuses third-party
native inputs even if the cold graph is allowed; the module cache never
populated for this experiment. Shortening or raising the size guard
alone cannot make this path work. The private compiler change is not
part of Volery's patch set.

The same rejection occurs in a two-file V fixture on the unmodified
pinned compiler. A `helper` module uses `#flag -I @DIR`,
`#flag @DIR/value.o`, `#include "value.h"` and calls `C.value()`. The
object comes from `int value(void) { return 7; }` compiled with
`/usr/bin/clang -c`. The caller imports `helper` and prints the result.
Two `v -cc clang -o native src` builds with `V3_CACHE_TRACE=1` report the
same fallback and both binaries print `7`. No large AST is needed.
Removing `#flag -I @DIR` leaves the fixture working and the fallback
then names `value.o` directly. Replacing just that object with a build
returning `9` makes the next binary print `9`, the behavior any
cache-enabled implementation must preserve.

The [native-cache follow-up](06-12-26-v-native-cache-probe.md) tests
that small fixture with V's internal bridge. It found fast cache hits
and a stale build when a header is reachable only from a C source;
the private dependency fix passed the regression probe. Explicit
Sokol headers moved the full starter past the missing declarations,
but cached `camera` C then failed on aligned values. The reduced test
and diagnostics are in the follow-up. No compiler cache mode was
changed in Volery.

## BI3: a lean 3D build cuts memory, but only saves five seconds

In a scratch copy of the engine, keep `EnvironmentPlugin`,
`PhysicalLightingPlugin`, `ShadowPlugin` and the standard material
adapter. Remove the default registrations of prepass, deferred, skinning,
SSAO, SSR, volumetric fog, order-independent transparency, atmosphere,
bloom, motion blur, depth of field, the effect stack, anti-aliasing and
forward decals. Do not edit the starter scene, controls or renderer.
Build both variants as `v -nocache -show-timings -o ... src` with the
same pinned compiler.

| Starter | Build wall time | Monomorphization | Peak footprint |
|---|---:|---:|---:|
| Default | 46.79 s | 31.03 s | 3.80 GB |
| Reduced PBR registration | 42.21 s | 27.70 s | 3.27 GB |

Both ran on Metal and exited at frame 16 in the same scripted run.
The two frame-12 PNGs were byte-identical. That covers the starter
scene, not the removed features or other backends. The 14% footprint
reduction is useful, but the 10% latency reduction does not justify
changing the default template or turning off those plugins for every
3D game. Keep the default; revisit an explicit lean profile if build
memory becomes a hard limit for users.
