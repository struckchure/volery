// Module ecs is Volery's counterpart of Bevy 0.20.1's `bevy_ecs`: entities,
// storage, resources, queries and systems as structs (D1), change detection
// (D9), bundles (D10), commands, messages, schedules and a single-threaded
// executor. Spec: docs/phases/phase-02-ecs-core-and-headless-app.md; Bevy
// test inventory: tests_inventory.md.
module ecs

import volery.log as vlog

const log = vlog.target('volery.ecs')
