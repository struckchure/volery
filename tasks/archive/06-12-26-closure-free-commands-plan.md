# Closure-free commands (CF2)

Task list: [06-12-26-closure-free-commands-todo.md](06-12-26-closure-free-commands-todo.md). Follows [archive/05-12-26-closure-free-systems-plan.md](05-12-26-closure-free-systems-plan.md).

## Why

The FPS-demo platforms thread hit the web closure pool at startup in `demos/fps` (256, `fn (mut World) !`): every `Mesh3d` / `Mesh2d` queues two closures through `camera.add_renderable` and `add_visibility_class`, because `EntityCommands.queue` wraps the given closure in a second one. Volery never frees closures, so a few hundred meshes fill the pool, and every spawn adds more (on desktop they stay in V's closure live set, a slow leak).

## Design

Bevy's `Command` / `EntityCommand` values, the V way: a custom command in the queue is a plain function `CommandFn = fn (arg voidptr, e Entity, mut w World) !` and a heap copy of its data, so queuing one makes no closure.

- `Commands.queue_command[K]` (`apply(mut w)`) and the new `EntityCommands.queue_command[K]` (`apply(e, mut w)`) store a copy of the value and a generic trampoline.
- The engine's own commands use that form: resource inserts, `despawn_all_where`, `insert_if_neq`, `remove`, `try_remove`, `remove_by_id`, `despawn`, entry commands, observer `trigger` / `add_observer` / `observe`, one-shot system commands, relationship bookkeeping, `add_child(ren)`, camera visibility classes, state transitions, focus moves, feathers' image, font and node patches.
- `EntityCommands.queue(f)` stores the caller's function as is (no wrapper). A caller's own capturing closure is still a closure; the engine makes none on these paths.
- Asset loads go to the IO pool with `spawn_data` (one closure per load before).

## Checks

Focused tests of ecs, asset, camera, state, input_focus, ui_widgets, feathers; `demos/fps` on the web at 256 in headless Chrome, plus `3d_scene` and `sprites`; native `demos/fps` scripted run if it has one.
