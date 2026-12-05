// Module ecs is Volery's counterpart of Bevy 0.20.1's `bevy_ecs`: entities,
// storage, resources, queries and systems as structs (D1), change detection
// (D9), bundles (D10), commands, messages, schedules and a single-threaded
// executor. Spec: docs/phases/phase-02-ecs-core-and-headless-app.md; Bevy
// test inventory: tests_inventory.md.
module ecs

import volery.pkg.log as vlog

const logger = vlog.target('volery.ecs')

// Generic parameter names. A V bug (pinned in spikes/v_capabilities)
// miscompiles a type argument named like its generic parameter (a user type
// `D` passed to `[D]`). The ECS's generic parameters therefore use letters
// Bevy's tests and examples never use as type names: `K` for a component or
// bundle, `Q` for a query struct, `H` for a resource, `J` for a container's
// value and `N` for an `Or` alternatives struct.
