module zstd

fn test_round_trip() {
	mut src := []u8{}
	for i in 0 .. 10000 {
		src << u8(i % 7)
	}
	packed := compress(src, 3)!
	assert packed.len < src.len / 10
	assert decompress(packed, 0)! == src
	assert max_level() >= 19
	if _ := decompress([u8(1), 2, 3, 4], 0) {
		assert false, 'garbage must fail'
	}
}
