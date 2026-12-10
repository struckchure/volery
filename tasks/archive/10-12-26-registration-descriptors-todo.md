# One specialisation per registered type: tasks

Plan: [10-12-26-registration-descriptors-plan.md](10-12-26-registration-descriptors-plan.md).

- [x] RD1 Registration by descriptor function (`Components.register_with`)
- [x] RD2 Bundle path specialised for real bundles only
- [x] RD3 Resources inserted through a non-generic core
- [x] RD4 Required components without per-type id and insert functions
- [x] RD5 Reference walker skips fields that cannot hold a reference (measured: no gain, reverted)
- [x] RD6 Plugins: plain `type_key`, unchained `add_plugins`
- [x] RD8 `init_resource` without the `insert_resource` shim
- [x] RD9 Resource entities spawned by component id; no `ResourceBundle[H]`
- [x] RD10 `component_descriptor` counts fields without building their `FieldData`
- [x] RD7 Final checks and results in the plan
