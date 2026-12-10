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

(filled in per task)
