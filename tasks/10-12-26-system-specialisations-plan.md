# System and resource-access specialisations

Goal: fewer generic specialisations per system type, per resource access and
per message type, so a game builds faster. Behaviour and public API stay the
same; the run and fetch paths do no extra work.

Task list: [10-12-26-system-specialisations-todo.md](10-12-26-system-specialisations-todo.md)

## Baseline (starter game, branch `bi-sys` at 895d785)

10,521 C functions, 60.57 G instructions retired, generics stage 2.75–3.25 s,
whole build 6.3–7.5 s (the machine was shared, so wall times vary).

| Family | Count |
| --- | --- |
| `system`, `system_init`, `system_run`, `system_input`, `system_trigger`, `set_system_input`, `set_observer_trigger` | 90 each |
| `init_params`, `fetch_params` | 98 each |
| `World.get_mut` / `World.get_resource_mut` / `Mut.bypass` / `Mut.get_mut` | 55 / 53 / 51 / 37 |
| `World.get` / `World.get_resource` / `World.resource` | 45 / 38 / 18 |
| `fetch_resource` | 23 |
| `Messages.update` / `World.add_message` / `App.add_message` | 48 each |
| `Messages.write` / `World.write_message` | 45 / 33 |

## Tasks

- SS1: a system type gets `In` and `On` setters only when it has such a
  field; the setter is the boxed function itself (no wrapper).
- SS2: `system_init` and `system_run` walk the system's own fields; the
  `init_params` / `fetch_params` helpers stay for param groups, pipes,
  conditions and `SystemState`.
- SS3: resource accessors go through non-generic by-id functions
  (`get_resource`, `resource`, `get_resource_mut`, `fetch_resource`), so they
  stop pulling in `World.get[H]` / `World.get_mut[H]`.
- SS4: message update and `write_message` use the by-id resource pointer, so a
  message type no longer needs `get_resource_mut`, `get_mut` and `Mut` methods.
- SS5: the per-frame message update swaps the buffers itself, so a message
  type does not need `Messages.update` as well as the registered function.
- SS6: measure, headless example, record results.

## Results

Starter game, macOS, pinned V, measured on 2026-12-10 while other builds
were running on the machine. Instructions retired are of the V process only
(not the C compiler) and vary by about 0.5 G between runs; wall times vary
more, so the function count is the figure to trust.

| | Before | After |
| --- | --- | --- |
| C functions | 10,521 | 9,587 (-934, 8.9%) |
| Instructions retired, V to C only, 4 runs | 59.85–60.04 G | 56.73–57.56 G |
| Instructions retired, whole build, 3 runs | 60.05–60.57 G | 57.41–57.73 G |
| Generics stage, 3 runs | 3.25–3.88 s | 2.87–3.13 s |
| Whole build, 3 runs | 7.47–8.32 s | 6.54–7.06 s |

C functions after each task: SS1 10,163; SS2 9,983; SS3 9,737; SS4 9,635;
SS5 9,587.

| Family | Before | After |
| --- | --- | --- |
| `system`, `system_init`, `system_run` | 90 each | 90 each |
| `system_input`, `system_trigger`, `set_system_input` | 90 each | 0 |
| `set_observer_trigger` | 90 | 2 |
| `init_params`, `fetch_params` | 98 each | 8 each |
| `World.get_mut` / `World.get_resource_mut` | 55 / 53 | 2 / 18 |
| `Mut.bypass` / `Mut.get_mut` | 51 / 37 | 16 / 4 |
| `World.get` / `World.get_resource` / `World.resource` | 45 / 38 / 18 | 7 / 24 / 18 |
| `fetch_resource` | 23 | 0 (one plain function) |
| `Components.component_id` | 96 | 30 |
| `Messages.update` | 48 | 0 |
| `World.add_message` / `App.add_message` | 48 each | 48 each |
| `Messages.write` / `World.write_message` | 45 / 33 | 45 / 33 |

Notes:

- The pinned V loses a `$for` variable after a call to another generic
  function that itself has a `$for` (`unknown $for variable`, seen in the
  `pkg/ecs` tests, not in the game build). `system_init` therefore makes
  one call per struct field, to `init_group`.
- `system_init` / `system_run` repeat the field walk of `init_params` /
  `fetch_params`, and the registered message update repeats
  `Messages.update`. Each pair has a comment that names the other.

Left alone, each under about 50 functions or outside this plan:

- `Messages.write` written out in `write_message` (about 32).
- `system_init` and `system_run` as one function (90, same amount of code).
- `get_resource` 24, `resource` 18, `get_resource_mut` 18,
  `contains_resource` 14: one cast per type and accessor, as intended.
- Plugins, in `pkg/app`: `type_key[P]` (55) could take a type index, and
  `add_plugins` could hold `try_add_plugins`' body (46).
