module aac

import math

// Window sequences (ISO/IEC 14496-3, table 4.110).
const only_long = 0
const long_start = 1
const eight_short = 2
const long_stop = 3

// Section codebooks with a special meaning.
const zero_hcb = 0
const noise_hcb = 13
const intensity_hcb2 = 14 // out of phase
const intensity_hcb = 15 // in phase

const tns_max_order = 20

struct IcsInfo {
mut:
	window_sequence int
	window_shape    int
	max_sfb         int
	num_groups      int
	group_len       [8]int
}

fn (i &IcsInfo) short() bool {
	return i.window_sequence == eight_short
}

struct Tns {
mut:
	n_filt   [8]int
	length   [8][3]int
	order    [8][3]int
	downward [8][3]bool
	parcor   [8][3][tns_max_order]f64 // reflection coefficients
}

// Ics is one individual_channel_stream: what the bitstream says about a
// channel's frame, and its spectrum once dequantized.
struct Ics {
mut:
	info        IcsInfo
	global_gain int
	cb          [8][64]u8
	sf          [8][64]int // scalefactor, intensity position or noise energy
	tns_present bool
	tns         Tns
	quant       [1024]int
	spec        [1024]f32
}

fn read_ics_info(mut r BitReader, mut info IcsInfo) ! {
	r.skip(1)! // ics_reserved_bit
	info.window_sequence = int(r.bits(2)!)
	info.window_shape = int(r.bits(1)!)
	info.group_len = [8]int{}
	if info.short() {
		info.max_sfb = int(r.bits(4)!)
		grouping := r.bits(7)!
		info.num_groups = 1
		info.group_len[0] = 1
		for i in 0 .. 7 {
			if (grouping >> u32(6 - i)) & 1 == 1 {
				info.group_len[info.num_groups - 1]++
			} else {
				info.num_groups++
				info.group_len[info.num_groups - 1] = 1
			}
		}
	} else {
		info.max_sfb = int(r.bits(6)!)
		if r.bit()! {
			return error('aac: prediction is not supported (AAC Main and LTP)')
		}
		info.num_groups = 1
		info.group_len[0] = 1
	}
}

// read_ics reads an individual_channel_stream; `common_window` means its
// ics_info came with the channel pair element.
fn (mut d Decoder) read_ics(mut r BitReader, mut ics Ics, common_window bool) ! {
	ics.global_gain = int(r.bits(8)!)
	if !common_window {
		read_ics_info(mut r, mut ics.info)!
	}
	short := ics.info.short()
	swb := if short { d.swb_short } else { d.swb_long }
	if ics.info.max_sfb > swb.len - 1 {
		return error('aac: max_sfb ${ics.info.max_sfb} exceeds ${swb.len - 1} bands')
	}
	ics.read_sections(mut r)!
	ics.read_scalefactors(mut r)!
	mut pulse_n := 0
	mut pulse_start := 0
	mut pulse_offset := [4]int{}
	mut pulse_amp := [4]int{}
	if r.bit()! {
		if short {
			return error('aac: pulse data in a short window')
		}
		pulse_n = int(r.bits(2)!) + 1
		pulse_start = int(r.bits(6)!)
		for i in 0 .. pulse_n {
			pulse_offset[i] = int(r.bits(5)!)
			pulse_amp[i] = int(r.bits(4)!)
		}
	}
	ics.tns_present = r.bit()!
	if ics.tns_present {
		read_tns(mut r, mut ics.tns, short)!
	}
	if r.bit()! {
		return error('aac: gain control (AAC SSR) is not supported')
	}
	ics.read_spectral(mut r, swb)!
	if pulse_n > 0 {
		if pulse_start >= swb.len {
			return error('aac: pulse start band out of range')
		}
		mut k := int(swb[pulse_start])
		for i in 0 .. pulse_n {
			k += pulse_offset[i]
			if k >= 1024 {
				return error('aac: pulse position out of range')
			}
			if ics.quant[k] > 0 {
				ics.quant[k] += pulse_amp[i]
			} else {
				ics.quant[k] -= pulse_amp[i]
			}
		}
	}
	d.dequantize(mut ics, swb)
}

fn (mut ics Ics) read_sections(mut r BitReader) ! {
	sect_bits := if ics.info.short() { 3 } else { 5 }
	esc := u32((1 << sect_bits) - 1)
	ics.cb = [8][64]u8{}
	for g in 0 .. ics.info.num_groups {
		mut k := 0
		for k < ics.info.max_sfb {
			cb := int(r.bits(4)!)
			if cb == 12 {
				return error('aac: reserved section codebook 12')
			}
			mut n := 0
			for {
				inc := r.bits(sect_bits)!
				n += int(inc)
				if inc != esc {
					break
				}
			}
			if k + n > ics.info.max_sfb {
				return error('aac: section runs past max_sfb')
			}
			for s in k .. k + n {
				ics.cb[g][s] = u8(cb)
			}
			k += n
		}
	}
}

fn (mut ics Ics) read_scalefactors(mut r BitReader) ! {
	mut sf := ics.global_gain
	mut is_pos := 0
	mut noise := ics.global_gain - 90
	mut noise_first := true
	for g in 0 .. ics.info.num_groups {
		for s in 0 .. ics.info.max_sfb {
			match int(ics.cb[g][s]) {
				zero_hcb {
					ics.sf[g][s] = 0
				}
				intensity_hcb, intensity_hcb2 {
					is_pos += codebooks.scf.decode(mut r)! - 60
					ics.sf[g][s] = is_pos
				}
				noise_hcb {
					if noise_first {
						noise += int(r.bits(9)!) - 256
						noise_first = false
					} else {
						noise += codebooks.scf.decode(mut r)! - 60
					}
					ics.sf[g][s] = noise
				}
				else {
					sf += codebooks.scf.decode(mut r)! - 60
					if sf < 0 || sf > 255 {
						return error('aac: scalefactor ${sf} out of range')
					}
					ics.sf[g][s] = sf
				}
			}
		}
	}
}

fn (mut ics Ics) read_spectral(mut r BitReader, swb []u16) ! {
	short := ics.info.short()
	ics.quant = [1024]int{}
	mut vals := [4]int{}
	mut win := 0
	for g in 0 .. ics.info.num_groups {
		for s in 0 .. ics.info.max_sfb {
			cb := int(ics.cb[g][s])
			if cb == zero_hcb || cb >= noise_hcb {
				continue
			}
			start := int(swb[s])
			end := int(swb[s + 1])
			for wi in 0 .. ics.info.group_len[g] {
				base := if short { (win + wi) * 128 } else { 0 }
				mut k := start
				for k < end {
					n := spectral_values(cb, mut r, mut vals)!
					for j in 0 .. n {
						ics.quant[base + k + j] = vals[j]
					}
					k += n
				}
			}
		}
		win += ics.info.group_len[g]
	}
}

// dequantize turns the quantized values into spectral coefficients:
// sign(q) * |q|^(4/3) * 2^((sf - 100) / 4), noise for perceptual noise
// substitution bands, zero for zero and intensity bands.
fn (mut d Decoder) dequantize(mut ics Ics, swb []u16) {
	short := ics.info.short()
	ics.spec = [1024]f32{}
	mut win := 0
	for g in 0 .. ics.info.num_groups {
		for s in 0 .. ics.info.max_sfb {
			cb := int(ics.cb[g][s])
			if cb == zero_hcb || cb == intensity_hcb || cb == intensity_hcb2 {
				continue
			}
			start := int(swb[s])
			end := int(swb[s + 1])
			for wi in 0 .. ics.info.group_len[g] {
				base := if short { (win + wi) * 128 } else { 0 }
				if cb == noise_hcb {
					mut energy := f64(0)
					for k in start .. end {
						v := d.random()
						ics.spec[base + k] = v
						energy += f64(v) * f64(v)
					}
					if energy > 0 {
						scale := f32(math.pow(2.0, 0.25 * f64(ics.sf[g][s])) / math.sqrt(energy))
						for k in start .. end {
							ics.spec[base + k] *= scale
						}
					}
					continue
				}
				gain := f32(math.pow(2.0, 0.25 * f64(ics.sf[g][s] - 100)))
				for k in start .. end {
					q := ics.quant[base + k]
					if q == 0 {
						continue
					}
					m := if q < 0 { -q } else { q }
					v := if m < pow43_table.len {
						pow43_table[m]
					} else {
						f32(math.pow(f64(m),
							4.0 / 3.0))
					}
					ics.spec[base + k] = if q < 0 { -v * gain } else { v * gain }
				}
			}
		}
		win += ics.info.group_len[g]
	}
}

fn build_pow43() []f32 {
	mut t := []f32{len: 8192}
	for i in 0 .. t.len {
		t[i] = f32(math.pow(f64(i), 4.0 / 3.0))
	}
	return t
}

const pow43_table = build_pow43()

// random is the noise generator for perceptual noise substitution (a
// linear congruential generator, values in [-1, 1)).
fn (mut d Decoder) random() f32 {
	d.seed = d.seed * 1664525 + 1013904223
	return f32(i32(d.seed)) / 2147483648.0
}

fn read_tns(mut r BitReader, mut t Tns, short bool) ! {
	nwin := if short { 8 } else { 1 }
	for w in 0 .. nwin {
		t.n_filt[w] = int(r.bits(if short { 1 } else { 2 })!)
		if t.n_filt[w] == 0 {
			continue
		}
		coef_res := int(r.bits(1)!)
		for f in 0 .. t.n_filt[w] {
			t.length[w][f] = int(r.bits(if short { 4 } else { 6 })!)
			order := int(r.bits(if short { 3 } else { 5 })!)
			if order > tns_max_order {
				return error('aac: TNS order ${order} too high')
			}
			t.order[w][f] = order
			if order == 0 {
				continue
			}
			t.downward[w][f] = r.bit()!
			compress := int(r.bits(1)!)
			coef_bits := coef_res + 3 - compress
			res_bits := coef_res + 3
			iqfac := (f64(1 << (res_bits - 1)) - 0.5) / (math.pi / 2.0)
			iqfac_m := (f64(1 << (res_bits - 1)) + 0.5) / (math.pi / 2.0)
			for i in 0 .. order {
				raw := int(r.bits(coef_bits)!)
				v := if raw >= 1 << (coef_bits - 1) { raw - (1 << coef_bits) } else { raw }
				t.parcor[w][f][i] = math.sin(f64(v) / (if v >= 0 { iqfac } else { iqfac_m }))
			}
		}
	}
}

// apply_tns runs the temporal noise shaping filters over the spectrum.
fn (d &Decoder) apply_tns(mut ics Ics) {
	short := ics.info.short()
	swb := if short { d.swb_short } else { d.swb_long }
	nwin := if short { 8 } else { 1 }
	win_len := if short { 128 } else { 1024 }
	max_bands := if short {
		tns_max_bands_short[d.config.sr_index]
	} else {
		tns_max_bands_long[d.config.sr_index]
	}
	limit := imin(max_bands, ics.info.max_sfb)
	num_swb := swb.len - 1
	for w in 0 .. nwin {
		mut bottom := num_swb
		for f in 0 .. ics.tns.n_filt[w] {
			top := bottom
			bottom = imax(top - ics.tns.length[w][f], 0)
			order := ics.tns.order[w][f]
			if order == 0 {
				continue
			}
			start := int(swb[imin(bottom, limit)])
			end := int(swb[imin(top, limit)])
			if end <= start {
				continue
			}
			base := w * win_len
			lpc := tns_lpc(ics.tns.parcor[w][f][..], order)
			mut state := [tns_max_order]f64{}
			n := end - start
			for j in 0 .. n {
				idx := base + if ics.tns.downward[w][f] { end - 1 - j } else { start + j }
				mut y := f64(ics.spec[idx])
				for i in 0 .. order {
					y -= lpc[i + 1] * state[i]
				}
				for i := order - 1; i > 0; i-- {
					state[i] = state[i - 1]
				}
				state[0] = y
				ics.spec[idx] = f32(y)
			}
		}
	}
}

fn imin(a int, b int) int {
	return if a < b { a } else { b }
}

fn imax(a int, b int) int {
	return if a > b { a } else { b }
}

// tns_lpc turns reflection (PARCOR) coefficients into the all-pole
// filter's coefficients lpc[1..order] (lpc[0] = 1).
fn tns_lpc(parcor []f64, order int) []f64 {
	mut a := []f64{len: order + 1}
	a[0] = 1
	mut b := []f64{len: order + 1}
	for m in 1 .. order + 1 {
		for i in 1 .. m {
			b[i] = a[i] + parcor[m - 1] * a[m - i]
		}
		for i in 1 .. m {
			a[i] = b[i]
		}
		a[m] = parcor[m - 1]
	}
	return a
}
