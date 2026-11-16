# volery.pkg.time

Bevy 0.20's `bevy_time` (`crates/bevy_time`): the `Time[T]` clock, its contexts, `Timer`, `TimerMode`, `Stopwatch`, `TimeUpdateStrategy`, the update logic of `time_system` and the fixed loop (Phase 1), and `TimePlugin`, which runs them in an App (Phase 2, T12). Specs: [Phase 1](../docs/phases/phase-01-foundation-libraries.md) §3.8, [Phase 2](../docs/phases/phase-02-ecs-core-and-headless-app.md).

```sh
V_MACOS_V3_NO_FALLBACK=1 v -W test time
```

```v
import time
import volery.pkg.time as vtime

mut fixed := vtime.Time[vtime.Fixed]{} // 64 Hz; zero values are Bevy's defaults
mut t := vtime.new_timer(2 * time.second, .repeating)
if t.tick(dt).just_finished() { /* … */ }
```

| File | What |
|---|---|
| `time.v` | `Time[T]`, `Empty`, `advance_by` / `advance_to`, cached seconds, the hourly wrap, `as_generic` |
| `real.v`, `virt.v`, `fixed.v` | The `Real`, `Virtual` and `Fixed` contexts and their methods; `update_virtual_time` |
| `timer.v` | `Timer`, `TimerMode`, `Stopwatch`, `tick_timers` |
| `strategy.v` | `TimeUpdateStrategy`, `update_time` (Bevy's `time_system`), `run_fixed_steps` (the clock side of `run_fixed_main_schedule`) |
| `plugin.v` | `TimePlugin`, `TimeSystem` (Bevy's `time_system`, in `First`), `RunFixedMainSchedule` (Bevy's `run_fixed_main_schedule`, in `RunFixedMainLoop`), message gating |
| `duration.v` | Rust's `Duration` conversions, exactly: `secs_f32`, `secs_f64`, `duration_from_secs_f32/f64`, `mul_f64`, saturating and checked arithmetic |

## Design

- **Durations are vlib's `time.Duration`** (i64 nanoseconds; spec §3.8), not a port of Rust's `Duration` (u64 seconds + u32 nanoseconds). Reasons:
  - Every V program already has it, it prints readably, and `16 * time.millisecond` reads like Rust's `Duration::from_millis(16)`.
  - It is one machine word, so `Timer` and `Time` stay small plain values.
  - Its range is ±292 years, which covers any game clock.
  - What Bevy's results depend on is how Rust converts durations to and from floats, and `duration.v` reproduces that bit for bit:
    - `as_secs_f32/f64` is `secs as f32 + nanos as f32 / 1e9`, so the cached seconds match Bevy's exactly.
    - `from_secs_f32/f64` rounds the exact value of the float to the nearest nanosecond, ties to even, so `Timer::from_seconds(0.01)` is 10 ms as in Bevy, not 9,999,999 ns.
    - `mul_f64` is `from_secs_f64(rhs * as_secs_f64())`.
  - Tests check these against the examples in Rust's own documentation.
- **Instants are `volery.pkg.platform.Instant`**, monotonic nanoseconds from vlib's `time.sys_mono_now()`.
- **`Time[T]` is one generic struct**:
  - Contexts: `Empty` (Bevy's `Time<()>`, the clock most systems read), `Real`, `Virtual` and `Fixed`.
  - Context-specific methods are declared on the concrete instance (`fn (mut t Time[Fixed]) expend() bool`). Calling one on another context is a compile error ("unknown method"), as in Bevy.
  - Each struct's zero value is Bevy's `Default`: field defaults give the 1 h wrap period, 250 ms `max_delta`, the 64 Hz timestep, and `Real.startup` set to now. So `Time[Virtual]{}` is `Time::<Virtual>::default()`.
- **Getters keep Bevy's names** (`t.delta()`, `t.elapsed_secs()`, `timer.duration()`) over private fields of the same names, which V allows.
- **No references:** `Timer`, `Stopwatch` and every `Time[T]` hold none (`isreftype` is false, tested), so they can live in noscan columns (D7). `tick_timers(mut []Timer, dt)` ticks a flat array of timers (docs/bevy/03 §4.4).

## Parity notes and divergences

- **Constructors are module functions:**
  - `Time::<Real>::new(i)` → `new_real_time(i)`; `Time::<Virtual>::from_max_delta` → `new_virtual_time_from_max_delta`.
  - `Time::<Fixed>::from_duration / from_seconds / from_hz` → `new_fixed_time_from_*`.
  - `Time::new_with(c)` → `new_time_with(c)`.
  - `Timer::new` / `Timer::from_seconds` → `new_timer` / `timer_from_seconds`; `Stopwatch::new` → `new_stopwatch`.
  - `TimerMode` values are `.once` and `.repeating`.
- **`tick` returns a copy** of the timer or stopwatch, so Bevy's chain `timer.tick(dt).just_finished()` works.
- **`Time::<Fixed>::expend` is public:** Bevy keeps it private to its fixed loop, but Phase 2's loop lives in the App module. `run_fixed_steps(mut current, mut fixed, virt, step)` is that loop's clock logic.
- **`time_system` is `update_time`.** It takes the render world's instant as an option argument (`sent_time`) instead of reading a `TimeReceiver` channel; the channel and its warning belong to Phase 2.
- **`TimeUpdateStrategy`** is a V sum type of `Automatic`, `ManualInstant{instant}`, `ManualDuration{duration}` and `FixedTimesteps{n}`.
- **Panics match Bevy's asserts and messages**: zero `max_delta`, timestep or wrap period; negative or non-finite speed or timestep; time moving backwards in `advance_to`; `Timer.remaining` when elapsed was set past the duration (Rust's `Duration` subtraction).
- **Smaller range:** durations beyond ±292 years panic in the float conversions, where Rust's u64 seconds reach further.
- **Logging:** the "delta time larger than maximum delta" message goes through `volery.pkg.log` at debug level under the target `volery.pkg.time`, as Bevy logs it with `debug!`.
- **`TimePlugin`** (T12) adds Bevy's resources and systems. `Time` is `Time[Empty]`. `TimeUpdateStrategy` is a sum type, so it is inserted with a cast: `a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{d}))` (without the cast, V infers `ManualDuration` as the resource type). Message gating is Bevy's: the registry starts `waiting`, `signal_message_update_system` runs in `FixedPostUpdate`, and buffers swap only after `FixedMain` ran.
- **Getters take `&Time[T]`** (T12): a V bug miscompiles a value-receiver method of a generic struct instance called on a `Res[...].get()` result in user code (`time.get().delta()`), so `Time[T]`'s methods have pointer receivers. Values still call them as before.
- **Not provided yet (Phase 3):** the `TimeSender` / `TimeReceiver` channels (pipelined rendering), run conditions (`on_timer`, …) and delayed commands; `TimePlugin` leaves out Bevy's delayed-command systems.

## Tests

The tests are external (`module main`, `import volery.pkg.time as vtime`). V cannot compile a module called `time` that imports vlib's `time` as an internal test, because the test build names the module plain `time`.

| File | Source | Tests |
|---|---|---|
| `time_test.v` | Bevy `time.rs` | 5 of 6, plus 1 of our own |
| `real_test.v` | Bevy `real.rs` | 3 of 3, plus 1 of our own |
| `virt_test.v` | Bevy `virt.rs` | 7 of 7, plus 1 of our own |
| `fixed_test.v` | Bevy `fixed.rs` | 3 of 3, plus 1 of our own |
| `timer_test.v` | Bevy `timer.rs` | 9 of 9, plus 1 of our own |
| `behaviour_test.v` | spec §3.8 | one test per behaviour row, plus `isreftype` and `ManualInstant` |
| `duration_test.v` | Rust std `Duration` docs | conversions and rounding |
| `plugin_test.v` | Bevy `lib.rs` | 3 of 3, plus 1 of our own (Phase 2, T12) |

- **Bevy tests ported:** 30 of 31 in the clock files and `lib.rs` (`common_conditions.rs` and `delayed_commands.rs` have one App test each, for Phase 3), with Bevy's names (`timer.rs`'s get the `test_` prefix V requires). The missing one is `test_advance_to_backwards_panics` (`time.rs:481`), a `should_panic` test: V tests cannot catch a panic.
- **Virtual-time tests:** Bevy's call the private `advance_with_raw_delta`. The ports feed the same raw delta through the public path, `update_virtual_time` with a real clock whose last delta is that value, and check the generic clock matches.
- **Spec §3.8 behaviour rows**, each run through `update_time` and `run_fixed_steps`:
  1. First `Real` delta is 0.
  2. `max_delta` clamps steps to 250 ms.
  3. Pause and speed scale virtual time.
  4. 64 Hz fixed steps carry `overstep`, with at most 16 steps after a hitch; `FixedTimesteps(n)` runs exactly n steps.
  5. `elapsed_wrapped` wraps hourly.
  6. A repeating timer carries overflow and reports multiple finishes in one tick.
