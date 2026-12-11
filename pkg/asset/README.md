# Asset lifetime

`Handle[A]` remains a copied id. `Assets.retain(handle)` creates a
`StrongHandle[A]`; `retain()` creates an independent claim, while ordinary V
copies alias the same claim. Call `release()` explicitly. `pin`/`unpin` are
balanced raw-id operations. Removing an asset immediately invalidates the
storage entry and its ownership record; old strong claims cannot affect a
recycled index or reinserted UUID.
Index zero is reserved for the invalid/default handle; the first allocated
asset uses index one. Explicit reinsertion reclaims the slot from the allocator
so a subsequent `add` cannot silently overwrite it.

Automatic field claims and explicit leases are independent. If a strong
wrapper is itself stored in a visited component/resource/asset, its public
`handle` field is also an automatic claim. Releasing the lease does not remove
that stored field; cache eviction should remove/rewrite the entry and release
its explicit lease. Ordinary wrapper copies still alias just one explicit lease.

## Components

ECS generates visitors for handle-bearing values, including nested structs,
options, arrays and map values. Borrowed pointers are not followed. Structural
insertion, replacement, removal and despawn retain/release claims separately
from user hooks. Bulk clearing releases claims too.

Mutable access journals entity/component identities, not storage pointers:

- `World.get_mut`, including `bypass`, `set_if_neq` and `set_changed`;
- raw `get_mut_by_id`;
- writable plain query fields and `Mut` wrappers, including dense/sparse,
  closure and parallel iteration;
- chunk column access (chunk views do not enforce readonly access).

Counts are reconciled by `World.flush_component_references()` after writers
finish. `AssetPlugin` calls it exclusively in `PreUpdate`. Standalone worlds
must call it explicitly. Finish borrowed pointer use before that boundary;
reacquire pointers afterward. A `Mut` wrapper journals each explicit write
access, but repeatedly writing through a previously borrowed raw pointer
without reacquiring it is not a new journal event.

The write journal is mutex-protected and deduplicates dirty component
identities. Its reconciliation publishes count deltas to the separate
lock-free lifetime queue. It does not run a world-wide reachability sweep or
infer writes from change ticks.

## Asset dependencies

Stores registered with `init_asset[A]` retain their loaded dependencies through
the same nested value shapes. Each handle field is one claim; duplicates count
separately. Replacement/removal releases outgoing claims, and mutable access
queues dependency refresh for `PreUpdate`. Unregistered standalone stores have
no cross-type registry and remain explicit-only.
Replacing a registered `Assets` resource rebinds the server's loader destination
and dependency callbacks to the new store and rebuilds outgoing dependency
claims. The detached store becomes explicit-only; its data is not copied.

`AssetServer.load_folder(path)` loads every file under a directory that a
loader reads, recursively, as one `LoadedFolder` asset. Its `UntypedHandle`s
are claims like handle fields, so the folder keeps its files loaded; each
turns into a `Handle[A]` with `typed[A]()`. Unlike Bevy, the folder is added
only once all its files have finished loading (or failed).

## Automatic collection

`AssetPlugin` tracks every registered store in `PreUpdate`. A new id from
`add`, `reserve` or `load` survives its first tracking boundary. At the next
boundary it is reclaimed if still unowned. Once creation grace has expired,
releasing the last owner reclaims it at the next `PreUpdate`, not mid-frame.
Plain handles in locals, caches or closures do not keep assets alive.

Reference transitions use one packed atomic state (validity, total owners and
explicit owners), then publish to a lock-free, GC-managed multi-producer queue.
`reference_count` reads that state, including transitions whose queue publication
is still in flight. Reclamation atomically invalidates only a zero-owner state:
it cannot race a successful retain across a queue drain.
The component write-identity journal remains mutex-protected.
Tracking examines queued candidates, not every stored asset or world column.
It reconciles component writes, mutable asset dependencies and temporary
loader dependencies before reclaiming anything. Reclamation releases outgoing
dependencies and cascades in the same boundary, independent of type order.
Both pending reservations and loaded assets emit `Unused`, then `Removed`.

Pending ids can be retained by components, dependency fields, `Assets.retain`,
`Assets.pin` and `AssetServer.pin`. `LoadContext.load` temporarily owns its
dependency until the result's asset fields take over, or the request fails or
is cancelled. That temporary reservation hold is acquired synchronously before
the worker publishes it, including for existing assets whose grace has expired.
Labelled assets have independent reservations and owners; a live
label can finish even after its parent has been reclaimed. Request tokens and
generational ids reject late results and superseded reloads.
Generated labels are provisionally owned by their active loader context until
result transfer, so a slow loader can safely put them in its eventual root
asset fields. Those internal holds do not keep an abandoned request alive:
after root cancellation, only independent label owners keep the context alive.
An already-created label still gets its creation grace, but a grace-only
context cannot generate more unowned labels to extend itself indefinitely.
Loader self-root requests and empty labels return the invalid/default handle
without creating an internal self-claim.

`Assets.reserve()` returns an unfilled handle. Use `try_insert(id, value)!` to
fill it without reviving a cancelled or recycled reservation. `insert` remains
the manual-management escape hatch: it can deliberately reinsert an id.
`remove` invalidates both loaded values and unfilled reservations immediately.

### Thread and audit contract

Acquire owners from storage, pin/unpin and mutate stores on the owning thread.
An existing `StrongHandle` can be retained and released across threads,
including concurrent release through aliases: only one release delta is
published for a shared lease. Finish writers before an
exclusive tracking/audit boundary. Replacing an `Assets` resource rebinds
component, asset and in-flight loader dependency claims to the new store.
Raw pins have their own balance; `unpin` cannot consume a strong lease or an
automatic claim.
Strong lease transitions serialize through a stable per-store ownership
domain. Request cancellation locks those domains with the publication mutex,
rechecks independent ownership, invalidates abandoned labels, then releases
their temporary dependencies. A late acquisition cannot keep a label alive
after its producing context has already dropped those dependencies.

Removing an `Assets` resource unregisters its loader destination, cancels its
pending reservations and releases automatic claims, including during bulk world
clear. Returned loaded storage is manually accessible, not still collected by
the server. Existing component fields become unresolved, unowned references;
reinserting the source rebinds them. As with force-removing an individual asset,
fix or remove dangling fields before requesting an audit.

`server.audit(world)!` performs an independent, read-only walk of component
and asset fields and compares them with effective automatic/explicit counts,
including pending loader references. It reports mismatches without repairing
them, and explicitly reports nondefault unresolved handles instead of dropping
that evidence. Pending publications are synchronized with the walk; concurrent
strong transitions are sampled as one consistent total/explicit atomic pair.
Call after reconciliation, or deliberately before it to diagnose a
missed write. In debug builds, `VOLERY_ASSET_AUDIT=1` requests one such audit
at the first eligible `PreUpdate`, before reclamation; it does not enable a
per-frame sweep. Explicit calls can request further snapshots.

### Limits

- Asset dependency cycles are not reclaimed by reference counting.
- Logical cancellation does not interrupt a blocking loader's IO or user code;
  it invalidates the reservation and rejects its eventual result.
- Standalone stores have no automatic tracking boundary or cross-type
  dependency registry. They remain manually managed.
- A borrowed pointer is not an ownership field. Finish using it before the
  next tracking boundary or keep an explicit owner.
- Immediate removal deliberately invalidates cached claims. Reusing a UUID
  starts a new ownership lifetime; rewrite/reinsert referring components to
  acquire claims on it. An audit can diagnose references still resolving to
  that new lifetime without a corresponding claim. Prefer strong leases over
  raw pin/unpin pairs when lifetime identity matters.
