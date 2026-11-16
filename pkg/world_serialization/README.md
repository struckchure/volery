# Reflected and typed worlds

`DynamicWorld` captures reflected components/resources, serializes RON, and
instantiates through the existing registered-component/entity-mapping APIs.
`DynamicWorldRoot` retains the original reflected scene workflow.

`WorldAsset` is a separate typed, in-memory scene asset. It contains an immutable
`WorldBlueprint` and `[]asset.ExplicitDependency`. The blueprint contract is:

```v
instantiate(mut world ecs.World, root ecs.Entity) !WorldInstance
```

Implementations create descendants beneath `root` and return their top-level
entities in `WorldInstance.entities`. They must preflight unsupported content
before mutation, never overwrite existing components/resources or remove
existing entities, and clean up newly created entities if explicit instantiation
fails. Supplying missing root defaults after preflight is allowed.
Asset/resource registration belongs to the App. The blueprint must not create
replacement asset stores. This is not a serialization interface.

`WorldAsset.instantiate` supports explicit calls with a live root.
`WorldAssetRoot{handle}` opts into scheduled spawning through
`WorldSerializationPlugin`. The plugin waits for loading, instantiates once,
inserts `WorldInstance` on the root and triggers `WorldInstanceReady`.
The root requires an identity `Transform` (preserving an authored one), so
spatial descendants can propagate through `TransformPlugin`. Installing that
plugin remains application policy.
Handle changes or asset revision changes stage a replacement before removing
the previous hierarchy. Pending or failed replacements preserve the previous
instance. `WorldAssetDiagnostics.errors` records failures by root entity bits;
one root's failure does not abort other scene spawns or the App schedule.
Removing the root component cleans the imported hierarchy without despawning
the root. Root despawn recursively removes children through ordinary ECS hierarchy.
`WorldAssetRoot` and `DynamicWorldRoot` are mutually exclusive on an entity.
Both schedulers reject a mixed root before spawning.

Interface payloads are opaque to automatic D11 traversal. Every handle hidden
in a blueprint must be represented in `WorldAsset.dependencies` using
`asset.ExplicitDependency{handle.id.untyped()}`. These are plain dependency ids,
not independent strong leases. The owning WorldAsset store retains them;
root components retain their WorldAsset; spawned components retain their own
mesh/material handles independently.

`DynamicWorld` implements `WorldBlueprint`, so it can be placed in a typed
WorldAsset without losing the existing reflected mapping path. A DynamicWorld
blueprint with resources is rejected before entity creation: a root-owned
resource restore policy is not defined. Ordinary reflected `write_to_world`
still supports resources outside this typed root workflow. `gltf_scene` implements
the blueprint for typed glTF components and actual published asset handles.
