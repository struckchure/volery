module render

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.log as vlog

// Render assets (Bevy's `RenderAsset` / `RenderAssetPlugin`): a main-world
// asset `A` prepared into GPU data `G` in the render world. A main-world
// system copies the assets named by this frame's `AssetEvent[A]` messages
// into a queue; `prepare_assets` turns them into `G` once the device is
// ready. An asset that cannot be prepared yet (its dependencies are not
// prepared) stays queued and is retried next frame (Bevy's
// `RetryNextUpdate`). The queue is a heap object shared by the two systems
// instead of an extract param: reading messages needs a mutable cursor,
// and `Extract` params are read-only. Main and render updates never
// overlap, so it needs no lock.

const log = vlog.target('volery.render')

// RenderAssets holds the prepared `G` of every asset (Bevy's
// `RenderAssets<G>`), keyed by asset id.
@[heap]
pub struct RenderAssets[G] {
mut:
	assets map[string]G
}

// asset_key returns the map key of an asset id.
pub fn asset_key[A](id asset.AssetId[A]) string {
	return if id.uuid != '' { id.uuid } else { id.index.to_bits().str() }
}

// get returns the prepared asset of `id`.
pub fn (r &RenderAssets[G]) get[A](id asset.AssetId[A]) ?G {
	return r.assets[asset_key(id)] or { return none }
}

// get_by_key returns the prepared asset under `key` (from `asset_key`).
pub fn (r &RenderAssets[G]) get_by_key(key string) ?G {
	return r.assets[key] or { return none }
}

// contains reports whether `id` is prepared.
pub fn (r &RenderAssets[G]) contains[A](id asset.AssetId[A]) bool {
	return asset_key(id) in r.assets
}

// len returns the number of prepared assets.
pub fn (r &RenderAssets[G]) len() int {
	return r.assets.len
}

// RetryNextUpdate is the error a prepare function returns when the
// asset's dependencies are not prepared yet: the asset is retried next
// frame (Bevy's `PrepareAssetError::RetryNextUpdate`). Any other error
// drops this version of the asset and is logged.
pub struct RetryNextUpdate {
	Error
}

// msg describes the error.
pub fn (e RetryNextUpdate) msg() string {
	return 'retry next update'
}

struct PendingAsset[A] {
	key   string
	value ?A // none: removed
}

@[heap]
struct RenderAssetQueue[A] {
mut:
	pending []PendingAsset[A]
	// Latest extracted CPU values survive device loss without requiring a new
	// AssetEvent. Removed values never reappear when the window is reopened.
	source map[string]A
}

// render_assets_opt returns the prepared assets of type `G`, if a
// `RenderAssetPlugin` prepares `G`. Look stores up only through these
// generic functions: `typeof[G]().name` is `render.GpuImage` inside a
// generic function but `GpuImage` outside one (pinned V), so a key built
// in plain code would not match.
pub fn render_assets_opt[G]() ?&RenderAssets[G] {
	p := render_asset_stores[typeof[G]().name] or { return none }
	return unsafe { &RenderAssets[G](p) }
}

// render_assets returns the prepared assets of type `G`; it panics when no
// `RenderAssetPlugin` prepares `G`.
pub fn render_assets[G]() &RenderAssets[G] {
	p := render_asset_stores[typeof[G]().name] or {
		panic('render: no RenderAssetPlugin for ${typeof[G]().name}')
	}
	return unsafe { &RenderAssets[G](p) }
}

// RenderAssetPlugin prepares assets `A` into `G` with `prepare` (Bevy's
// `RenderAssetPlugin<G>`). Add it after `RenderPlugin`.
pub struct RenderAssetPlugin[A, G] {
pub:
	prepare fn (a &A, mut ctx RenderContext) !G @[required]
	// destroy releases only resources owned by G; omitted for borrowed/CPU data.
	destroy ?fn (g &G)
}

// is_unique is true: one plugin per asset pair.
pub fn (p RenderAssetPlugin[A, G]) is_unique() bool {
	return true
}

// build adds the collecting system to the main app and the prepare system
// to the render app.
pub fn (p RenderAssetPlugin[A, G]) build(mut a app.App) {
	queue := &RenderAssetQueue[A]{}
	store := &RenderAssets[G]{}
	render_asset_stores[typeof[G]().name] = voidptr(store)
	a.add_systems(app.post_update, ecs.system(CollectRenderAssets[A]{
		queue: voidptr(queue)
	}).after(ecs.system_set[asset.AssetEvents[A]]()))
	ctx_ptr := contexts[render_app.name] or { panic('render: add RenderPlugin first') }
	mut sub := a.sub_app_mut(render_app)
	holder := &PrepareFn[A, G]{
		f:       p.prepare
		destroy: p.destroy
	}
	queue_ptr := voidptr(queue)
	store_ptr := voidptr(store)
	holder_ptr := voidptr(holder)
	mut ctx := unsafe { &RenderContext(ctx_ptr) }
	ctx.register_device_cleanup(fn [queue_ptr, store_ptr, holder_ptr] [A, G](mut _ RenderContext) {
		mut q := unsafe { &RenderAssetQueue[A](queue_ptr) }
		mut assets := unsafe { &RenderAssets[G](store_ptr) }
		callback := unsafe { &PrepareFn[A, G](holder_ptr) }
		for _, value in assets.assets {
			if destroy := callback.destroy {
				destroy(&value)
			}
		}
		assets.assets.clear()
		q.pending.clear()
		for key, value in q.source {
			q.pending << PendingAsset[A]{ key: key, value: value }
		}
	})
	sub.add_systems(render_schedule, ecs.system(PrepareRenderAssets[A, G]{
		queue:   voidptr(queue)
		store:   voidptr(store)
		ctx:     ctx_ptr
		prepare: voidptr(holder)
	}).in_set(ecs.set(RenderSystems.prepare_assets)))
}

// CollectRenderAssets copies changed assets into the queue (the extract
// half of Bevy's `extract_render_asset`).
struct CollectRenderAssets[A] {
	queue voidptr
mut:
	events ecs.MessageReader[asset.AssetEvent[A]]
	assets ecs.Res[asset.Assets[A]]
}

fn (mut s CollectRenderAssets[A]) run() ! {
	mut q := unsafe { &RenderAssetQueue[A](s.queue) }
	assets := s.assets.get()
	for ev in s.events.read() {
		key := asset_key(ev.id)
		match ev.kind {
			.added, .modified {
				if v := assets.get(ev.id) {
					q.source[key] = *v
					q.pending << PendingAsset[A]{
						key:   key
						value: *v
					}
				}
			}
			.removed, .unused {
				q.source.delete(key)
				q.pending << PendingAsset[A]{
					key: key
				}
			}
			.loaded_with_dependencies {}
		}
	}
}

// PrepareRenderAssets prepares queued assets (Bevy's
// `prepare_assets<G>`).
// PrepareFn holds the prepare function on the heap: a function field in a
// system struct is taken for a system param by the pinned V (missing
// generic instances in the C output).
@[heap]
struct PrepareFn[A, G] {
	f       fn (a &A, mut ctx RenderContext) !G @[required]
	destroy ?fn (g &G)
}

struct PrepareRenderAssets[A, G] {
	queue   voidptr
	store   voidptr
	ctx     voidptr
	prepare voidptr // &PrepareFn[A, G]
mut:
	main ecs.MainThread
}

fn (mut s PrepareRenderAssets[A, G]) run() ! {
	mut q := unsafe { &RenderAssetQueue[A](s.queue) }
	mut store := unsafe { &RenderAssets[G](s.store) }
	mut ctx := unsafe { &RenderContext(s.ctx) }
	if !ctx.device.ready || q.pending.len == 0 {
		return
	}
	pending := q.pending.clone()
	q.pending.clear()
	// A retried version precedes newer events in the queue. Process only the
	// last event per key so an old retry cannot resurrect a removed asset.
	mut latest := map[string]int{}
	for i, p in pending {
		latest[p.key] = i
	}
	for i, p in pending {
		if latest[p.key] != i {
			continue
		}
		v := p.value or {
			if old := store.assets[p.key] {
				callback := unsafe { &PrepareFn[A, G](s.prepare) }
				if destroy := callback.destroy {
					destroy(&old)
				}
			}
			store.assets.delete(p.key)
			continue
		}
		pf := unsafe { &PrepareFn[A, G](s.prepare) }
		g := pf.f(&v, mut ctx) or {
			if err is RetryNextUpdate {
				q.pending << p
			} else {
				log_prepare_error(typeof[G]().name, err)
			}
			continue
		}
		if old := store.assets[p.key] {
			if destroy := pf.destroy {
				destroy(&old)
			}
		}
		store.assets[p.key] = g
	}
}

// log_prepare_error is not generic on purpose: inside a generic function
// instantiated from another module, the pinned compiler binds the constant
// `log` to the module `volery.pkg.log` and emits a call to a missing
// `log.error` (compiler name-capture bug).
fn log_prepare_error(name string, err IError) {
	log.error('preparing ${name} failed: ${err}')
}
