# Plan: compiler patch F — wasm32 null-page guard (vlang/v#33307)

Written 2026-12-05. Todo: [05-12-26-v-patch-f-wasm-null-page-todo.md](05-12-26-v-patch-f-wasm-null-page-todo.md).
Context: Phase 12 T12h ([todo](archive/05-12-26-phase-12-platform-breadth-todo.md)), [PATCHES.md](../PATCHES.md) A–E.
Issue: [vlang/v#33307](https://github.com/vlang/v/issues/33307).

## Problem

`vlib/builtin` treats any pointer at or below `0xFFFF` as nil: `vmemcpy`, `vmemmove`, `vmemcmp`, `vmemset` and `string_content_equal` in `cfns_wrapper.c.v`, and `string.index_`, `starts_with` and `ends_with` in `string.v`. On wasm32, linear memory starts at 0 and emscripten puts static data and the stack in the first 64 KiB. So copies from the stack are dropped (map stores are lost: `m[42] = 7; println(m[42])` prints 0), `vmemcmp` reports different buffers as equal, and string searches on stack data fail. The current workaround is linking with `-sGLOBAL_BASE=65536`.

## Intent of the guard (git history, V master)

- `087211f` (2026-02-27, "v2: lots of ssa and arm64 fixes for self hosting"): `if n == 0` became `if n == 0 || u64(dest) <= 0xFFFF || …` in the four wrappers, along with the same checks in `string.v`. This is a null-page check: hosted platforms never map the first 64 KiB, so such pointers are nil or garbage.
- `77337cc` (#30860): `u64` → `usize`, for 32-bit warnings. `fca9fad` (#31113): `usize` → `uint`, which is still pointer-width. Neither changes the meaning.

The check is correct wherever the first 64 KiB are unmapped, but not on wasm32.

## Fix

One inline helper in `vlib/builtin/builtin.v`, `is_null_page_ptr(p voidptr) bool`: `p == nil` under `$if wasm32` (true for every wasm32 OS: emscripten, wasi, bare), `uint(p) <= 0xFFFF` elsewhere. All eight call sites use it. Native C output is the same `(size_t)p <= 0xFFFF` check.

Test: `vlib/v/tests/wasm32_emscripten_low_address_memory_test.v` runs one probe (map stores, the four wrappers on stack buffers, string helpers on stack strings) natively, then for `wasm32_emscripten` with emcc and node when both are installed, and expects the same output from each.

## Steps

1. Develop on a private copy of the patched V source (done in the scratchpad; the shared V untouched).
2. Volery: add the change to `.v-patches/49692e6f-generic-fixes.patch` as section F, after a "go" from the roadmap thread. Document it in PATCHES.md and update T12h.
3. Upstream: a branch on the user's fork of vlang/v, rebased on today's master. Show the diff and PR text; the user opens it.

## Patch H: emscripten builds (G is the wasm closures patch, another thread) (local only, user 2026-12-05: "do local patch for it first, don't upstream it")

- **Loader looks for `out.wasm`.** V runs emcc with `-o out` in a build directory and moves only `out` to the requested name; emcc writes the `-o` stem into the loader, which then looks for `out.wasm`. Fix: the emscripten C compiler output is named after the final file, and the files emcc writes beside it (`.wasm`, `.wasm.map`, `.data`, `.js` of an `.html` output, workers) are moved next to the output. Such builds skip the program-executable cache, which keeps a single file.
- **`v_install_segfault_handler` missing.** `segfault_handler_nix.c.v` declares and calls it and links the host-built `segfault_handler_nix.o` (a macOS object, into a wasm link) on every non-native C target. wasm32 has no signals: both `$if`s now exclude `wasm32`, so C output needs no stub and direct builds no host object.
- **Patch E narrowed to C output.** E kept Boehm for every C build for emscripten, iOS and Android, so a direct build (`-o x.js`, `-o x.html`) without `-gc none` failed on `gc.h`. Boehm is now kept only when the output is C (`-o x.c` / `-o -`), as E's own documentation says.
- Test: `vlib/v/tests/wasm32_emscripten_direct_build_test.v` (`.js` and `.html` outputs run or are complete; C output links without a stub). Fails without the fix (3/3), passes with it.
- Not fixed: V's `project_compiling_to_wasm` test now gets past both earlier failures, but its last assertion fails because the emscripten build picks `abc_notd_wasm32_emscripten.c.v` (`_d_`/`_notd_` file selection), a separate issue.
