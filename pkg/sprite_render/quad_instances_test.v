module sprite_render

import volery.pkg.asset
import volery.pkg.image
import volery.pkg.math

fn test_instance_sprites_mutations_are_atomic_and_detached() {
	mut batch := InstanceSprites.new(asset.Handle[image.Image]{})
	mut items := [QuadInstance{}, QuadInstance{ uv_rect: math.Vec4{1, 0, 0, 1} }]
	batch.replace(items) or { panic(err) }
	revision := batch.geometry_revision()
	batch.replace(items) or { panic(err) }
	assert batch.geometry_revision() == revision
	items.clear()
	assert batch.instances().len == 2
	mut snapshot := batch.instances()
	snapshot.clear()
	assert batch.instances().len == 2
	invalid := QuadInstance{ local_from_instance: math.mat4_zero }
	if _ := batch.replace([invalid]) {
		assert false
	}
	assert batch.instances().len == 2
	assert batch.geometry_revision() == revision
	batch.remove(0) or { panic(err) }
	assert batch.instances().len == 1
	assert batch.bounds() != none
	batch.remove(0) or { panic(err) }
	assert batch.bounds() == none
}
