module sprite_render

import volery.pkg.asset
import volery.pkg.image
import volery.pkg.math

fn test_tilemap_empty_cells_preserve_grid_positions() {
	mut chunk := TilemapChunk.new(asset.Handle[image.Image]{}, 2, 2, math.Vec2{8, 16}) or { panic(err) }
	tile := Tile{ source: math.rect(0, 0, 16, 16) }
	chunk.set(0, 0, tile) or { panic(err) }
	chunk.set(0, 1, tile) or { panic(err) }
	chunk.set(1, 1, tile) or { panic(err) }
	instances := chunk.sprite_instances() or { panic(err) }
	assert instances.len == 3
	assert instances[0].transform.translation == math.Vec3{}
	assert instances[1].transform.translation == math.Vec3{0, 16, 0}
	assert instances[2].transform.translation == math.Vec3{8, 16, 0}
	assert instances[2].sprite.rect or { panic('source missing') } == tile.source
	revision := chunk.geometry_revision()
	chunk.set(1, 1, tile) or { panic(err) }
	assert chunk.geometry_revision() == revision
}

fn test_tilemap_rejects_invalid_grid_instead_of_dividing_by_zero() {
	if _ := (TilemapChunk{}).sprite_instances() {
		assert false
	}
	if _ := TilemapChunk.new(asset.Handle[image.Image]{}, 0, 1, math.Vec2{8, 8}) {
		assert false
	}
}
