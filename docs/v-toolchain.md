# Approved isolated V toolchain

Run the existing entry point from a checkout named `volery`:

```sh
v run tools/check.vsh
```

`.v-version` remains the full upstream base commit. `.v-toolchain.json` additionally
pins the reviewed source patch (four files since 2026-11-15; why each part exists is in
[PATCHES.md](../PATCHES.md)) and the resulting source hashes. The
resolver deliberately also recognizes only this approved manifest; changing the
manifest is not implicit permission to bootstrap arbitrary compiler code.

Before **any** checker gate, `tools/toolchain` verifies this pin and resolves the
isolated compiler. A base-launched checker invokes the absolute isolated
`v_patched -nocache run tools/check.vsh`, propagates its exit status, and stops.
The second checker validates the receipt again. Its `@VEXE`, and therefore all
existing child checks (including shaders), identify the patched compiler. No
environment marker bypasses validation. The version gate still checks upstream
version metadata, but cannot be reached with a base-hash-only approval.

## Bootstrap and cache

Requirements: the exact base V installed normally, Git, a C compiler, and the
platform runtime prerequisites described below. Source paths cover
macOS, Linux and Windows on arm64/aarch64/x86_64 (Windows AMD64/ARM64 names are
normalized). Windows also requires `%SystemRoot%\System32\taskkill.exe` for bounded
process-tree cleanup. Network access to the public upstream Git repository is
needed for a clean build. No specific local source path is used.

`CC` defaults to `cc` on POSIX and `gcc` on Windows. If set, it must be one literal executable argument, not a
command line with flags; its exact value participates in cache identity and
receipt. Windows absolute executable paths may contain drive colons, backslashes
and spaces; shell/control syntax is rejected. POSIX paths cannot contain spaces.
Argument vectors are passed
without shell interpolation. The resolver disables interactive Git prompting,
global/system Git configuration and V's macOS compiler fallback. Bootstrap child
processes remove inherited `VFLAGS`, `VEXE` and `VROOT` from their environment.
Git/compiler environment overrides are removed case-insensitively on Windows,
matching Windows environment lookup. Git also receives `core.longpaths=true`.
The checker also clears those variables before self-reexecution and every gate.

Cache entries live under `.cache/toolchains/v/`, named by a 64-character SHA256
of labeled base, patch, OS/architecture, `CC`, flags and manifest fields. Full
identities remain in the receipt without lengthening Windows checkout paths.
The resolver:

1. Validates the installed base version, tracked manifest, and tracked patch.
2. Fetches and checks out **exactly** the approved upstream commit in the cache,
   applies only the tracked patch, and verifies both post-patch source hashes.
3. On POSIX (and Windows tinyc), copies only the existing bootstrap
   `thirdparty/tcc/lib/libgc.a` into the isolated tree, makes that copy read-only,
   and records its digest/platform. A missing required archive is a hard error;
   program compilation does not switch to `-gc none`.
4. Runs `BASE_V -nocache -cc CC -o CACHE/v_patched CACHE/cmd/v` (with `.exe` on Windows). The compiler's own
   bootstrap disables GC; programs retain the normal runtime GC behavior.
5. On Windows, primes a normal GC-enabled minimal program using the isolated
   compiler and selected CC, with probe source/output outside the compiler tree.
   GCC/Clang generate exactly `thirdparty/libgc/gc.o` from the pinned sources;
   MSVC additionally generates `thirdparty/libatomic_ops/atomic_ops.o`. Tinyc
   uses the copied archive. Installed sources/objects are never modified.
6. Records base, patch, manifest, source, bootstrap executable, built executable,
   and every platform-owned runtime file digest, plus platform, CC and flags in
   `receipt.json`.

The base installation is read-only input. Nothing is copied back or published.
Builds occur at the final path because V can embed `@VMODROOT`: moving an already
built checkout would risk a stale absolute root. An exclusive per-key directory
lock prevents two builders. The receipt is written last. Existing partial or
tampered entries fail closed, with no automatic rebuild or original-V fallback.
Every reuse verifies the manifest, receipt, bootstrap and GC input, compiler
binary, exact Git HEAD, and tracked source diff (only the approved two files,
with expected hashes; staged changes are rejected). The complete untracked and
ignored inventory must contain only the exact platform-owned runtime files above,
`v_patched` (`v_patched.exe` on Windows) and `receipt.json`, enabled as their build
phases finish. POSIX retains the three-file allowlist. Windows receipts must have
exactly the expected runtime keys and hashes for that platform/CC, not a broad
ignored-file exemption. Any regenerated runtime file with a changed hash is
rejected on reuse.
No untracked source injection is accepted. Caller authorization and all digest
checks precede any executable version probe; an arbitrary receipt path is never
executed.

Operations log literal argv, working directory, and output to
`.cache/toolchains/v/operation-*.log`. Git commands have a 180-second limit,
version commands 30 seconds, and bootstrap compilation 900 seconds; timeout kills
the process tree. SIGINT/SIGTERM handlers only store a `sig_atomic_t` cancellation
flag (a tiny standard-C header avoids tcc's potentially lock-backed atomics).
The 10ms command loop forwards POSIX cancellation to the process group, kills/reaps the
child and unwinds lock cleanup. Previous signal handlers are restored on return.
Only 64 KiB of command output is retained in memory; the full stream is logged.
On Windows, timeout/cancellation instead invokes the absolute System32 taskkill
with literal `/PID pid /T /F` arguments using `os.Process`, with a separate
10-second bound, then reaps the child. Missing prerequisites and unsuccessful
tree cleanup are explicit errors, not a silent parent-only termination.
Truncated parsed Git/version output cannot pass validation.
Locks do not wait. A failed checkout/build is left for
inspection; a stale lock after a crash also requires explicit operator attention.
With no active builder, move aside **only the reported entry/lock** before an
explicit retry. Never clear the entire cache as a recovery step.

To resolve/bootstrap without running checker gates:

```sh
v run tools/bootstrap_v.vsh
```

It prints the validated absolute compiler path (logs stay in the cache).

## Test definitions and scheduler handoff

These commands are definitions, **not evidence of execution**. Only run after
the lead grants the corresponding slot:

```sh
# Pure source/pin/identity tests; integration body skips without opt-in.
v -nocache test tools/toolchain

# Clean build, cache hit, normal GC-enabled program, binary tamper rejection,
# failed native build and partial-build rejection, and unchanged bootstrap/GC.
VOLERY_TOOLCHAIN_INTEGRATION=1 VOLERY_TOOLCHAIN_BASE_V=/absolute/path/to/base/v \
  v -nocache test tools/toolchain

# Final required end-to-end adoption check, including self-reexecution and gates.
v run tools/check.vsh
```

Integration tests create disposable fixtures only under this checkout's `.cache/`
and remove only those fixture trees. They fetch/build once for a clean fixture
and again with a deliberately missing CC for the failure case. The installed
compiler and its runtime archive must have identical hashes before/after.
The receipt and binary must remain byte-identical across a cache hit.

For the final checker run, retain the operation logs from both resolver passes:
the first may build; the second must validate the same entry, not rebuild it.
Confirm shader/format/vet/example/test invocations use the isolated `@VEXE`.
Additional negative cases for the validation slot: unsupported base, missing
bootstrap GC archive, tampered manifest/patch/source/receipt/archive, staged or
third-file source changes, CC/platform mismatch, stale lock, interrupted build,
and forged environment markers. Each must fail before repository gates, without
installed edits or fallback. No reference PNGs or project features are involved.

Cancellation validation definition: in a disposable clean fixture, send SIGINT
and then (in a separate fresh fixture) SIGTERM to the resolver while its child
build is active. Confirm the child process group exits, the resolver reports
cancellation, the per-key lock disappears, no receipt authorizes the partial
build, and retry rejects the partial directory. These signal checks are not run
by the normal unit suite. On Windows, additionally test a parent/child/grandchild
process fixture for taskkill timeout/cancellation cleanup, and missing taskkill
prerequisite rejection before launch. Set integration environment variables using
the shell's native syntax rather than the POSIX inline assignments above.

Windows/D3D runtime validation is **UNRUN**, not waived and not a pass claim.
The Windows slot must verify primed runtime object creation/reuse, each owned-file
tamper rejection, exact inventory rejection for any other artifact, and unchanged
installed compiler/runtime objects. Actual prerequisite, compilation and hash
failures are reported rather than hidden behind an OS rejection or GC fallback.

### Executed macOS adoption checks

The opt-in integration fixture passed on macOS ARM64: clean isolated build,
receipt-preserving cache hits through both callers, a normal GC-enabled
program, ignored/untracked inventory rejection, untrusted receipt rejection,
runtime/binary tamper rejection, and failed/partial-build rejection. Installed
compiler and GC hashes remained unchanged. The updated pure environment and
cache-key regressions also passed, and `v run tools/bootstrap_v.vsh` successfully
built and verified the actual project cache. Signal-cancellation and Windows
execution checks above remain unrun; these results do not imply those passes.
