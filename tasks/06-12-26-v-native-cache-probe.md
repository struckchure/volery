# V native-input cache probe

On macOS with Volery's pinned V, the normal Clang path deliberately
restarts without the module cache when it sees a vendored include path
or a prebuilt object. V's module cache can track its bundled native
interfaces, but that path does not have a dependency manifest and
ownership model for arbitrary external C inputs. An unchanged `.v`
file alone cannot establish that a cached object is still valid.

## Reproduce the small case

Use an empty temporary directory and export `VP` as the absolute
path from `vvm which --strict`, resolved in the Volery checkout.
The following uses an isolated cache; it does not modify the pinned
compiler. Run on macOS.

```sh
mkdir -p src helper
export VJOBS=1 V_MACOS_V3_NO_FALLBACK=1 V3_CACHE_TRACE=1
export V3CACHE="$PWD/cache"
printf '#include "detail.h"\nint value(void); int add_bonus(int);\n' > helper/value.h
printf 'int value(void) { return 7; }\n' > helper/value.c
/usr/bin/clang -c helper/value.c -o helper/value.o
printf '#include "value.h"\nint add_bonus(int n) { return n + FIXTURE_BONUS; }\n' > helper/glue.c
printf '#ifndef FIXTURE_BONUS\n#define FIXTURE_BONUS 10\n#endif\n' > helper/detail.h
cat > helper/helper.v <<'EOF'
module helper
#flag -I @DIR
#flag @DIR/value.o
#flag @DIR/glue.c
#include "value.h"
fn C.value() int
fn C.add_bonus(int) int
pub fn with_bonus() int { return C.add_bonus(C.value()) }
pub fn with_generic[T](x T) int { return with_bonus() + x.amount() }
EOF
cat > src/main.v <<'EOF'
import helper
struct Player {}
fn (x Player) amount() int { return 1 }
fn main() {
    println('starter-a')
    println(helper.with_generic(Player{}))
}
EOF
build() {
    "$VP" -v3-internal-tcc-dylib -v3-internal-tcc-no-retry \
        -show-timings "$@" -o probe src && ./probe
}
build                  # starter-a, 18
build                  # same output; look for monomorphize (cached)
printf 'int value(void) { return 9; }\n' > helper/value.c
/usr/bin/clang -c helper/value.c -o helper/value.o
build                  # starter-a, 20
printf '#ifndef FIXTURE_BONUS\n#define FIXTURE_BONUS 20\n#endif\n' > helper/detail.h
build                  # starter-a, 30
build -cflags '-DFIXTURE_BONUS=30' # starter-a, 40
build                  # returns to starter-a, 30
```

For the negative control, start with a new cache and move
`#include "detail.h"` from `value.h` to `glue.c`. Leave the
`#include "value.h"` in `glue.c` and repeat the sequence. With the pinned
bridge, the header-only edit then gives the stale result `20` instead
of `30`; the flags change and revert still give `40` and `30`.

Next change `starter-a` to `starter-b`, then add another component type
whose `amount()` returns `2` and call the same generic with it.
Those test a value-only edit and a changed specialization set,
respectively. Use the same output path and cache throughout.

## Small-case results

The existing internal TinyCC/Clang bridge is sufficient for this
fixture to get cache hits without a compiler change, but it misses a
dependency in the negative control:

- The repeated `.o`-only build reported cached monomorphization
  (~0.10 s total). Replacing the object changed the result from `7` to
  `9` while V reused its specialization work and relinked.
- In the fixture that also compiled C source, a nested header edit
  changed the result from `19` to `29`. A `-D` override produced `39`;
  removing it restored `29`.
- **Counterexample:** if only `glue.c` includes `detail.h` and the
  header named by V does not, the same bridge build reused a stale
  artifact after the nested header changed. The fixture with the
  generic should have printed `30` but printed `20` until another
  change forced a build. The bridge is not sound for this case;
  the test has to cover headers reachable only through native sources,
  not just through V-visible headers.
- With a generic, the repeated build was ~0.10 s. A title-only edit
  reported cached monomorphization (~0.17 s total) and printed the new
  title. Adding a type performed specialization (~0.35 s total) and
  printed the expected results for both types (`30` and `31`).

This is an internal compiler route, not a recommended Volery build flag.

## Private patch tested against the stale build

In a scratch copy of V, `v3_tcc_dylib_native_closure` in
`vlib/v/driver/tcc_dylib.v` now probes C source files named by `#flag`
in addition to the existing synthetic include probe. It enumerates the
direct inputs with `cgen.cache_native_flag_input_files`, selects the
language for each source, runs `c_object_dependencies` with the normal
compiler flags, and adds its manifest to `inputs['__v3_c_flags__']`.
If the compiler cannot give a dependency manifest, it declines caching.
No change to Volery's pinned compiler was made.

For the private build, insert this before the loop that retains embedded
resources in `v3_tcc_dylib_native_closure`:

```v
for input in cgen.cache_native_flag_input_files(a, prefs.vroot, prefs.target) {
    if !cgen.cache_native_input_is_source(input) { continue }
    input_language := cache_probe_language(cgen.cache_native_input_language(input, flags,
        prefs.c99, prefs.target), flags)
    input_deps := c_object_dependencies(compiler,
        [...c_object_compile_flags(flags), '-x', input_language], input)
    if input_deps.used_fallback {
        return V3NativeInputClosure{ unassignable: 'native source dependency manifest is unavailable: ${input}' }
    }
    inputs['__v3_c_flags__'] << input_deps.files
}
```

The small probe does not need a change to the graph-size guard.

The exact negative-control sequence on this private build was
`18 → 18 → 20 → 30 → 40 → 30`. The unmodified bridge gave
`18 → 18 → 20 → 20 → 40 → 30`. The second run and the object-only
change still reported cached monomorphization with the private fix.
This verifies the specific missing-header case; it is not broad
coverage of native flags, platforms, or the full engine.

The follow-up ran the same sequence with assertions for the binary's
stdout and for `monomorphize (cached)` on warm and object-only changes.
For the pinned compiler, the header-only edit was deliberately asserted
to return stale `20` as the negative control. The private compiler had
to return `30`; it passed.

Run the checked-in probe from the Volery root:

```sh
sh tools/probe_v_native_cache.sh "$(vvm which --strict)" --expect-stale
sh tools/probe_v_native_cache.sh /absolute/path/to/private/v
```

It also checks the missing-native-type diagnostic and an explicit-header
cold/warm control. It creates and cleans up its own cache and fixture.

## Volery starter

The bridge with retry disabled hit the separate cold-graph guard in
the full starter. Reusing the small fixture's cache got the starter
past the initial size check once, but V rejected the cached builtin
and closure objects for the starter's flags/interface set; after
restarting from source it hit the size guard again. Neither run
produced a binary. A repeatable clean-to-warm path for the real
starter remains the acceptance gate.

A separate build of a private V copy raised only the native bridge's
cold-graph threshold from 400,000 to the existing 2,000,000-node
compiler-tree limit, behind a scratch-only environment flag. It
reached specialization (33.36 s) and then failed compiling a cached
builtin C unit that used sokol types such as `sg_shader_desc` and
`sg_sampler` without their declarations. This ran for 57.32 s and
peaked at 2.93 GB footprint. Allowing the graph through the size guard
is not a fix for that C declaration problem; the title and ECS-edit
builds were not reached.

### Declaration failure reduced

The bridge splits generated C into units. It deliberately removes
`#include "implementation.m"` from cached consumers so implementation
symbols still have one owner. That also removes any *implicit* access
to a header that only the implementation included. In ordinary
monolithic mode the same V code can see those declarations.

In a clean directory on macOS with the same pinned `VP`, use this
reproducer. The `.c` case is the normal monolithic control; the `.m`
case forces cached-module compilation through Clang. The last command
adds an explicit interface header to the generated declaration prefix:

```sh
export VJOBS=1 V_MACOS_V3_NO_FALLBACK=1 V3CACHE="$PWD/cache"
cat > point.h <<'EOF'
#ifndef V_PROBE_POINT_H
#define V_PROBE_POINT_H
typedef struct probe_point { int x; } probe_point;
int probe_x(probe_point p);
#endif
EOF
cat > point.m <<'EOF'
#include "point.h"
int probe_x(probe_point p) { return p.x; }
EOF
cat > main.v <<'EOF'
#include "@DIR/point.m"
@[typedef]
struct C.probe_point {
    x int
}
struct Holder {
    point C.probe_point
}
fn C.probe_x(p C.probe_point) int
fn main() {
    h := Holder{point: C.probe_point{x: 7}}
    println(C.probe_x(h.point))
}
EOF
cp point.m point.c
sed 's/point\.m/point.c/' main.v > monolithic.v
"$VP" -nocache -o probe monolithic.v && ./probe # 7
bridge() {
    "$VP" -v3-internal-tcc-dylib -v3-internal-tcc-no-retry \
        -show-c-output -o probe "$1"
}
# Cached builtin C fails with unknown type name 'probe_point'.
if bridge main.v; then echo 'unexpected cache build success'; exit 1; fi
{ printf '#include "@DIR/point.h"\n'; cat main.v; } > explicit.v
bridge explicit.v && ./probe # 7, with retry disabled
bridge explicit.v && ./probe # 7 on the warm cache as well
```

The explicit header is a declaration-only contract, not an instruction
to include native implementation files in every unit. Replaying
transitive headers in a compiler patch would not generally be sound:
their contents can depend on macros set inside the stripped source.
Volery's `volery_sokol.c`, for example, sets `SOKOL_IMPL` before it
includes the native headers. For the full starter probe, a scratch
copy declares `volery_sokol.h` directly to V and lets the one Sokol
implementation include its upstream headers without the Volery
wrapper. No engine binding has been changed in the worktree.

### Next blocker: aligned values in cached module C

Use a scratch engine with actual source files, not symlinked `pkg/` or
`internal/` trees: V can resolve those imports to the original
checkout, invalidating the explicit-header comparison. Confirm the
experiment's header appears under the scratch path in
`v -nocache -cc clang -print-watched-files src`.

With that verified, cached C compiled `builtin` and passed the
previous Sokol declaration failure. It then failed on `camera`:
the generator stored an aligned `Vec3A` local in `Vec3A* mx` and
emitted `*(*mx)` for a by-value operator argument. Clang rejected
the second dereference. It did the same for aligned `Mat4` and
`Vec4` locals. The run ended at **61.36 s**, with **2.99 GB** peak
footprint. There was no runnable cold binary, so no warm title or
component measurement.

This reproduces without Volery or Sokol. Use three modules in a
scratch directory:

```text
mathlite/cell.v:
    module mathlite
    @[aligned: 16]
    pub struct Cell {
    pub:
        x f32
    }
    pub fn from(x f32) Cell { return Cell{x: x} }
    pub fn (a Cell) + (b Cell) Cell { return Cell{x: a.x + b.x} }
    pub fn (a Cell) scale(f f32) Cell { return Cell{x: a.x * f} }

user/user.v:
    module user
    import mathlite
    pub fn result(x f32, y f32) f32 {
        left := mathlite.from(x)
        right := mathlite.from(y)
        return (left + right).scale(0.5).x
    }

src/native.m:
    static void probe_noop(void) {}

src/main.v:
    #include "@DIR/native.m"
    import user
    fn main() { println(user.result(2, 4)) }
```

`v -nocache -cc clang -o probe src` builds and prints `3.0`.
`v -v3-internal-tcc-dylib -v3-internal-tcc-no-retry -show-c-output -o probe src`
fails in the cached `user` C unit with an extra dereference and an
undeclared `alloca` in the aligned-local lowering. Fixing this should
preserve alignment and distinguish storage pointers from V-level value
types, rather than dropping alignment or rewriting generated C text.

See the [aligned-local follow-up](06-12-26-v-cache-aligned-locals-report.md)
for the private fix and the next full starter result.
