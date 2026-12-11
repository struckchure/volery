# Compiler patches

Volery builds with V at the commit in [.v-version](.v-version) plus one patch, [.v-patches/9b07bd5a-generic-fixes.patch](.v-patches/9b07bd5a-generic-fixes.patch). This file says why each part of the patch exists, so it can be reviewed, dropped when upstream fixes the same thing, or sent upstream.

**How it is applied.** [vvm](https://github.com/struckchure/vvm) checks out the pinned V commit, commits every `.v-patches/*.patch` on top with `git apply`, and builds that compiler for this checkout (`vvm install`; README, step 2). `vvm` records the patch's sha256, so a changed patch rebuilds the compiler on the next call. `tools/check.vsh` runs on `vvm which --strict`, which refuses a compiler whose sources have unsaved edits. Nothing in your own V checkout changes.

**Changing it.** Edit the patched sources in `$(vvm src)` and try them with `vvm rebuild`. Then `vvm patch save --into .v-patches/9b07bd5a-generic-fixes.patch` rewrites the patch as the full diff from the pinned commit and rebuilds. Say why in this file.

**Pin `9b07bd5` (2026-12-07).** The pin moved to V master `9b07bd5` (V 0.5.3), 1,680 commits after `49692e6`, once V's `dev` branch was merged into `master`. What changed in the patch:

- **C and D dropped.** vlang/v#33209 is in the pin (`d90246faa5`); upstream later rewrote D's cache. V's `generic_method_chain_test.v` passes and the starter checks in the same time without our hunks.
- **I reduced to `qsort` on macOS.** Upstream now maps closure pages and sorts for freestanding Linux, and uses signed trampoline templates for freestanding macOS. Its macOS `qsort` still panics, so `bare_qsort` stays for `macos_bare`. `linux_bare/closure_pages.v` and the `bare_closure_*` helpers are gone.
- **N reduced to the attribute index.** The node arena now keeps a parent table (`FlatAst.parent`), so a cloned `or` expression no longer needs its parent edge recorded.
- **E and H rebased** onto upstream's `v3_configure_runtime_gc`.
- **P added** (see P): the new pin writes more default initialisers for C structs and hit a member-name bug.
- **`vc` lines removed** from `.v-version`: vvm's default C snapshot builds this pin on macOS. Linux and Windows have not been built with it yet.

Checked on macOS arm64: the patch's nine V test files pass, `v -W test pkg/ecs pkg/app pkg/reflect cmd/volery` passes 45/45, the starter builds in 8.4–8.5 s and runs, and `examples/3d/3d_scene.v` builds and runs. Web, iOS, Android, Linux and Windows builds have not been run on this pin.

**Upstreaming (history).** The pin moved to V master `49692e6` on 2026-12-03 to match the local V; its six commits after `8f7ab54` change only V's `.github/` CI files, so the patch and the patched-source hashes are unchanged. Rebased onto V master `8f7ab54` on 2026-12-03 (`tasks/03-12-26-v-version-bump-plan.md`). Each fix was checked by building that commit with the fix left out: A, C and D are still needed there, B is not (see B). C and D were sent upstream as vlang/v#33209, merged into V's `dev` branch on 2026-12-02 but not yet into `master`; drop them when a pin includes it. A has no upstream fix. All are generic-code bugs in the V3 compiler (`vlib/v/transform`, `vlib/v/types`, `vlib/v/markused`). C and D have a standalone reproducer; A is described from its code comments and the Volery code that hits it.

| Fix | File | Problem | Status |
|---|---|---|---|
| A | `transform/monomorphize.v`, `transform/fn.v` | Generic types resolved in the wrong file's scope | Since 2026-11-14 |
| B | `transform/monomorphize.v` | A qualified generic type keeps its import alias, so one type gets two names | 2026-11-15 to 2026-12-03; dropped, not needed on `8f7ab54` |
| C | `types/checker_tail.v` | Type checking a generic method chain costs 2ⁿ for n links | Dropped 2026-12-07: upstream (vlang/v#33209) is in pin `9b07bd5` |
| D | `markused/markused.v` | Dead-code analysis of the same chain costs 2ⁿ too | Dropped 2026-12-07: upstream (vlang/v#33209) is in pin `9b07bd5` |
| E | `driver/gc.v` | Cross builds for the web, iOS and Android drop the garbage collector | 2026-12-05, approved by the user (Phase 12 T12h) |
| F | `builtin/builtin.v`, `builtin/cfns_wrapper.c.v`, `builtin/string.v` | On wasm32, memory wrappers and string helpers treat real low addresses as nil (vlang/v#33307) | 2026-12-05 (Phase 12 T12h); upstream in vlang/v#33308 (open) |
| G | `builtin/closure/closure_wasm32.c.v`, `builtin/closure/closure.c.v`, `gen/c/closure_wasm.v`, `gen/c/fn.v`, `gen/c/cleanc.v`, `markused/markused.v`, `driver/cached_declarations.v` | Capturing closures trap on wasm32 (vlang/v#33306) | 2026-12-05 (Phase 12 T12h); upstream PR vlang/v#33310 |
| H | `driver/driver.v`, `builtin/segfault_handler_nix.c.v` | Direct emscripten builds unusable (loader looks for `out.wasm`, host segfault handler object linked); E applied beyond C output | 2026-12-05, local only by the user's decision (not upstreamed) |
| I | `builtin/qsort_d_freestanding.v`, `builtin/macos_bare/libc.v`, `builtin/linux_bare/libc_impl.v`, `builtin/linux_bare/closure_pages.v`, `builtin/closure/closure_nix.c.v` | `-freestanding` C builds on a hosted kernel: `qsort` panics (every `sort()`), closures crash (thunks in non-executable malloc memory) | 2026-12-05 (Phase 14 T14c); local, not sent upstream (needs the user's go); reduced on 2026-12-07 to `qsort` for `macos_bare` (upstream covers the rest) |
| J | `types/checker.v`, `types/checker_tail_stmt.v` | Values of a `u8` (or other non-`int`) backed enum are C `int` outside locals and fields: `&param` is an `int*`, a `&E` pointer reads and writes 4 bytes, u64 enum function pointers truncate | 2026-12-05 (J1); issue vlang/v#33311; local, not sent upstream (user's decision) |
| K | `parser/parser.v` | `$embed_file` bytes left out of iOS and web builds, which then panic at startup | 2026-12-06 (FPS demo platforms, FD4); local, not sent upstream (needs the user's go) |
| L | `builtin/closure/closure_pool.c.v` (was `closure_wasm32.c.v`), `builtin/closure/closure.c.v`, `gen/c/closure_wasm.v` | Closures crash on iOS devices (CODESIGNING, Invalid Page): G's trampoline pools for `-os ios` too | 2026-12-06 (FPS demo platforms); local, not sent upstream (needs the user's go) |
| M | `transform/monomorphize.v` | Generic operator and interface dispatch lookups allocate repeatedly in the monomorphizer | FD8; local only |
| N | `transform/comptime.v`, `transform/monomorphize.v`, `transform/transform.v` | Each attributes loop and each map lookup under `or` in a generic body scans the whole node arena | BI6, 2026-12-07; reduced on 2026-12-07 to the attribute index (upstream keeps a parent table); upstream PR vlang/v#33465 (open) |
| O | `transform/comptime.v`, `transform/fn.v`, `transform/transform.v`, `transform/transform_parallel_notd_v3_no_parallel.v` | Each batch of specialisations re-indexes the arena and copies the recorded type arguments; each attributes loop scans for its enclosing function | BI8, 2026-12-07; upstream PR vlang/v#33465 (open) |
| P | `gen/c/struct.v` | The default value of a C struct names a member spelled with a V keyword (`@type`) as `_v_type`, which is not a member of the C struct | 2026-12-07, pin `9b07bd5`; local only |
| Q | `flat/flat.v`, `flat/parents_verify.v`, `transform/transform.v`, `transform/transform_parallel_notd_v3_no_parallel.v` | Every batch of specialisations rebuilds the tree's parent index for the whole program | 2026-12-07, pin `9b07bd5`; local only |
| R | `transform/monomorphize.v` | Registering a specialisation's signature from the program module adds the caller's type names to a cached set that every later specialisation with the same type arguments shares | BI17, 2026-12-10, pin `9b07bd5`; local only |
| S | `transform/transform.v`, `transform/transform_parallel_notd_v3_no_parallel.v` | Every small batch of specialisations pays the fixed cost of forking a worker over the whole tree | BI17, 2026-12-10, pin `9b07bd5`; local only |
| T | `transform/transform.v`, `types/checker_tail_stmt.v` | Each refresh of the interface implementer lists repeats the same failed method lookups for every interface | BI18, 2026-12-10, pin `9b07bd5`; local only |
| U | `driver/driver.v` | `-parallel-cc` goes back to one C unit for any quoted `#include`, and cuts a build without `-prod` into four units per job | PF6, 2026-12-10; local only |
| V | `transform/transform.v`, `transform/monomorphize.v` | Each interface-dispatch lookup of the generics stage walks the whole used-function map, and a map loop clones every key into the stage arena | PF8, 2026-12-10, pin `9b07bd5`; local only |
| W | `driver/driver.v`, `driver/parallel_cc_units.v` | `-parallel-cc` units change with every edit, so no unit object serves the next build | PF7, 2026-12-10, pin `9b07bd5`; local only |
| X | `types/type_index.v` | `typeof[T]().idx` differs between modules when a generic argument keeps another file's import alias (`asset.AssetEvent[main.T]` inside `ecs`) | 2026-12-11, pin `9b07bd5`; local only |

## A. Generic types resolved in the writing file's scope

**Problem.** When the monomorphizer specializes generic code, it resolves type names (struct field annotations, explicit type arguments like `f[asset.Event[T]]()`) in whatever file it is currently working on. The right scope is the file where the code was written. So an import alias valid in the writing file (`asset` for `volery.pkg.asset`) fails, or worse, means something else, in the file that triggered the specialization.

**What the patch does** (the six hunks of `monomorphize.v` and the one in `fn.v`):

- Resolving the type of a generic struct specialization runs with `cur_module`/`cur_file` set to the declaration that wrote it.
- When a qualified generic struct or sum type base is not found, the writing file's import alias is tried before giving up.
- Explicit generic arguments are resolved in the call's own source file, before they seed inference and become specialization keys.
- A call whose explicit arguments still mention the enclosing function's generic parameter waits for that function to be specialized. Neither the explicit nor the inferred path tries it early with a same-named concrete type.
- "Does this type mention the enclosing generic parameter `T`?" uses the checker's token-level view, so a qualified name such as `shadow.T` does not count as `T`.

**Hit by.** Volery's ECS and asset generics across modules, during the Phase 6–7 integration (`tasks/archive/14-11-26-phase-06-07-main-integration-todo.md`).

## B. One generic type with two names (dropped 2026-12-03)

**Dropped.** On V `8f7ab54` with A, C and D applied, the case that needed B (an `examples/<group>/` program adding `pbr.MaterialPlugin[pbr.StandardMaterial]` with the render plugins, such as `examples/3d/3d_scene.v`) builds without it, and the full check passes. Without both A and B it still fails at C compilation (`unknown type name 'asset__Handle_pbr__StandardMaterial'`), so A covers what is left. The text below is kept as the record.

**Problem.** `canonical_generic_specialization_arg` canonicalizes the arguments of a generic application but copies its base as written. Take a field annotation in `render`:

```v
import volery.pkg.asset

struct CollectRenderAssets[A] {
	events ecs.MessageReader[asset.AssetEvent[A]]
}
```

Specialized with `A = mesh.Mesh`, this gives `asset.AssetEvent[mesh.Mesh]`, with the base still spelled with `render`'s alias. That type then flows into `ecs` (`MessageReader[M]`, `Messages[M]`, `$for field in K.fields`). `ecs` doesn't import `asset`, so there the type is compared with the canonical `volery.pkg.asset.AssetEvent[mesh.Mesh]`:

```
type checker found 1 error(s):
cannot use `[]asset.AssetEvent[mesh.Mesh]` as `[]volery.pkg.asset.AssetEvent[mesh.Mesh]`
```

No source position is printed: the error is recorded by the transformer (`record_specialized_slot_mismatch`), not the checker. It shows up only when a directory named like the alias sits beside the program's directory. `examples/asset/` does, for every example in `examples/<group>/`. Otherwise the alias happens to resolve through the global import table.

**Fix.** A new `canonical_generic_app_base` gives the base of a generic application its module path. It uses the current file's import alias if there is one. Otherwise it takes the single module whose last segment is the alias and that declares the type, and leaves the name as written when that's ambiguous.

**Reproducer.** Not yet reduced outside Volery; a 30-line program with the same shape compiles fine on stock V. In Volery, any program in `examples/<group>/` that adds `pbr.MaterialPlugin[pbr.StandardMaterial]` with the render plugins reproduced it before the fix.

## C. Type checking a method chain is exponential

**Problem.** In `resolve_generic_call_arg_type`, a call expression whose type is already cached is specialized again from its own arguments. The comment says this is for a cached type that "can still be open (`Summary[W]`)", but the code does it for every generic call. Specializing a method call resolves its receiver, which in a chain `a.f(x).f(y).f(z)` is the previous call, and so on back to the start. Separately, `resolve_call_info_uncached` checks a receiver call with `check_node` even when its concrete type is known. Its arguments get checked again in `check_call_arg_types`. Each of these alone doubles the work with every link.

Volery's `App` builder is such a chain (`app.add_plugins(...).add_plugins(...)….run()`, generic `add_plugins[P]`). 14 links in `examples/3d/wireframe.v` took the compiler past V's 10 GiB memory limit. Splitting the same calls into statements built it at 3.9 GB.

**Fix.**
- Re-specialize a cached call type only when it is unknown or still has a generic placeholder.
- Skip the receiver `check_node` when the receiver call already has a concrete cached type. Its diagnostics still run where the call is visited as an argument.

**On `8f7ab54`** (2026-12-03, n links of the same chain): stock V, 10 links 0.9 GB and 12 links over the 10 GiB limit; without C, 12 links over the limit; without D, 20 links 2.5 GB and 24 links over the limit; with the patch, 40 links 0.43 s and 0.15 GB.

**Reproducer.** [tools/compiler-patches/repro/method_chain.v](tools/compiler-patches/repro/method_chain.v), 16 links of `a.add(P0{}).add(P1{})…`:

| Links | Stock V `57c4640` | Patched |
|---|---|---|
| 8 | 0.5 s, 0.19 GB | 1.5 s, 0.30 GB |
| 12 | over an 8 GB cap after 16 s | 0.6 s, 0.22 GB |
| 24 | over the limit | 0.3 s, 0.12 GB |
| 40 | over the limit | 0.35 s, 0.14 GB |

## D. Dead-code analysis of a method chain is exponential

**Problem.** After C, the same chain was still exponential in `markused`. `CallCollector.top_level_call_return_type_name` resolves a call's return type through its receiver, the previous call. It reaches that receiver along two paths: `top_level_receiver_type_name`, and `infer_alias_generic_args → alias_aware_expr_type`. Neither result is kept.

**Fix.** Memoize `top_level_call_return_type_name` in a per-collector `CallReturnTypeCache`. Each worker gets its own through `fork_with_tc`. The cache key is the call node, `unwrap_optional_result`, the module, and the local value and type bindings in scope, so the same node seen in another scope (such as a different generic specialization) is computed separately. A collector built without the cache, as the existing unit tests do, keeps the old uncached path.

**Reproducer.** The same `method_chain.v`. With C alone, 20 links took 2.4 GB and 24 links passed an 8 GB cap. With D, the numbers in the table above.

## E. Boehm kept for web, iOS and Android C output

**Problem.** `v3_gc_is_disabled` leaves the collector out of every build whose target OS or architecture differs from the host, except macOS building Linux amd64 (`v3_gc_cross_builds_bundled_boehm`). The reason it gives is that the bundled libgc is the host's. For `-os wasm32_emscripten`, `-os ios` and `-os android` that turns every program into `-gc none`: `malloc_noscan` and friends become plain `malloc`, nothing is ever freed, and D7 (GC on) cannot hold. Asking for it does not help: `-d gcboehm` is refused ("v3 programs must not use a garbage collector"), and `-gc vgc` has no emscripten platform code and traps under wasm.

**What the patch does.** A new `v3_gc_target_toolchain_builds_boehm` keeps the Boehm defines for C output (`-o x.c`, backend `c`) targeting `wasm32_emscripten`, `ios` or `android` in a Boehm `-gc` mode (the default is `boehm_full_opt`). `v3_gc_is_disabled` returns false for them, as it does for the macOS→Linux case. Nothing changes for host builds or other cross targets.

**Who compiles the collector.** The program's own build: `tools/platform.vsh` compiles V's C output together with `vlib/builtin/gc_boehm_helpers.c` and `thirdparty/libgc/gc.c` with the target toolchain (emcc, the iOS SDK's clang, the NDK's clang), plus a no-op `v_install_segfault_handler`.

**Checked.** On a private copy of the compiler (the shared one untouched), a V program allocating 4000 MB in total with surviving lists ran under emscripten 6.0.13 and node 26 in 53 MB, with the surviving data intact. On the web the runner collects only at the start of each main-loop callback, because wasm locals are invisible to the conservative scan (emscripten's `--spill-pointers` pass crashes on 6.0.13).

**Upstream.** Not sent (Volery sends nothing upstream for now).

**Narrowed by H** (2026-12-05): E's condition did not check for C output, so direct `-os wasm32_emscripten|ios|android` builds without `-gc none` kept Boehm and failed on `gc.h`. H keeps Boehm for them only when the output is C (`-o x.c` or `-o -`), as described above.

## F. wasm32 low addresses treated as nil (vlang/v#33307)

**Problem.** `vlib/builtin` treats any pointer at or below `0xFFFF` as nil and skips the work: `vmemcpy`, `vmemmove`, `vmemcmp`, `vmemset` and `string_content_equal` in `cfns_wrapper.c.v`, and `string.index_`, `starts_with` and `ends_with` in `string.v`. On wasm32, linear memory starts at 0 and emscripten keeps static data and the stack in the first 64 KiB. So copies from the stack are dropped (map stores are lost: `m[42] = 7; println(m[42])` printed 0), `vmemcmp` reports different buffers as equal, and string searches on stack data fail. Before the patch the workaround was linking with `-sGLOBAL_BASE=65536`.

**Intent of the guard.** V master `087211f` (2026-02-27, v2 self-hosting work) added it as `u64(p) <= 0xFFFF`: a null-page check, correct on hosted platforms, which never map the first 64 KiB. #30860 and #31113 only changed the type, to `usize` and then `uint` (both pointer-width).

**What the patch does.** A new inline `is_null_page_ptr(p voidptr) bool` in `builtin.v` checks `p == nil` under `$if wasm32` (every wasm32 OS) and `uint(p) <= 0xFFFF` elsewhere. The eight guard lines use it. The native C output is the same `(size_t)p <= 0xFFFF` check.

**Test.** `vlib/v/tests/wasm32_emscripten_low_address_memory_test.v` runs one probe (map stores; the four wrappers on stack buffers; string helpers on stack strings) natively, then for `wasm32_emscripten` with emcc and node when both are installed, and expects the same output from each. It fails without the fix (the wasm half) and passes with it.

**Checked** (2026-12-05, emscripten 6.0.13, node 26). Without `GLOBAL_BASE` the map repro prints `7` and `5` on wasm. `v test vlib/builtin`: 81 passed, 10 skipped, the same as without the patch.

**Upstream.** vlang/v#33308 (opened 2026-12-05 against master `704ce5b`, same change and test). Volery keeps F locally until a pin includes it; then drop F.

## G. Closures on wasm32 (vlang/v#33306)

**Problem.** V makes each capturing closure a machine-code thunk, copied into an `mmap`'d page made executable with `mprotect` (`vlib/builtin/closure`). The thunk loads the closure's data into a spare register and jumps to the lifted function, which reads it back through `g_closure.closure_get_data()`, another machine-code stub. wasm32 matches no architecture branch and gets the 32-bit PowerPC bytes; wasm can't execute linear memory and its function pointers are table indexes, so the first closure call traps (`table index is out of bounds`). Volery's headless app trapped in `App.add_entry`.

**What the patch does.** On wasm32 a closure is one of a fixed set of trampolines that the C backend emits, a pool per function type. A pool is `closure_pool_size` slots (default 256, `-d closure_pool_size=<n>`) and as many `static` trampolines; trampoline `k` stores slot `k`'s data in `g_closure_wasm_data` (thread-local) and calls the slot's function with its own arguments. The C compiler handles the calling convention (sret results, structs by value, i64, floats), so no wasm signatures are written by hand. Function types that differ only in pointer types share a pool (every pointer is an i32).

- `gen/c/closure_wasm.v`: the pool registry and emission (through the generated-wrapper section, so it works with parallel cgen), and `closure_wasm_note_cast`. The function type is the one the closure value is cast to: `(T)closure__closure_create_with_data(f, data, owns)` becomes `(T)closure__closure_create_in_pool(&pool_T, f, data, owns, NULL)`.
- `gen/c/fn.v`, `gen/c/cleanc.v`: the cast hook, the two creation paths (plain and owned-capture with a drop function), method values passed as callbacks (their wrapper's own signature), and `g_closure_wasm_data` made thread-local.
- `builtin/closure/closure_wasm32.c.v`: `closure_create_in_pool` (free list, then the next unused slot; a full pool panics, naming the type and the `-d` flag) and slot release. `closure.c.v` gains `$if wasm32` branches: no executable pages; `closure_get_data` returns the thread-local; `closure_slot_meta`, `closure_is_managed` and release go through a trampoline-to-slot map, so `closure_data`, `closure_try_destroy` and `Lifetime` reclaim work unchanged. Creating a closure without a pool panics with a clear message.
- `markused`, `driver/cached_declarations.v`: keep `closure_create_in_pool`.

Nothing changes for other targets apart from one empty map field in the closure runtime and one extra kept function.

**Limits.** At most `closure_pool_size` live closures per function type; slots come back only when V frees closures (`closure_try_destroy`, `Lifetime`), as on other targets. A program that leaks closures runs out of slots instead of slowly leaking memory. Each trampoline is about 55 bytes of wasm. Call overhead: 3.9 ns against 2.9 ns for a plain function pointer (emscripten `-O2`, node 26).

**Volery's use.** Volery keeps its long-lived type-erased records closure-free so the default 256 slots suffice: systems (`ecs.BoxedSystem`), run conditions, pipes, observers, `Deferred` buffers, the multi-threaded executor's jobs (`tasks.TaskPool.spawn_data`), plugin entries, component claims and required components each hold a state pointer and plain generic functions (CF1, 2026-12-05). `3d_scene` (178 systems) went from 253 closure creation sites in its C to 97 (it needed 277 `void (void*)` slots before its first frame); it and `sprites` run in headless Chrome at 256, which is again `platform.vsh web`'s default. The engine's commands followed (CF2, 2026-12-06): a queued command is a plain function plus a heap copy of its data (`Commands.queue_command`, `EntityCommands.queue_command`, Bevy's `Command` / `EntityCommand`), and asset loads go to the IO pool with `spawn_data`; before, every mesh entity queued two closures and `demos/fps` ran a pool dry at startup. Per-frame helper closures went too (the atmosphere sky draw, UI stack and layout in FD4; UI accessibility, mesh picking, animation events in CF2). A program's own capturing closures (passed to `queue`, `Scope.spawn`, `par_for`) are still never destroyed; `--closure-pool <n>` raises the pool for a program that makes many.

**Test.** `vlib/v/gen/c/closure_wasm_test.v`: the C for `wasm32_emscripten` creates every closure from a pool (literals, a returned closure, a method value), one pool serves the literal and the method value of the same type, slots are 256 by default and `-d closure_pool_size=8` sets them; with emcc and node installed it runs the program, including 800 closures through an 8-slot pool with `Lifetime` reclaim.

**Checked** (2026-12-05, emscripten 6.0.13, node 26). The issue's repro prints `1`. Volery's `examples/app/headless.v` (`-gc none -d volery_single_threaded`) runs to the end under node with 10 pools for 48 creation sites, as natively. With Boehm the same app (and a closure-free program that calls `gc_collect()` mid-function) aborts in the collector: wasm locals are invisible to the conservative scan (patch E), so the web runner must collect only between frames (T12i). V's closure tests (`vlib/v/tests/fns/closure*_test.v`, `vlib/builtin/closure`) and `vlib/v/driver/cached_declarations_test.v` pass natively.

**Without F.** On V master (no patch F), the closure runtime's maps lose values copied from the stack (vlang/v#33307), so a slot lookup can come back nil; release and `closure_slot_data` then skip the slot instead of writing near address 0. The test links with `-sGLOBAL_BASE=65536` so it passes with or without F.

**Upstream.** Branch `fix-wasm32-closures` on the user's fork of vlang/v, one commit on master `704ce5b` (2026-12-05), the same change and test; V's closure, markused and cached-declarations tests pass there (34 files), and the issue's repro prints `1` under node. Opened as vlang/v#33310 on 2026-12-05 with the user's go. Drop G when a pin includes it.

## H. Direct emscripten builds (loader, segfault handler, E's scope)

Local only: the user decided on 2026-12-05 not to send it upstream for now. (G is the wasm closures patch, vlang/v#33306, owned by another thread.)

**Problems.**
- **The loader looks for `out.wasm`.** `v -os wasm32_emscripten -o x.js` (or `x.html`) runs emcc with `-o out` in a build directory and moves only `out` to `x.js`. emcc writes its `-o` stem into the loader, so it loads `out.wasm`, which was never moved: `ENOENT … out.wasm`.
- **The segfault handler.** `vlib/builtin/segfault_handler_nix.c.v` calls `C.v_install_segfault_handler` and adds `#flag …/segfault_handler_nix.o` on every C target except native, freestanding and vinix. For emscripten that links a host (macOS) object into the wasm link, and V's C output (`-o x.c`) references a function it does not define, so every emscripten build of it needed a stub.
- **E reached beyond C output.** See E: a direct build without `-gc none` failed on `gc.h`.

**What the patch does.**
- The C compiler output of a `wasm32_emscripten` program is named after the final file (`emscripten_output_name`). After the output is moved into place, the files emcc wrote beside it (`<stem>.wasm`, `.wasm.map`, `.data`, the `.js` of an `.html` output, `.worker.js`, `.ww.js`, `.mjs`) are moved next to it (`publish_emscripten_companions`).
- Emscripten builds skip the program-executable cache (`program_executable_enabled`), which keeps one file per program; per its own comment, builds that leave more than an executable behind run in full.
- Both `$if`s in `segfault_handler_nix.c.v` also require `!wasm32`: wasm has no signals, so there is nothing to install, no host object and no reference to define.
- `disable_gc` drops Boehm for a direct emscripten, iOS or Android build (output not `.c` or `-`), so E applies only to C output.

**Test.** `vlib/v/tests/wasm32_emscripten_direct_build_test.v`, skipped without emcc or node: `-o app.js` leaves `app.wasm` beside it and runs under node; `-o index.html` leaves `index.html`, `index.js` and `index.wasm`; the C output does not mention `v_install_segfault_handler` and links with emcc without a stub. 3/3 with the patch, 0/3 without.

**Checked** (2026-12-05, emscripten 6.0.13, node 26). `-o h.js`, `-o web/h.html` and `-o h` run under node, also with the default GC. Driver tests `gc_test`, `produced_binary_test`, `program_executable_test`, `c_compiler_flags_test`, `literal_output_gc_test`, and `vlib/v/tests/program_executable_cache_test.v` pass. Native output still installs the handler.

**Not fixed.** V's own `vlib/v/tests/project_compiling_to_wasm` test (failing on V master too) now gets past the missing `.js`/`.wasm`, but still fails its last assertion: the emscripten build picks `abc_notd_wasm32_emscripten.c.v` over `abc_d_wasm32_emscripten.c.v`. That is `_d_`/`_notd_` file selection, a separate issue.
## I. `-freestanding` on a hosted kernel: qsort and closures

Local only so far; an upstream PR needs the user's go-ahead.

**Problems.** Phase 14 builds `ecs`, `math` and `app` with `-freestanding` (Bevy's `no_std`). On the C backend:
- **`qsort` panics.** `macos_bare` and `linux_bare` export a `qsort` that panics ("not yet implemented"), so every `array.sort()` and `sort_with_compare` does. `ecs` sorts component ids when it spawns.
- **Closures crash.** Under `-freestanding`, `closure_nix.c.v` takes closure pages from `malloc` and skips `mprotect` ("no OS"). macOS and Linux do not execute heap memory, so the first call through a closure thunk faults (EXC_BAD_ACCESS on the thunk's first instruction; `ecs` has 79 closures).

**What the patch does.**
- `builtin/qsort_d_freestanding.v`: `bare_qsort`, an in-place heapsort (no allocation or recursion). Its comparator type returns a C `int` (32 bits), as libc's `qsort` reads it: the generated `v3_array_sort_*_cmp` functions return C `int`, and calling them as V's 64-bit `FnSortCB` read garbage upper bits (the first version sorted wrongly). Both bare runtimes' `qsort` call it.
- `macos_bare/libc.v` and `linux_bare/closure_pages.v` (amd64, arm64): `bare_closure_pages` maps anonymous read-write pages with the runtime's own `mmap` syscall, and `bare_closure_protect` switches them between read-write and read-exec with `mprotect`, as hosted builds do through libc. `closure_nix.c.v` uses them under `-freestanding` on macOS and Linux amd64/arm64 (not vinix); other freestanding targets keep `malloc`.

**Test.** `test_freestanding_sort_and_closures` in `vlib/v/tests/freestanding_regressions_test.v`: a `-freestanding` program sorts ints, sorts structs with a comparator and calls a capturing closure. The file passes on macOS arm64 (with its existing macOS arm64 test). Linux amd64/arm64 are untested (CI).

**Checked** (2026-12-05, macOS 26.5, M4). Volery's `examples/no_std/library.v` and the `pkg/app` freestanding test program run with `-freestanding`.


## J. Backed enums keep their C type everywhere (vlang/v#33311)

**Problem.** The type checker's `c_type` turns every enum into C `int`. The C backend writes the enum's own typedef (`typedef u8 main__Vis;`) only for locals and struct fields of the enum itself, and for function signatures of `as i64`/`as u64` enums (`wide_enum_signature_c_type`). Everywhere else, values of an enum backed by something narrower than `int` (`enum Vis as u8`) are `int`:

- A value parameter `b Vis` is `int b`, so `&b` is an `int*` where a `main__Vis*` is expected. emscripten's clang rejects that (and GCC 14 by default), which is why `tools/platform.vsh` web builds passed `-Wno-incompatible-pointer-types`. In Volery it hit `World.insert[camera.Visibility]` (`insert[T](b T)` calling a `&T` function). It isn't specific to generics, and `sizeof(b)` was 4.
- A local or field of type `&Vis` is `int*`. Reading through it reads 4 bytes of 1-byte storage, and writing through it overwrites the 3 bytes after it: `p := &row.a; unsafe { *p = .x }` zeroed the next three `u8` fields.
- Function types: `fn (Wide) u64` for a `u64` enum is `u64 (*)(int)` while the function takes the enum, a clang error that, when ignored, truncates the value (prints `0` for `1 << 63`).

**What the patch does.** The checker records each enum's `as` type (`enum_backings`, filled in `collect_pass1` next to `enum_names`, carried through the fork and clone paths like the other enum tables). `c_type` of an enum whose backing type is stored as something other than C `int`/`i32` returns the enum's typedef name (`main__Vis`, `volery__pkg__camera__Visibility`), so parameters, returns, pointers, locals, fields and function pointer types all agree. Plain enums and `as int`/`as i32` enums stay `int`. The C backend is unchanged; its `wide_enum_signature_c_type` now gives the same answer as `c_type`.

An earlier version (same day, not pushed) changed only the C backend's signature and function pointer spellings. That left the checker's spelling of the same function type as `(int)`, so a struct field of type `fn (Vis) Vis` produced two typedefs for one type (`unknown type name '_fn_ptr_…'`), and it did not fix pointers.

**Test.** `vlib/v/tests/enums/enum_backing_type_fn_signature_test.v` gains four tests: `sizeof` and `&param` of a `u8` enum parameter (plain and generic), `u8` and `u64` enum function pointers, a `&Small` pointer to a field (the fields after it keep their values), and struct fields of function type. Stock V fails four assertions (`sizeof` is 4, `*p` reads garbage, both `u64` calls return 0); patched passes.

**Checked** (2026-12-05/06, private copy of the patched compiler). Self-hosts (built itself twice). V's tests: `vlib/v/tests/enums` 58/58, `vlib/v/gen/c` 170/170, `vlib/v/driver` 107/107 (3 skipped), `vlib/v/tests/fns` 196/196, `vlib/v/tests/interfaces` 146/146, `vlib/v/tests/structs` 134/134, `vlib/v/types` 250/251 and `vlib/v/tests/generics` 399/402; the four failures (`storage_source_test.v`; `generic_method_infer_nested_field_init_test.v`, `generic_method_infer_nested_generic_return_test.v`, `generics_from_modules/receiver_inference_test.v`) fail the same way without J. Programs mixing `u8`/`u16`/`u64` enums with interfaces, closures, method values, sort comparators, `map`, `spawn`, options and flag enums compile with `-Werror=incompatible-pointer-types -Werror=incompatible-function-pointer-types` and print the same as without J. `examples/2d/move_sprite.v` for `wasm32_emscripten` (`emcc -fsyntax-only -Werror=incompatible-pointer-types`): the `int *` to `Visibility *` error is gone. Volery's `internal/coretext`, `pkg/input`, `pkg/camera`, `pkg/audio`, `pkg/text`, `pkg/ecs` tests pass and `move_sprite` builds natively.

**Still in that web check, not J.** `pkg/ecs` `bundle_parts` passes `b->set_ctx` for `&b.$(f.name)` of a function-typed field, and `v &K` with `K = fn (voidptr)` becomes `void (*)(void **)`: a separate V bug in comptime field addresses of function type (it also makes that field's bundle offset wrong). Builds without `--precompiled-shaders` also pass spirv_cross decorations as `i32 **` for `const SpvDecoration **`, so `tools/platform.vsh` keeps `-Wno-incompatible-pointer-types` and `-Wno-incompatible-function-pointer-types`. A third one, `voidptr(collect)` passed as `collect` to CoreText's `const char*` callback (V drops a `voidptr` cast of a function name in call arguments), is worked around in `internal/coretext`.

**Upstream.** Issue vlang/v#33311 (2026-12-06). Local only for now: the user decided on 2026-12-06 not to open a PR yet. The same change and test are on branch `fix-backed-enum-params` of the user's fork (one commit on V master `704ce5b`), ready if that changes.

## K. `$embed_file` bytes for iOS and the web

**Problem.** In a build without `-prod`, `embed_file_uncompressed_data` leaves the bytes out and `EmbedFileData.data()` reads the file at run time from the path it had on the machine that compiled the program. V already embeds them for `-os android`, for the reason its comment gives: an app cannot read the build machine's file system. iOS apps and web pages cannot either, so every `$embed_file` panics there (`EmbedFileData error: files "../../assets/fonts/FiraMono-subset.ttf" and "/Users/…" do not exist`). Volery embeds its default UI font and the tonemapping, SMAA and LTC LUTs, so `demos/fps` aborted at startup in the browser; Phase 12's web examples had no text and did not reach a LUT.

**What the patch does.** The Android condition in `parser.v` also covers `ios` and `wasm32_emscripten`.

**Test.** `vlib/v/embed_file/tests/embed_file_device_targets_test.v` writes C for `android`, `ios` and `wasm32_emscripten` and checks the embedded bytes are in it, and that a host debug build still leaves them out. It fails on `ios` without the patch. `vlib/v/embed_file` (14 files) passes.

**Alternative not taken.** `-prod` embeds too, but also makes warnings errors and changes the C optimisation flags; `tools/platform.vsh` compiles the C itself.

**Upstream.** Not sent (needs the user's go).

## L. Closures on iOS devices

**Problem.** V makes a capturing closure a machine-code thunk in pages it maps executable at run time (`closure_nix.c.v`). iOS devices run only code signed with the app, so the first closure call kills the app: `EXC_BAD_ACCESS (SIGKILL)`, `KERN_PROTECTION_FAILURE`, termination namespace `CODESIGNING`, indicator `Invalid Page` (`demos/fps` died in `asset.init_asset[Image]` from `ImagePlugin`'s build, before the first frame). The iOS simulator runs on macOS and allows it, as does Android, so only a device shows it.

**What the patch does.** Patch G's trampoline pools (closures as C trampolines over a fixed pool per function type, no executable memory) are used for `-os ios` as well as wasm32: `closure_wasm_target` in the C backend is `arch == 'wasm32' || os == 'ios'`, the runtime's six `$if wasm32` branches are `$if wasm32 || ios`, and the pool runtime moves from `closure_wasm32.c.v` to `closure_pool.c.v` so both targets compile it. iOS gets the web's limit too: `closure_pool_size` (256) live closures per function type, which Volery stays within since the closure-free work (CF1, CF2).

**Test.** `vlib/v/gen/c/closure_wasm_test.v` gains `test_ios_closures_are_created_from_trampoline_pools`: C for `-os ios` creates every closure from a pool, a host build none. V's closure tests (`vlib/builtin/closure`, `vlib/v/tests/fns/closure*_test.v`, 13 files) pass natively.

**Checked** (2026-12-06). `demos/fps` on an iPad (A16, iOS 26): starts, plays through wave 1 (the user).

**Upstream.** Not sent (needs the user's go).

## M. Avoid repeated name work in the monomorphizer

**Problem.** On a large program such as `demos/fps`, generic operator lookup
splits declaration names while scanning all declarations for each struct
specialisation. Interface dispatch lookup interpolates invariant suffixes inside
the used-function scan. That temporary allocation adds to the peak footprint
while the monomorphizer's arena is live.

**What the patch does.** Index operator declarations by receiver before walking
the struct specialisations, preserving declaration order within each receiver.
Build the two interface-dispatch suffixes once per lookup. Neither change alters
which names match or which specialisations are emitted. No checker state is
shared across declarations.

**Measured.** On Apple M4 with `VJOBS=1`, `/usr/bin/time -l v -o build/fps.c
demos/fps` reports a peak physical footprint of 4.84 GB, down from 5.74 GB
(16%). Both compiler versions emit byte-identical C for the demo. This is
compiler footprint, not the running game's memory or the compiler's RSS.

**Checked.** `vvm which --strict`, `v fmt -verify` on `monomorphize.v`, six
focused V test files (transformer functions, monomorphization, generic
operators and interface dispatch), and bounded Metal runs of `3d_scene` and
the FPS autopilot passed. The full transformer directory run with
`VJOBS=1` hit its time limit; it was not used as a passing check.

**Upstream.** Local only; nothing sent upstream.

## N. No arena scans for attribute loops and cloned `or` lookups

**Problem.** Two lookups in the monomorphizer scan every AST node, once per
generic specialisation that uses them. `$for a in T.attributes` finds the
declaration of `T` with a linear scan that builds a string per declaration.
A map lookup under `or` (`m[k] or { … }`) asks the checker for the parent and
grandparent of the cloned lookup; clones have no parent edge, so each query
scans the arena. On the Volery starter (8,739 specialisations, about one
million nodes) a sample put 23% of specialisation emission in the first and
21% in the second.

**What the patch does.** The index that `ensure_comptime_method_index`
already keeps now also records the first declaration per reflection name and
per module-local name, and `comptime_attribute_decl` reads it: the same
declaration the scan returned, the first match in arena order. When the
generic clone creates an `or` expression it records the parent edges of the
expression and of its children with the checker's existing
`note_generated_parent`. A stale edge still falls back to the scan.

**Measured.** Apple M4, `VJOBS=1`, the CLI starter at `efe3e76`: the
specialisation phase takes 26.3–27.9 s, down from 32.7 s, and the build
41.5–43.4 s, down from 48.4 s. The compiler before and after emits the same C
for the starter except for V's own build hash.

**Checked.** `v fmt -verify` on the three files, the starter's 8-frame Metal
run, and V's `comptime_test.v`, `monomorphize_test.v`,
`comptime_type_dependency_test.v` and `monomorph_scan_gate_test.v` (4 passed),
and `v -W test pkg/ecs` (32 passed).

**Upstream.** vlang/v#33465 (opened 2026-12-08 against master `e47771b`), N and O together. The PR also falls back to the arena scan when an indexed declaration was rewritten after indexing, and adds two tests to `comptime_test.v`; the local patch has both since 2026-12-08. Measured for the PR on pin `9b07bd5`: the starter's specialisation phase takes 3.83–3.95 s with N and O and 6.37–6.50 s without them. Drop N and O when a pin includes the PR.

## O. Less repeated work per specialisation batch

**Problem.** The monomorphizer emits specialisations in batches, each in a
forked worker. Every worker rebuilt the reflection index from node 0 (82.7M
node visits on a 1.47M-node arena for the Volery starter) and received a
re-inserted copy of every recorded specialisation argument. Separately, each
`$for a in T.attributes` scanned the arena for the function it sits in, and
decoding a type name looped over every generic base even when the name has no
underscore prefix to match.

**What the patch does.**
- A batch worker reads its idle parent's reflection index for the nodes the
  parent has indexed and indexes only the nodes it appends
  (`inherit_comptime_method_index`).
- A batch worker starts with empty specialisation arguments and reads the
  parent's through the existing `generic_specialization_args_parent`; a
  transformer that already reads through a parent keeps the copy.
- `transform_fn_body` records the declaration it is transforming
  (`cur_fn_decl_idx`); `comptime_reflection_local_rhs` looks there first and
  falls back to the scan.
- `decode_single_generic_specialized_type_args` records a miss at once for a
  name without an underscore prefix.

**Measured.** Apple M4, default job count, compiler built with `-prod`: the
starter's specialisation phase takes 4.15–4.40 s (three runs), down from
6.3–7.3 s with patch N alone, and the whole build 8.06–8.21 s. The compiler
before and after emits the same C for the starter except for V's build hash.

**Checked.** `v fmt -verify` on the four files; eight transform test files
(`comptime`, `monomorphize`, `comptime_type_dependency`,
`monomorph_scan_gate`, `escape_binding_storage`,
`scoped_merge_notd_v3_no_parallel`, `specialization_args_ids`,
`generic_call_settled`: 8 passed); `v -W test pkg/ecs pkg/app pkg/reflect`
(42 passed); the starter's 8-frame Metal run.

**Not verified.** The shared index assumes a declaration node below the batch
base does not change kind or name after the parent indexed it, and that a
batch worker does not itself fork during emission. Neither showed up in the
checks above; they were not proven.

**Upstream.** vlang/v#33465, together with N (see N).

## P. C struct members spelled with a V keyword, in default values

**Problem.** A C struct member named after a V keyword is declared as `@type`. When the compiler writes the default value of such a struct member by member (`gen_default_value_for_clean_type`), it mangled the name as a V field: `._v_type = …`. The C struct has no such member, so the C compiler rejects the program. The bug is also in `49692e6`; the new pin writes these defaults in more places (each element of a fixed array of C structs inside a struct literal), and Volery's shader description (`pkg/render/shader_desc.v`, `C.sg_shader_uniform_block`) hit it: 16 errors on `sg_glsl_shader_uniform`.

**What the patch does.** The two calls that name the member use `init_field_c_name`, which keeps the C spelling for members of C structs.

**Test.** `vlib/v/tests/c_struct_keyword_member/c_struct_keyword_member_default_test.v`: a C struct with a fixed array of C structs that have a `type` member and a member with a default. It fails to compile without the patch.

**Upstream.** Not sent; needs the user's go-ahead.

## Q. Keep the parent index across specialisation batches

**Problem.** The pin has a parent index on the syntax tree (`FlatAst.parents`, one entry per node), which replaced the parent edges that N used to record. The serial generics stage works in batches: each batch forks a worker over the tree (`shared_region_view` → `fork_parents_to`), and each merge resets the index (`merge_worker` → `reset_parents`). So every batch rebuilt the index for the whole tree and copied it. On the starter that is 111 rebuilds of a tree that grows to 1.5 million nodes: 145 million node visits, 0.65 s of indexing and 0.07 s of copying, for 643 parent lookups in all. It made the pin 8.8% more expensive than `49692e6` (71.5 G → 77.7 G instructions, generics stage 4.2 s → 4.9 s, peak memory 3.86 GB → 4.19 GB).

**What the patch does.**

- `lend_parents_to`: a batch worker runs while the main tree is idle, so it reads the main index in place instead of a copy. An index that saw an in-place rewrite is rebuilt first, so the worker starts from what a rebuild gives, as before.
- `keep_parents_after_fork`: the batch's nodes are appended at their final indices, and nothing below them moved. `merge_worker` then keeps the index (`merge_keeps_parents`, set only by the serial batch loop), and the next lookup indexes only the new nodes. That is exactly the index a rebuild gives, because an appended node can only become the parent of a node that had none.
- The index is still reset, as before, when the worker rewrote an edge of a node below its own (`parents_fork_base_rewritten`, set by `set_child_slot` and `set_node`), when nodes moved, and in every other merge path.

**Result.** Starter: 72.0 G instructions and 3.87 GB, against 77.3 G and 4.20 GB before, and the generics stage is back to about 4.2 s; the pin now costs the same as `49692e6`. The index is kept in 115 of 117 batches. The generated C is unchanged.

**Check.** `vlib/v/flat/parents_verify.v` computes the index from the nodes alone (`fresh_parents`) and compares every `parent()` answer with it (`verify_parents`). A compiler built with `-d v3_verify_parents` runs that after every batch; it reports no difference in all 117 batches of the starter and of `examples/3d/3d_scene.v`. `vlib/v/flat/parents_verify_test.v` covers the two functions and the reset cases. Four of its tests record cases where upstream's own in-place maintenance differs from a rebuild (a node listed by two parents, a self-edge); they do not depend on this patch.

**Upstream.** Not sent; needs the user's go-ahead.

## R. Do not write caller names into the shared main-type set

**Problem.** `specialization_main_type_closure` caches, per list of type arguments, the set of bare type names that belong to the program module. `register_specialized_fn_signature_value` takes that set and, when it runs from the program module (or with no module, as the batch loop does), adds the bare names of the arguments to it with `collect_caller_main_type_names`. The set is the cached map itself, so the names stay for every later specialisation with the same arguments. A bare `DiagnosticsStore` that belongs to module `diagnostic` is then treated as a program type: `lock_colliding_main_generic_type_text` rewrites it to `main.DiagnosticsStore`, and a nested call asks for `World.insert_resource[main.DiagnosticsStore]`, a function that nothing emits.

A batch worker does not see the damage, because it starts from a fresh cache. The main transformer does, as soon as it emits a specialisation itself after a batch registered signatures for the same arguments. Upstream only emits the first 32 specialisations itself, before any batch, so the bug is latent there; S makes it reachable.

**What the patch does.** The signature registration adds the caller's names to a copy of the cached set.

**Check.** `examples/app/headless.v` fails to compile with S and without R (`unknown type name 'ecs__ResourceBundle_main__DiagnosticsStore'`, undeclared `ecs__World_DiagnosticsStore__insert_resource`) and builds and runs with both. A small program that reproduces it without Volery has not been found yet.

**Upstream.** Not sent; needs the user's go-ahead.

## S. Emit small batches of specialisations without a worker

**Problem.** After its first 32 specialisations the generics stage sends every batch to a forked worker. A fork copies the checker's signature tables, method indexes and declaration caches, and its results are merged and published afterwards: a fixed cost per batch that does not depend on its size. Nested calls are discovered in waves, and most waves are small. The starter game drains 6,870 specialisations in 118 batches with a median of 21; 87 batches have 64 specialisations or fewer and hold 1,374 of them.

**What the patch does.** `emits_directly` also lets the main transformer emit a batch of at most 64 specialisations itself (`direct_monomorph_small_batch`), up to 16,384 over the stage (`direct_monomorph_small_budget`), which bounds what those batches may leave in the stage arena. Larger batches take the worker path as before.

**Result.** Starter game, alternating runs: generics stage 3.46–3.58 s → 2.99–3.08 s, whole build 7.18–7.32 s → 6.59–6.66 s, 67.0–67.5 G → 61.4–61.6 G instructions, peak memory unchanged (2.5–2.8 GB). The generated C is the same.

**Check.** `vlib/v/transform` passes (119 files); `scoped_merge_notd_v3_no_parallel_test.v` spends the new budget too, so that it still exercises the worker path. Needs R.

**Upstream.** Not sent; needs the user's go-ahead.

## T. Do not repeat failed method lookups inside one interface refresh

**Problem.** `refresh_interface_impl_indexes_for_generic_specs` asks, for every interface and every new generic struct instance, whether the type implements the interface. The starter game does that in 7 refreshes with about 206,000 checks. Nearly every check is a negative that fails on the interface's first method, after three method lookups that build ten candidate spellings each. The lookups read the type and the method only, so the next interface that requires the same method repeats them, and the candidate list of each instance was rebuilt for every interface.

**What the patch does.**

- The candidate list (each instance and its C name) is built once per refresh.
- `begin_interface_impl_checks` opens an `InterfaceImplMemo` for the loop of one refresh without the receiver index of every declared signature, which is what makes `begin_interface_impl_queries` cost more than it saves here. The loop registers nothing and stays in one module and file, the condition upstream states for that memo. The memo is closed at the end of the refresh.
- Within the memo, a (type, method) pair for which all three lookups found nothing is remembered (`memo_note_no_receiver_method`), and the spelling stems of a type are kept (`generic_method_signature_stems`).

Nothing is kept across refreshes: an answer can change when signatures are registered between them, and no cheap proof was found that it cannot.

**Result.** Starter game: 59.7 G → 58.0 G instructions (ranges do not overlap over seven alternating runs), peak memory footprint 3.38 GB → 3.20 GB. The generated C is byte-identical for the starter game, `examples/app/headless.v` and `examples/3d/3d_scene.v`.

**Check.** `vlib/v/transform` and `vlib/v/types` pass 371 of 371 files with and without the patch.

**Upstream.** Not sent; needs the user's go-ahead.

## U. `-parallel-cc` for programs with quoted headers, one unit per job

**Problem.** `-parallel-cc` cuts the generated C into units: the first owns the declarations and the native `#include`s, the others read a declaration header and compile a share of the functions. The driver refuses the split, and starts the whole build again as one unit, when the native directives hold any quoted include other than two of V's own headers: the file might be a source with state, and every unit would get a copy. Volery's bindings include their headers with quotes, so every `-parallel-cc` build ran twice (15 s against 8.5 s for the starter game on 2026-12-08). When the split did happen, a build without `-prod` was cut into 32 units (four per job, eight jobs). Each unit reads the 2.3 MB declaration header again, about 0.1 s, which is as much as compiling its own functions without optimisation: 8.6 s of CPU and 1.4 s for the C compile, against 2.2 s of CPU in one unit.

**What the patch does.**

- `v3_parallel_c_quoted_header_is_replicable`: a quoted include no longer forces one unit when it names a header (`.h`, `.hh`, `.hpp`) by an absolute path that the driver can read, and `modulecache.c_source_is_replicable` says the header's own text keeps no static storage and defines nothing with external linkage. That is the test upstream already applies to native inputs of cached modules. What the header includes is left to the C compiler, as for the generated C itself. A quoted source (`"x.c"`, `"x.m"`), a header the driver cannot open (a path relative to an `-I` directory), and a header with a static variable, a function-local static or an external definition keep the build in one unit, as before.
- `v3_parallel_c_dev_unit_count`: a build without `-prod` gets one unit per job instead of four. `-prod` builds keep four, where optimising a unit costs far more than reading the header. `V3_PARALLEL_CC_UNITS=<n>` sets the count for one build.
- `V3_PARALLEL_CC_TRACE=1` prints why a build went back to one unit (`parallel-cc: one unit: …`).

**What Volery needs for it (PF5, PF6).** No source file may reach the generated C through `#include`: sokol's implementation and glue, the SDL platform code and `volery_sysinfo` are objects V builds from the source beside the `#flag @DIR/<name>.o` line. Headers of vendored libraries are included with angle brackets (`#include <zstd.h>`), because the driver cannot open a quoted path that is relative to an `-I` directory. A binding that breaks either rule does not fail: the build silently takes twice as long. Check with `V3_PARALLEL_CC_TRACE=1 v -parallel-cc …`.

**Result.** `examples/3d/3d_scene.v`, M4 with 10 cores, another agent building at the same time (load average 6), alternating runs:

| | C compile and link | clang, largest process |
|---|---|---|
| Before PF5 (shim sources in the generated C) | 2.1 s | about 400 MB |
| After PF5, one unit | 1.8–2.2 s here; 1.7 s on the quieter machine | about 330 MB |
| After PF5, `-parallel-cc` with U | 1.1–1.6 s, median 1.4 s | about 140 MB each, 9 processes |

The same units compiled outside V on the same machine take 0.65–0.75 s, plus 0.05–0.15 s for the header and 0.1 s for the link, so about 1.0 s is expected on an idle machine; it has not been measured on one. CPU time rises from 2.2 s to 4.3 s, because eight units read the header. Unit counts of 6 to 12 gave the same time within noise; 16 and 32 were slower. A precompiled declaration header was tried outside V: writing it costs 0.22 s before any unit can start, as much as the units save.

**Check.** `vlib/v/driver/native_header_cache_test.v`, `parallel_cc_test.v` and `environment_test.v` pass. Three expectations changed: a header with only `static inline` functions is now split (two cases in the first file, one in the second); new cases pin that a header with a static variable, a function-local static or an external definition, and a quoted `.c`, still give one unit. Upstream's tests that a stateful header prints `1` then `2` after `-parallel-cc` pass unchanged. `3d_scene`, `examples/app/headless.v` (also with `-prod`) and `examples/gltf/load_gltf.v` build with `-parallel-cc`; the first two run.

**Not done.** `-parallel-cc` stays opt-in: nothing in the repo passes it yet. Units are cut by size, so a change in one function moves the borders of the units after it, and every unit includes the whole declaration header, which changes with any new function or type of the program. Both stand in the way of reusing unit objects between builds (PF7).

**Upstream.** Not sent; needs the user's go-ahead.

## V. Scan the used functions as a list, not as a map

**Problem.** The generics stage keeps everything it allocates in one arena until the stage ends. On `examples/3d/3d_scene.v` that arena grows from 59 MB to 1,970 MB, which is the whole difference between the compiler's footprint before and after the stage (about 0.6–0.75 GB) and its peak (2.6–2.7 GB). The batch workers are not the cause: their arenas hold 60–120 MB and are released after each batch.

801 MB of the 1,911 MB comes from one step, `specialize_generic_struct_methods`, which runs in every round of every pass. For each generic struct instance and each used method it calls `generic_struct_method_needed_for_interface` → `interface_dispatch_method_used`, which looks for a used function named `Iface[...].method` or `Iface_...__method` with `for used_name, used in *used_map`. The C backend clones the key of every iteration of a map loop with string keys (`k = string__clone(k)` in `gen/c/for.v`), so one lookup allocates the whole used set again: about 830 KB, 193 lookups per round, 160 MB per round, also in rounds that find nothing new. `used_generic_method_names` does the same once per call and builds a new map (4–6 MB per round).

**What the patch does.**

- `used_fn_names` keeps the used names as a list (`used_fn_names_list`). It is built once from the used maps; after that `record_used_fn_key`, the only place that writes `used_fns`, appends each new name (its own copy, made where the map makes its copy). The list is rebuilt when the total of the used maps no longer matches or a parent/root map was replaced. A name that was in the map with `false` and becomes used is appended without changing the count.
- `interface_dispatch_method_used` scans that list. The same names are tested with the same conditions.
- `used_generic_method_names` keeps its map of method names and only adds the names recorded since the last call.

Workers are built field by field in `fork_worker`, so they start without a list; nothing on a worker calls these two functions today.

**Result.** `examples/3d/3d_scene.v`, optimised compilers, alternating runs:

| | before | after |
|---|---|---|
| peak memory footprint (`/usr/bin/time -l`) | 2,612–2,613 MB | 1,897–1,898 MB |
| `monomorphize` stage peak (`-show-timings`, RSS) | 2,595–2,623 MB | 1,881–1,882 MB |
| `monomorphize` time | 2.14–2.78 s | 1.97–2.29 s |
| instructions (whole compiler) | 46.8–47.6 G | 44.8–45.3 G (one cold run 50.1 G) |

`examples/app/headless.v`: no change (peak 542–614 MB → 554–557 MB, set by the check stage; generics stage peak 485 → 483 MB, 0.21 s both). The generated C is byte-identical for both programs.

**Check.** `vlib/v/transform` passes 119 of 119 files. `examples/app/headless.v` and `examples/3d/3d_scene.v` build and run (`3D_SCENE_PASS`), `v -W test pkg/ecs` passes 32 of 32. Not run: the starter game, `demos/fps`, `vlib/v/types`, Linux and Windows.

**Confirmed by the compiler lane** on the merged tree (2026-12-10): `/usr/bin/time -l v … examples/3d/3d_scene.v` peaks at 1,995 MB, against 2,744–2,754 MB with patches A–U; `vlib/v/transform` passes 119 of 119.

**Upstream.** Not sent; needs the user's go-ahead. The general cause (a map loop clones each string key even when the body only reads it) is upstream's; a compiler built without those clones reaches 1,920 MB on the same program without any other change, so this patch takes nearly all of what that would give here.

## W. `-parallel-cc` units that the next build can reuse

**Problem.** After U, a `-parallel-cc` build cuts the functions into units by size and gives every unit the whole declaration header. A function that grows moves the borders of the units after it, and a new function, type or string literal of the program changes the header, so no unit object could serve the next build: an edit of the example recompiled all of the C (1.7–1.8 s on `3d_scene`).

**What the patch does** (new file `vlib/v/driver/parallel_cc_units.v`, used from `compile_v3_parallel_c`).

- Builds without `-prod`, `-shared` or self-builds of V cut by what a function is, not where it stands: functions of `main`, and every function whose text names something of the program, go to `program`; `_vinit` and what else belongs to the whole program to `support`; other specialisations to `spec0`–`spec3` by the hash in their marker; the functions of every other module to `mod0`–`mod5` by the module's name. With `owner` that is 13 units.
- "Names something of the program" is followed through the header: a declaration that names `main__…` marks the names it declares, and any declaration that uses a marked name marks its own (`V3ParallelCHeaderIndex.program_names`). So `ecs.Query[Moving].cursor`, whose text only says `QueryIter_Moving`, goes to `program` with the struct it returns.
- Each unit gets only the declarations its functions lead to by name, in header order; a library unit takes no declaration of the program. String literals are named after their contents instead of a running number.
- The object of each unit is kept in the object cache under the hash of its text (with the command and the headers it reads, as before). `-nocache` turns off the module cache only, not these objects: a unit object stands for its own text. `V3_PARALLEL_CC_STABLE=0` goes back to the split by size for one build; `V3_PARALLEL_CC_TRACE=1` prints `unit <name>: compiled|cached`. Unit sources and objects that no build used for `c_dependency_manifest_unused_days` are removed, at most once a day.

**Result.** `examples/3d/3d_scene.v` with `-nocache -cc /usr/bin/clang -parallel-cc` (the `volery` CLI's flags), M4, other agents building at the same time:

| | C compile and link | whole build |
|---|---|---|
| without `-parallel-cc` | 1.70–1.80 s | 4.5–4.7 s |
| `-parallel-cc`, empty unit cache | 1.40–1.57 s | 4.1–4.8 s |
| `-parallel-cc`, same program again | 0.26–0.30 s (13 of 13 units cached) | 3.0–3.1 s |
| `-parallel-cc`, edit inside `main` | 0.50–0.69 s (`program` compiled, 12 cached) | 3.4–3.8 s |
| `-parallel-cc`, new string literal in `main` | 0.54 s (`owner`, `program` compiled) | 3.3 s |
| `-parallel-cc`, edit of one engine function (`pkg/window`) | 1.02 s (`mod1` compiled) | 4.8 s |

Two builds at the same time, each after an edit of its program: 1.8–2.0 s of C and 5.2–5.3 s per build without `-parallel-cc`, 0.45–0.60 s and 4.1–4.7 s with it. Two cold builds at the same time (empty cache) are slower with it: 2.6–2.9 s of C, 6.3–6.5 s per build. Between two examples (`3d_scene`, then `2d/move_sprite`) nothing is reused (0 of 13): each program emits only the engine functions it uses, so every module unit differs.

**Check.** `vlib/v/driver/parallel_cc_units_test.v` (new) and `parallel_cc_test.v` pass; the latter pins `V3_PARALLEL_CC_STABLE=0`, as it checks the split by size. `examples/app/headless.v`, `examples/3d/3d_scene.v` (`3D_SCENE_PASS`) and `examples/2d/move_sprite.v` build and run with and without `-parallel-cc`.

**Upstream.** Not sent; needs the user's go-ahead.

## X. One runtime type index for a type spelled with another file's import alias

**Problem.** `typeof[T]().idx` is the registered runtime index of `T`'s spelling, or, when the spelling is not registered (generic specialisations are not), a hash of the spelling. A generic argument can keep the import alias of the file that wrote it. `render` declares `events ecs.MessageReader[asset.AssetEvent[A]]`; with `A` a type of `main` (`main.PatternMaterial`), the monomorphizer keeps the argument as written. It returns early for arguments that belong to the program module, before the generic-app path (which copies the base as written anyway, see the dropped B). Inside `ecs`, which does not import `asset`, `Messages[M]` is then `volery.pkg.ecs.Messages[asset.AssetEvent[main.PatternMaterial]]`, while `asset.init_asset[A]` registers `volery.pkg.ecs.Messages[volery.pkg.asset.AssetEvent[main.PatternMaterial]]`. The two hash to different indexes (922799533 and 1241537326), so the reader's `World.get_resource[Messages[M]]` finds no resource. Every user material crashed on its first frame (`examples/2d/mesh2d.v`, `examples/shader/shader_material.v`). Engine types were not hit: their arguments are not `main` types. Before SC8 (2026-12-11) the typed `Store[A]` had a `[]AssetEvent[A]` field, which happened to give the full spelling first.

**What the patch does.** When a spelling has no registered index, `type_index` builds a canonical key first (`canonical_runtime_type_key`). It walks generic arguments, arrays, pointers, options and maps. For each dotted name it asks the checker for the unique full name of the short type name (`canonical_qualified_type_name`). It takes that only when the full module path ends in the written qualifier (`asset` → `volery.pkg.asset`) and the type name is the same; an ambiguous or unknown name stays as written. A spelling that is already full gives the same key, so its index does not change.

**Not fixed.** The two spellings still give two C names for the same specialisation (`Messages_asset__AssetEvent_PatternMaterial` beside `Messages_volery__pkg__asset__AssetEvent_PatternMaterial`): duplicate but equal code. Fixing that at the source means qualifying generic-app bases in `canonical_generic_specialization_arg`, the change B made and dropped. When the material is itself generic (`pbr.ExtendedMaterial[pbr.StandardMaterial, main.Ext]`), the short-spelling copy is used without its C type being declared, so the build fails in cc; the engine workaround of d11d066 (`Assets[A].event_type`) is back for that (2026-12-11, found porting `examples/3d/mirror.v`; `examples/shader/extended_material.v` failed the same way).

**Check.** With the patch, `bi-cuts4` (SC8) and `build-iteration` without the engine workaround of d11d066 builds `examples/2d/mesh2d.v` and runs it; the probe printed the short spelling mapping to the full one with the same index. `vlib/v/gen/c/names_test.v`, the 18 tests under `vlib/v/tests` that read `typeof(...).idx`, and `vlib/v/tests/generics` pass. Volery: `mesh2d`, `shader_material`, `extended_material`, `extended_material_2d`, `sprites`, `custom_asset`, `wireframe`, `clustered_decals` and `animate_shader` run. No reduced reproducer: a 60-line program with the same module shape gets the full spelling on both sides.

**Upstream.** Not sent; needs the user's go-ahead.

## Verification

- On `8f7ab54` (2026-12-03): `v run tools/check.vsh` with the patched compiler; see `tasks/03-12-26-v-version-bump-todo.md`.
- On `f4a0789` and earlier: with the patched compiler, V's own tests for the touched areas pass: `vlib/v/markused` (13 files), and the generic, monomorphize and call tests in `vlib/v/types` and `vlib/v/transform` (46 files).
- `examples/3d/wireframe.v`, `examples/3d/tonemapping.v`, `examples/camera/free_camera_controller.v`, `examples/camera/pan_orbit_camera_cad.v` and `examples/gltf/load_gltf.v` build (3.4–5.3 GB, 21–31 s). They passed V's memory limit before.
- V's full test suite has **not** been run with the patch. Run it before proposing B, C or D upstream: `"$(vvm which)" test vlib/v`.

## Known upstream issues worked around, not patched

**Batched test builds grow faster than their files.** Since `8f7ab54`, `v test` builds up to 32 test files of a folder as one program. Four `pkg/ui/layout` fixture files (about 2,500 lines each) take 52 s that way against about 4 s each alone, and the folder's 28 files did not finish in 44 minutes. Stock V does the same. `tools/check.vsh` sets `VTEST_NO_BATCH=1` unless it is already set. If you run `v test` on a large folder yourself, set it too.

**Module cache shared by parallel builds.** When `v test <dir>` builds several test programs in parallel, V's module cache (`$TMPDIR/v_<uid>/v3_module_cache_*`) can keep an object of a module that lacks a generic instance another program needs. Every later build reusing it then fails to link, for example:

```
Undefined symbols for architecture arm64:
  "_ecs__World_app__MainScheduleOrder__resource", referenced from:
      _app__RunMain__run in app_….o
```

It happens with the pinned V and the original patch alone, so it isn't caused by fixes B–D. Reproduce it from a cleared cache with `v -W test pkg/asset` twice: the first run fails one file, the second fails all nine. `tools/check.vsh` builds tests with `-nocache`, which avoids it (and was faster here: 15 s against 50 s for `pkg/asset`). If a build outside `check.vsh` fails to link like this, delete the cache directories or pass `-nocache`. Not reduced or reported upstream yet.
