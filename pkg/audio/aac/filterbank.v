module aac

import math

// Filterbank: IMDCT (2048 or 256 outputs), windowing with the sine or
// Kaiser-Bessel-derived windows, and overlap-add (ISO/IEC 14496-3,
// 4.6.11). The IMDCT is a DCT-IV of half its length, computed with a
// complex FFT of a quarter of its length.

struct Dct4 {
	m       int   // input length (1024 or 128)
	tw_re   []f64 // pre-twiddle exp(-i pi (4k + 1) / (4m))
	tw_im   []f64
	post_re []f64 // post-twiddle exp(-i pi k / m)
	post_im []f64
	fft_re  []f64 // FFT twiddles exp(-2*pi*i*k/(m/2))
	fft_im  []f64
	bitrev  []int
}

fn Dct4.new(m int) Dct4 {
	h := m / 2
	mut tw_re := []f64{len: h}
	mut tw_im := []f64{len: h}
	for k in 0 .. h {
		a := -math.pi * f64(4 * k + 1) / f64(4 * m)
		tw_re[k] = math.cos(a)
		tw_im[k] = math.sin(a)
	}
	mut post_re := []f64{len: h}
	mut post_im := []f64{len: h}
	for k in 0 .. h {
		a := -math.pi * f64(k) / f64(m)
		post_re[k] = math.cos(a)
		post_im[k] = math.sin(a)
	}
	mut fre := []f64{len: h / 2}
	mut fim := []f64{len: h / 2}
	for k in 0 .. h / 2 {
		a := -2.0 * math.pi * f64(k) / f64(h)
		fre[k] = math.cos(a)
		fim[k] = math.sin(a)
	}
	mut bits := 0
	for (1 << bits) < h {
		bits++
	}
	mut rev := []int{len: h}
	for i in 0 .. h {
		mut r := 0
		for b in 0 .. bits {
			if i & (1 << b) != 0 {
				r |= 1 << (bits - 1 - b)
			}
		}
		rev[i] = r
	}
	return Dct4{
		m:       m
		tw_re:   tw_re
		tw_im:   tw_im
		post_re: post_re
		post_im: post_im
		fft_re:  fre
		fft_im:  fim
		bitrev:  rev
	}
}

// fft transforms re/im in place (forward, radix 2).
fn (d &Dct4) fft(mut re []f64, mut im []f64) {
	n := re.len
	for i in 0 .. n {
		j := d.bitrev[i]
		if j > i {
			re[i], re[j] = re[j], re[i]
			im[i], im[j] = im[j], im[i]
		}
	}
	mut size := 2
	for size <= n {
		half := size / 2
		step := n / size
		for start := 0; start < n; start += size {
			for k in 0 .. half {
				wr := d.fft_re[k * step]
				wi := d.fft_im[k * step]
				a := start + k
				b := a + half
				tr := re[b] * wr - im[b] * wi
				ti := re[b] * wi + im[b] * wr
				re[b] = re[a] - tr
				im[b] = im[a] - ti
				re[a] += tr
				im[a] += ti
			}
		}
		size *= 2
	}
}

// dct4 computes u[n] = sum_k x[k] cos(pi/m (n + 1/2)(k + 1/2)).
fn (d &Dct4) dct4(x []f32, mut u []f64) {
	m := d.m
	h := m / 2
	mut re := []f64{len: h}
	mut im := []f64{len: h}
	for k in 0 .. h {
		a := f64(x[2 * k])
		b := f64(x[m - 1 - 2 * k])
		re[k] = a * d.tw_re[k] - b * d.tw_im[k]
		im[k] = a * d.tw_im[k] + b * d.tw_re[k]
	}
	d.fft(mut re, mut im)
	for k in 0 .. h {
		vr := re[k] * d.post_re[k] - im[k] * d.post_im[k]
		vi := re[k] * d.post_im[k] + im[k] * d.post_re[k]
		u[2 * k] = vr
		u[m - 1 - 2 * k] = -vi
	}
}

// imdct writes the 2m outputs of x's IMDCT, scaled by 2/(2m) as the
// standard defines it:
// y[n] = 2/N sum_k x[k] cos(2 pi/N (n + n0)(k + 1/2)), N = 2m, n0 = (m + 1)/2.
fn (d &Dct4) imdct(x []f32, mut y []f32) {
	m := d.m
	mut u := []f64{len: m}
	d.dct4(x, mut u)
	scale := 2.0 / f64(2 * m)
	half := m / 2
	for n in 0 .. half {
		y[n] = f32(u[half + n] * scale)
	}
	for n in half .. 3 * half {
		y[n] = f32(-u[3 * half - 1 - n] * scale)
	}
	for n in 3 * half .. 2 * m {
		y[n] = f32(-u[n - 3 * half] * scale)
	}
}

struct Filterbank {
	long       Dct4
	short      Dct4
	sine_long  []f32 // rising halves: w[n], n < N/2
	sine_short []f32
	kbd_long   []f32
	kbd_short  []f32
}

fn sine_window(n int) []f32 {
	mut w := []f32{len: n / 2}
	for i in 0 .. n / 2 {
		w[i] = f32(math.sin(math.pi / f64(n) * (f64(i) + 0.5)))
	}
	return w
}

// bessel_i0 is the zeroth-order modified Bessel function of the first kind.
fn bessel_i0(x f64) f64 {
	mut sum := 1.0
	mut term := 1.0
	for k in 1 .. 50 {
		term *= (x / 2.0 / f64(k)) * (x / 2.0 / f64(k))
		sum += term
		if term < sum * 1e-12 {
			break
		}
	}
	return sum
}

// kbd_window is the Kaiser-Bessel-derived window's rising half for length
// n and alpha (4 long, 6 short).
fn kbd_window(n int, alpha f64) []f32 {
	half := n / 2
	mut kaiser := []f64{len: half + 1}
	for i in 0 .. half + 1 {
		t := (2.0 * f64(i) / f64(half)) - 1.0
		kaiser[i] = bessel_i0(math.pi * alpha * math.sqrt(1.0 - t * t))
	}
	mut total := 0.0
	for v in kaiser {
		total += v
	}
	mut w := []f32{len: half}
	mut acc := 0.0
	for i in 0 .. half {
		acc += kaiser[i]
		w[i] = f32(math.sqrt(acc / total))
	}
	return w
}

fn build_filterbank() &Filterbank {
	return &Filterbank{
		long:       Dct4.new(1024)
		short:      Dct4.new(128)
		sine_long:  sine_window(2048)
		sine_short: sine_window(256)
		kbd_long:   kbd_window(2048, 4)
		kbd_short:  kbd_window(256, 6)
	}
}

const filterbank = build_filterbank()

fn long_window(shape int) []f32 {
	return if shape == 1 { filterbank.kbd_long } else { filterbank.sine_long }
}

fn short_window(shape int) []f32 {
	return if shape == 1 { filterbank.kbd_short } else { filterbank.sine_short }
}

// Channel holds a channel's state between frames.
struct Channel {
mut:
	overlap    []f32 = []f32{len: 1024}
	prev_shape int
}

// synthesize turns a frame's spectrum into 1024 output samples (in the
// standard's 16-bit scale), overlapping with the previous frame.
fn (mut ch Channel) synthesize(ics &Ics, mut out []f32) {
	info := ics.info
	shape := info.window_shape
	prev := ch.prev_shape
	mut buf := []f32{len: 2048}
	if info.short() {
		mut tmp := []f32{len: 256}
		for w in 0 .. 8 {
			filterbank.short.imdct(ics.spec[w * 128..(w + 1) * 128], mut tmp)
			lw := short_window(if w == 0 { prev } else { shape })
			rw := short_window(shape)
			off := 448 + 128 * w
			for i in 0 .. 128 {
				buf[off + i] += tmp[i] * lw[i]
				buf[off + 128 + i] += tmp[128 + i] * rw[127 - i]
			}
		}
	} else {
		filterbank.long.imdct(ics.spec[..], mut buf)
		match info.window_sequence {
			only_long {
				lw := long_window(prev)
				rw := long_window(shape)
				for i in 0 .. 1024 {
					buf[i] *= lw[i]
					buf[1024 + i] *= rw[1023 - i]
				}
			}
			long_start {
				lw := long_window(prev)
				rw := short_window(shape)
				for i in 0 .. 1024 {
					buf[i] *= lw[i]
				}
				for i in 1472 .. 1600 {
					buf[i] *= rw[127 - (i - 1472)]
				}
				for i in 1600 .. 2048 {
					buf[i] = 0
				}
			}
			else { // long_stop
				lw := short_window(prev)
				rw := long_window(shape)
				for i in 0 .. 448 {
					buf[i] = 0
				}
				for i in 448 .. 576 {
					buf[i] *= lw[i - 448]
				}
				for i in 0 .. 1024 {
					buf[1024 + i] *= rw[1023 - i]
				}
			}
		}
	}
	for i in 0 .. 1024 {
		out[i] = buf[i] + ch.overlap[i]
		ch.overlap[i] = buf[1024 + i]
	}
	ch.prev_shape = shape
}
