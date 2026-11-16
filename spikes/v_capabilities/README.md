# V capability suite (T2)

Pins every compiler behaviour the Volery designs rely on, on the V version in `.v-version` (V 0.5.2 `fe88363`). Run it on every V re-pin:

```sh
V_MACOS_V3_NO_FALLBACK=1 v -W test spikes/v_capabilities
```

`tools/check.vsh` runs it as part of the normal checks. Tests also pin **known limits**: if one of those starts passing, a workaround can be dropped.

## Results on `fe88363` (2026-11-09)

| Feature | Used by | Result | Test |
|---|---|---|---|
| `f.is_mut` for fields in the `mut:` section | D1 write access | Works | `comptime_test.v` |
| `f.is_option` for `?&T` fields | D1 optional components | Works | `comptime_test.v` |
| `f.attrs` on fields (`@[optional]`) | D1 optional params | Works; field attributes need no schema and pass `-W` | `comptime_test.v` |
| `T.attributes` with `@[attribute]` schemas, `$if a is Schema` | D1 component options, D10 `@[Bundle]` | Works, no warning under `-W` | `comptime_test.v` |
| Undeclared struct attribute | spec errata | Warning ("unknown attribute"), an error under `-W` | `compile_test.v` |
| Attribute schema from another module | D10 `@[Bundle]` in user code | In the fixture layout, users write `@[ecs.Bundle]`. **In the repo (Phase 2 T13b)** V wants the full path, `@[volery.ecs.Bundle]` (`@[ecs.Bundle]` is an "unknown attribute" warning, an error under `-W`), and parses it as two attributes, `volery.ecs` and `Bundle`, so `$if a is Bundle` never matches. `ecs` also matches attributes by name (`$if a.name == 'Bundle'`). **Since the modules moved to `pkg/` (2026-11-15)** `$if a is Bundle` no longer matches `@[ecs.Bundle]` in the fixture either (it now prints `false`); only the name match works | `compile_test.v` (layout fixture), examples |
| `T.methods` and `t.$method()` | D1 hooks | Works | `comptime_test.v` |
| `isreftype(T)` | D7 column kinds | Works: false for plain-value structs, true for `string`, `&T`, arrays | `comptime_test.v` |
| `typeof[T]().idx` | D13 registration | Works; a stable but sparse int, so registries map it to dense ids | `comptime_test.v` |
| Type inferred from a field value, `fn f[T](_ &T)` called with `d.$(f.name)` | D1 component ids | Works | `comptime_test.v` |
| Address of a `?&T` field (`&item.hp`) | D1 optional components | **Fails** ("cannot take the address of an Option field"). Not needed: see the next row | `compile_test.v` |
| Comptime assignment to a read-only `?&T` field, `m.$(f.name) = opt`, with `T` inferred by `fn f[T](_ ?&T)` | D1 optional components | Works: comptime field access skips the mutability check, as it does for method calls. Queries fill `?&T` fields this way | `comptime_test.v` |
| `__offsetof(T, $(f.name))` | D1 field offsets | **Fails** (parse error). Offsets come from `&item.$(f.name)` minus the item's address | `compile_test.v` |
| Generic call with `f.typ` as the type argument, `f[f.typ]()` | — | **Fails** (C error: undeclared function). Use inference from the field value | `compile_test.v` |
| `$if f.typ is SomeInterface` on generic structs (`With[T]`, `Res[T]`) | D1 field classification | Works | `comptime_test.v` |
| `$if f.typ is With` against a generic base type | — | **Never matches**. Classify through an interface | `comptime_test.v` |
| Method call on a field value inside `$for` | D1 filters | Works | `comptime_test.v` |
| `$if f.typ is g.typ` (two field types) | D10 duplicate detection | **Unsupported**: "unknown type" in plain code, **silently never matches** in generic code. Duplicates are checked at a bundle's first use | `comptime_test.v` |
| Generic inference from `&param` inside `$for a in T.attributes` | D10 bundles | **Bug**: infers the pointer type (`&Mover`). Pass type arguments explicitly there | `comptime_test.v` |
| Generic `mut` method called on a chained `&T` result (`a.f().g[T](x)`) | Phase 2 `App` chaining | **Bug**: the generic call gets a copy of the receiver, so its change is lost. Plain methods chain correctly. `App` is a handle over a shared `AppState` | `comptime_test.v` |
| Generic call inside module `ecs` with a bare `ecs` type, the generic returning its type parameter (`get_resource[Schedules]() ?&H`, `resource_mut` → `Mut[H]`), in a `module main` program that imports `volery.app` and defines a system | Phase 2 T12 | **Bug**: the instance is emitted with the return type resolved in `main` (`Mut_main__Schedules`) or not at all; C compile fails. No small reproduction found. `ecs` reaches its own resources by component id (`ecs/builtin_resources.v`) | `time/plugin_test.v`, examples |
| Value-receiver method of a generic struct instance called on `Res[...].get()` in user code (`time.get().delta()`) | Phase 2 T12 | **Bug**: the `&T` result is passed where `T` is expected (C error). No small reproduction found. `Time[T]` methods take `&Time[T]` | `time/plugin_test.v` |
| User struct named like a type of the generic's module (`Tick` vs `ecs.Tick`) passed to `ecs.system` | Phase 2 T12 | **Bug**: resolved as the module's type inside the generic ("unknown method `Tick.run`"). Rename the user type | — |
| Dotted import whose last part names a vlib module (`volery.time`), made from a file beside a directory of that name (the repo root) | Phase 2 T13a | **Bug** (V driver's module identity): the import gets the short identity `time`, shared with vlib's `time`; `import time` elsewhere then resolves to the wrong module or C declarations come out of order. The plugin groups live in `volery.internal` | examples |
| Struct with a field of another module's generic instance (`ecs.ResMut[FrameCount]`), when the code that instantiates it is pruned as unused | Phase 2 T13a | **Bug**: the struct is still emitted but the instance type is not declared (C error), or the field gets another instance's type (`MessageWriter[AppExit]` emitted as `Messages[AppExit]`). `-no-skip-unused` avoids it. `App.empty` builds `app`'s own system configs so they are always kept. No small reproduction found | examples |
| `$compile_error` inside a generic `$if` branch | D10 duplicates, immutable components | Works: fires only for the instantiation that reaches it | `compile_test.v` |
| `$for v in E.values` | T10 enum mirrors | Works | `comptime_test.v` |
| `$if volery_x ? {}` with `-d volery_x` | Feature flags | Works | `compile_test.v` |
| Imports inside `$if !flag ? {}` | Opt-out feature flags | Works; the module is left out of the binary when the flag is set | `compile_test.v` |
| Repeated `_` field names | spec errata | **Fails** ("duplicate"). Filters need real names | `compile_test.v` |
| `@[aligned: 16]` | D20 SIMD types | Works: `Vec3A` is 16 bytes, array elements and heap values are 16-aligned | `memory_test.v` |
| `sizeof(int)` | All storage code | **8 bytes** on 64-bit targets; `isize` is deprecated. Use `u32` / `i32` where size matters (entity ids, rows, ticks, C structs) | `memory_test.v` |
| `malloc_noscan` | D7 plain-value columns | Works, survives `gc_collect()` | `memory_test.v` |
| Strings held only in `malloc` (scanned) memory | D7 reference columns | Survive `gc_collect()` | `memory_test.v` |
| Indexing a `&string` pointer (`p[i]`) | — | **Broken**: generates invalid C. Wrap the string in a struct | `compile_test.v` |
| Partial `C.` struct declarations, nested fixed arrays | D3 sokol bindings, D2 SDL3 | Works; undeclared fields are zero-initialised, layout comes from the header | `cinterop_test.v` |
| C enum constants (`C.NAME`) | T10 enum checks | Works without declarations | `cinterop_test.v` |
| A module named like a vlib module (`volery.math`) importing that vlib module | D4 layout | Works, with or without an alias | `compile_test.v` |
| `$for a in T.attributes` on an instance of a generic struct (`Gen[int]`) | Phase 2 `ResourceBundle[R]` | **Fails silently**: the struct's attributes are not seen (they are on a plain struct). Build such bundle infos by hand | `comptime_test.v` |
| A type argument named like the generic parameter (`make[D]()` where both are `D`, across modules) | Phase 2 generic parameter names | **Miscompiled**: `for item in iter` over `next() ?D` types `item` as `int`. Volery's generic parameters use letters Bevy's tests and examples never use as type names (K, Q, H, J, N) | `compile_test.v` |
| Closures capturing `mut` values | D1 `each(fn)` | **Captures are copies**: ints and arrays do not write back; captured references (`&T`, heap structs) do | `closures_test.v` |

## Findings that affect the designs

1. **V's macOS fallback compiler.** When a build fails, V's driver silently retries with an older bundled compiler (`~/.cache/v/v1-fallback`). That compiler ignores `@[aligned: 16]`, and the retry hides regressions. `tools/check.vsh` and these tests set `V_MACOS_V3_NO_FALLBACK=1`. Builds should set it too.
2. **`each(fn)` and closure state.** A user who writes `mut count := 0; q.each(fn [mut count] (m Moving) { count++ })` gets 0 back. The cursor form `for mut m in q.iter_mut()` has no such trap, so it is the documented default; `each` documents the rule and suggests capturing a reference. Feeds T7.
3. **Field classification goes through interfaces.** `With[T]`, `Changed[T]` and the other markers implement small interfaces; `$if f.typ is Filter` picks them out. Confirms the approach in the D1 notes.
4. **User code writes `@[ecs.Bundle]`**, not `@[Bundle]`: attribute schemas are module-qualified like types. The roadmap's D10 example changes accordingly.
5. **`$compile_error` works in generic branches**, so the immutable-component check can be a compile error. D10's duplicate-component check cannot: comparing two field types at compile time is unsupported (and silently false in generics), so it runs at a bundle type's first use (spike T6).

- **Chained call on a returned `&T` from a `mut` closure parameter (2026-11-13, Phase 3 T7).** Inside `fn (mut c EntityCloner) { c.deny_all().allow[B]() }`, where `deny_all` returns `unsafe { c }` as `&EntityCloner`, the change made by `allow` is lost; separate statements work. Volery's builder methods that may be called on parameters return nothing instead of chaining.
- **Option result passed straight into an option parameter (2026-11-13, Phase 3 T10).** In a generic function, `C{}.compute(current[S](w))`, where `current` returns `?S` and `compute` takes `?S`, gave the callee none; assigning the result to a local first works. Seen once in `state/derived.v`; worked around there.
- **Generic world calls from a helper function in another module (2026-11-13, Phase 3 T11).** In `transform/propagate.v`, `w.get[Transform](e)` returned none inside a helper `fn propagate(mut w ecs.World, …)` while the same call in the system's `run()` found the component; `w.get_mut[GlobalTransform]` from that module also failed at C compile (`ecs__Mut_GlobalTransform` undeclared). Workaround: look up ids once in `run()` and use `get_by_id` / `get_mut_by_id` with pointer casts in helpers.
- **`opt == none` in that same helper context was always false**; `if _ := opt { … }` works.
- **Generic call inside a closure in module `volery.time` breaks other code (2026-11-13, Phase 3 T12).** Adding `w.resource[Time[Empty]]()` inside a closure in `time/conditions.v` made existing `Time[Fixed]` / `Time[Virtual]` mut methods (`expend`, the `max_delta` clamp) run on copies in every program that called that function, so `RunFixedMainSchedule` looped forever. Likely the `time` name shared with vlib's `time.Time`. Workaround: no generic `Time` access from closures in that module; the deadline is set by the system instead.
- **Chained mut call on `get_mut()` result (again).** `fixed.get_mut().expend()` ran on a copy once the above appeared; `time/plugin.v` now uses locals.
- **Resource type ids diverging within one module (2026-11-13, Phase 5 T11).** In `volery.render`, a resource inserted with `sw.insert_resource(X{})` in the plugin's `build` was registered (`component_id[X]` = 6) but `component_id[X]` returned none when called from a module function used as the sub-app's extract closure, in the same world. Workaround: render-internal state lives in one heap `RenderContext` captured as a `voidptr`.

## Cross-module consts in field defaults dropped (found 2026-11-13, Phase 5 T8)

In a large module graph (camera tests importing app, asset, image, mesh, window), the C code for
`transform.GlobalTransform{}` used `math__affine3a_identity`, and after a first workaround
`math__vec3_one`, but neither const was emitted (`use of undeclared identifier`). The const's only
use in that build was the default of a field in another module. Workaround: field defaults that
cross modules use literals or function calls on literals
(`math.affine3a_from_scale(math.Vec3{1, 1, 1})`).

Related: when a build fails on macOS, V retries with an older bundled compiler (`v1-fallback`), which
can take 7+ minutes and reports unrelated parse errors. Set `V_MACOS_V3_NO_FALLBACK=1` for manual
runs (`tools/check.vsh` already does).

## Function fields in generic system structs (found 2026-11-13, Phase 5 T11)

A field of function type (`prepare fn (a &A, mut ctx RenderContext) !G`) in a generic system struct is
walked by the ECS param machinery, and the pinned V emits calls to `ecs__fetch_params_T_fn_ptr_…`
instances it never declares (C compile error). `?fn` fields happened to work in `extract`. Workaround:
keep the function in a `@[heap]` holder struct and store it in the system as a `voidptr`
(`render/render_asset.v`).

## Aliased generic types in comptime code (found 2026-11-13, Phase 5 T14)

- `$if T is math.Vec2` (where `pub type Vec2 = Vec2T[f32]`) never matches, and copying a field of such
  a type into a local inside `$for f in M.fields` (`v := m.$(f.name)`) emits the alias as an undeclared
  C type. Match the generic type (`$if T is math.Vec2T[f32]`), and in field loops guard by
  `$if f.typ is …` so other types are never instantiated.
- `$if T is $array_fixed` did not match a `[2]f32` (its `T.name` printed as `[]f32`); `$array` does.
- `$compile_error` in a generic's fallback branch fires for every type the generic is instantiated with,
  even when a runtime check means it never runs; use `panic` there.

## Same-module component ids from the render extract closure (found 2026-11-13, Phase 5 T15b)

Inside `render`'s `pre_extract` closure (and helpers it calls), `main.register_component[T]()` for a
type declared in `render` itself (`Screenshot`, `Msaa`, `Hdr`) returned an id of a different type
(id 2), so entities spawned with that component were never found. Types from other modules
(`camera.Camera`, `window.Window`) resolve correctly. Workaround: register render's own components
in `RenderPlugin.build` and keep the ids on `RenderContext.ids`.

## Fixed-array field defaults in nested structs (found 2026-11-13, Phase 5 T13c)

A fixed-array field with a default (`r [2]f32 = [f32(0.2), 0.7]!`) is correct in `In{}`, but when
`In` is a field of another struct initialised without it (`Out{}.i.r`), the array holds garbage
(`[1.86e+09, 0.0]`). Reproduced in a 10-line program. Workaround: scalar fields
(`ColorGradingGlobal.midtones_start` / `midtones_end` in `render/tonemapping.v`).

## Struct attribute schemas with arguments from another module (found 2026-11-13, Phase 5 T14b)

`@[volery.pbr.Material(fragment: 'shaders/x.glsl', alpha: .blend)]` on a struct in another module
reaches `$for a in M.attributes` as four plain attributes: `volery.pbr`, `Material`, and one per
argument named `<Schema>_<field>` with the value as text (`Material_fragment` =
`shaders/x.glsl`, `Material_alpha` = `.blend`); `$if a is Material` never matches. Inside the
schema's own module, `@[Material(...)]` matches `$if a is Material` with typed fields, and the
full-path form loses its arguments. `pbr.MaterialPlugin` reads both forms.

## Matching generic struct field types from another module (found 2026-11-13, Phase 5 T14b)

In `$for f in M.fields`, `$if f.typ is asset.Handle[image.Image]` never matched a field of that
type (`M` in another module), and `$if f.typ is ?asset.Handle[image.Image]` is a parse error. An
interface with the struct's field (`interface ImageHandle { id asset.AssetId[image.Image] }`)
matches plain fields; option fields are unwrapped by passing `m.$(f.name)` to
`fn g[T](v ?T)` and testing `$if T is ImageHandle` there (`pbr.texture_keys`).

## `@[has_globals]` is per file (2026-11-13, Phase 5 T14b)

`__global` needs `@[has_globals]` above `module` in the same file; the attribute in another file
of the module does not cover it.

## Long chains of generic method calls (found 2026-11-13, Phase 5 T14b)

`examples/shader/shader_material.v` with 13 chained `App` calls (`add_plugins[P]` ×11,
`add_systems` ×2, `run`) made the compiler exceed its 10 GiB memory limit after about 70 s; 12
calls built in under 3 minutes at 0.5 GiB, and so did 13 split over two statements. Workaround:
split long plugin chains into two statements.
