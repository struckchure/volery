module post_process

import math

fn test_bloom_defaults_and_reference_mip_extents() {
	b := Bloom{}
	assert !b.enabled
	assert b.intensity == f32(0.15)
	assert b.threshold == 1
	assert b.mip_count == 6
	b.validate() or { panic(err) }
	assert bloom_mip_extents(7, 3, 6) == [MipExtent{3, 1}, MipExtent{1, 1}]
	assert bloom_mip_extents(1, 8, 6) == [MipExtent{1, 4}, MipExtent{1, 2}, MipExtent{1, 1}]
	assert bloom_mip_extents(1, 1, 12) == [MipExtent{1, 1}]
	assert bloom_mip_extents(4096, 4096, 3) == [MipExtent{2048, 2048}, MipExtent{1024, 1024},
		MipExtent{512, 512}]
	assert bloom_mip_extents(0, 2, 6).len == 0
	assert bloom_mip_extents(2, 2, 0).len == 0
}

fn test_bloom_rejects_invalid_parameters() {
	for b in [Bloom{ intensity: -1 }, Bloom{ threshold: -1 }, Bloom{ mip_count: 0 },
		Bloom{ mip_count: 13 }, Bloom{ intensity: f32(math.inf(1)) },
		Bloom{ threshold: f32(math.nan()) }] {
		if _ := b.validate() {
			assert false, 'invalid bloom settings accepted'
		}
	}
}
