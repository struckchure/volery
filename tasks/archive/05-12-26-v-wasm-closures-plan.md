# V closures on wasm32 (compiler patch G, vlang/v#33306)

Task list: [05-12-26-v-wasm-closures-todo.md](05-12-26-v-wasm-closures-todo.md). Unblocks Phase 12 T12h/T12i (web).

## Problem

V builds each capturing closure as a machine-code thunk copied into an `mmap`'d page made executable with `mprotect` (`vlib/builtin/closure/closure.c.v`). The thunk loads the closure's data pointer into a spare register (xmm15, d17, …) and jumps to the lifted function, whose first statement reads it back through `g_closure.closure_get_data()`, a second machine-code stub. wasm32 matches no architecture branch and gets the 32-bit PowerPC bytes; wasm can't execute linear memory and its function pointers are table indices, so the first closure call traps (`table index is out of bounds`).

How cgen uses it (`vlib/v/transform/fn.v` lifts closure literals; `vlib/v/gen/c/fn.v` emits them):

- creation: `(T)closure__closure_create_with_data((void*)lifted, ctx, owns)` (or `_and_drop`); `lifted` is always a static function of type `T`. Method values go through a generated wrapper with the same pattern (`gen/c/fn.v`, spawn-wrapper code).
- body: `Ctx* ctx = (Ctx*)closure__g_closure.closure_get_data();` as the first statement.

## Spike findings (2026-12-05)

Volery's headless app (`examples/app/headless.v`) for wasm32: 95 closure bodies and 11 distinct C function-pointer types: `__v_result (World*, SystemMeta*)`, `void (void*)`, `void (App*)`, `void (i32)`, a struct by value (`HookContext`, `Entity`), and `__v_result`/`__v_result_bool` returned by sret. A native run with tracing: 1074 live closures after 180 frames, 910 of them from one site, the ECS executor's per-system task closure (`tasks.TaskPool.spawn`), created every frame and never released. That is a native leak today too (a few bytes per closure), and any bounded closure store hits it.

Call overhead, emscripten 6.0.13 `-O2`, node 26, 2·10⁷ calls (a hand-written C prototype of both designs, not kept in the repo):

| Call | ns/call |
|---|---|
| plain function pointer | 2.9 |
| (a) pool trampoline (reads data through a function pointer, as V does) | 3.9 |
| (b) `addFunction` JS wrapper | 8.9 |

768 prototype trampolines took about 50 KB of wasm (13 KB gzipped), roughly 55 bytes per trampoline.

### (a) cgen-generated per-signature trampoline pools (chosen for the prototype)

For each function type used by a closure, cgen emits a pool: an array of N `{data, fn}` slots and N static trampolines, `R tramp_k(A a, B b) { cur = slots[k].data; return ((R(*)(A,B))slots[k].fn)(a, b); }`, and a table of their addresses. Creation takes a free slot (free list, then the next unused one) and returns `tramp_k`; release puts it back on the pool's free list. `closure_get_data` on wasm returns `cur`, a `_Thread_local`.

- The C compiler does the ABI (sret, struct by value, i64, floats), so no signature strings.
- Pure C: no JavaScript, works with pthreads (static trampolines exist in every worker's table), and C code can call the closures (they are real function pointers).
- Limit: N slots per signature, fixed at compile time; running out panics, naming the signature.
- Pointer parameters can share a pool (`void*`), since every pointer is an i32 in wasm.

### (b) emscripten `addFunction` with `-sALLOW_TABLE_GROWTH`

Each closure is a new table entry: either a JS wrapper (`addFunction(js, sig)`, 2.3× the trampoline cost per call, every call crosses into JS) or a wasm module generated at run time (fast, but one `WebAssembly.Module` compile per creation or per batch).

- No fixed limit.
- Needs the wasm signature string of every closure type. cgen would have to reimplement clang's wasm32 C ABI: sret, structs with one scalar field passed as that scalar (e.g. a one-field `Entity` would be `j`), the rest by pointer. A wrong guess fails at run time.
- emscripten only (not wasi), and `addFunction` entries are per worker, so closures created on one pthread can't be called on another.
- Needs `-sALLOW_TABLE_GROWTH` and exported runtime methods in every web build.

## Plan

1. Runtime (`vlib/builtin/closure`): a wasm32 branch (`$if wasm32`): `closure_get_data` returns a thread-local; pool type, create/release through pools; lifetimes and `closure_data` keep working through the existing `live` map; no `mmap`/`mprotect`.
2. cgen (`vlib/v/gen/c`): for `wasm32` targets, closure creation calls `closure__closure_create_in_pool(&pool_T, …)`; pools emitted once per translation unit, for every type used; N from `-d closure_pool_size=<n>` (default to be chosen).
3. V test in V's style (`vlib/v/tests/…`), plus the repro under emscripten.
4. Volery: release the executor's task closures (the leak) so pools aren't exhausted; headless app under emscripten with `-sGLOBAL_BASE=65536`.
5. Patch G: one section in `.v-patches/49692e6f-generic-fixes.patch` and PATCHES.md, after the roadmap thread says go.
6. Upstream PR on a fork against today's master; shown to the user, not opened.
