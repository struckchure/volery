module aac

// Huffman is a binary decoding tree built from a table of codes and code
// lengths. nodes[2i] and nodes[2i + 1] are node i's children: a child
// below zero is the leaf of codeword index -(child + 1), zero is unused.
struct Huffman {
mut:
	nodes []int
}

fn Huffman.new(codes []u32, lens []u8) Huffman {
	mut h := Huffman{
		nodes: []int{len: 2}
	}
	for i, code in codes {
		mut node := 0
		for b := int(lens[i]) - 1; b >= 0; b-- {
			slot := node * 2 + int((code >> u32(b)) & 1)
			if b == 0 {
				h.nodes[slot] = -(i + 1)
				break
			}
			if h.nodes[slot] == 0 {
				h.nodes << 0
				h.nodes << 0
				h.nodes[slot] = h.nodes.len / 2 - 1
			}
			node = h.nodes[slot]
		}
	}
	return h
}

// decode reads one codeword and returns its index in the table.
fn (h &Huffman) decode(mut r BitReader) !int {
	mut node := 0
	for {
		v := h.nodes[node * 2 + int(r.bits(1)!)]
		if v < 0 {
			return -v - 1
		}
		if v == 0 {
			return error('aac: invalid Huffman codeword')
		}
		node = v
	}
	return error('aac: invalid Huffman codeword')
}

struct Codebooks {
mut:
	spectral []Huffman
	scf      Huffman
}

fn build_codebooks() &Codebooks {
	return &Codebooks{
		spectral: [
			Huffman.new(spectrum_cb1_codes[..], spectrum_cb1_lens[..]),
			Huffman.new(spectrum_cb2_codes[..], spectrum_cb2_lens[..]),
			Huffman.new(spectrum_cb3_codes[..], spectrum_cb3_lens[..]),
			Huffman.new(spectrum_cb4_codes[..], spectrum_cb4_lens[..]),
			Huffman.new(spectrum_cb5_codes[..], spectrum_cb5_lens[..]),
			Huffman.new(spectrum_cb6_codes[..], spectrum_cb6_lens[..]),
			Huffman.new(spectrum_cb7_codes[..], spectrum_cb7_lens[..]),
			Huffman.new(spectrum_cb8_codes[..], spectrum_cb8_lens[..]),
			Huffman.new(spectrum_cb9_codes[..], spectrum_cb9_lens[..]),
			Huffman.new(spectrum_cb10_codes[..], spectrum_cb10_lens[..]),
			Huffman.new(spectrum_cb11_codes[..], spectrum_cb11_lens[..]),
		]
		scf:      Huffman.new(scf_cb_codes[..], scf_cb_lens[..])
	}
}

const codebooks = build_codebooks()

// spectral_values decodes one codeword of spectral codebook `cb` (1..11)
// into `out` and returns how many values it holds (4 for books 1-4, 2 for
// 5-11), with signs and escapes applied.
fn spectral_values(cb int, mut r BitReader, mut out [4]int) !int {
	idx := codebooks.spectral[cb - 1].decode(mut r)!
	match cb {
		1, 2 {
			out[0] = idx / 27 - 1
			out[1] = (idx / 9) % 3 - 1
			out[2] = (idx / 3) % 3 - 1
			out[3] = idx % 3 - 1
			return 4
		}
		3, 4 {
			out[0] = idx / 27
			out[1] = (idx / 9) % 3
			out[2] = (idx / 3) % 3
			out[3] = idx % 3
			read_signs(mut r, mut out, 4)!
			return 4
		}
		5, 6 {
			out[0] = idx / 9 - 4
			out[1] = idx % 9 - 4
			return 2
		}
		7, 8 {
			out[0] = idx / 8
			out[1] = idx % 8
			read_signs(mut r, mut out, 2)!
			return 2
		}
		9, 10 {
			out[0] = idx / 13
			out[1] = idx % 13
			read_signs(mut r, mut out, 2)!
			return 2
		}
		11 {
			out[0] = idx / 17
			out[1] = idx % 17
			read_signs(mut r, mut out, 2)!
			for i in 0 .. 2 {
				if out[i] == 16 || out[i] == -16 {
					esc := read_escape(mut r)!
					out[i] = if out[i] < 0 { -esc } else { esc }
				}
			}
			return 2
		}
		else {
			return error('aac: spectral codebook ${cb} has no values')
		}
	}
}

// read_signs reads one sign bit per non-zero value (unsigned codebooks).
fn read_signs(mut r BitReader, mut out [4]int, n int) ! {
	for i in 0 .. n {
		if out[i] != 0 && r.bit()! {
			out[i] = -out[i]
		}
	}
}

// read_escape reads codebook 11's escape: N ones, a zero, then N + 4 bits;
// the value is 2^(N + 4) plus those bits.
fn read_escape(mut r BitReader) !int {
	mut n := 4
	for r.bit()! {
		n++
		if n > 12 {
			return error('aac: escape sequence too long')
		}
	}
	return (1 << n) + int(r.bits(n)!)
}
