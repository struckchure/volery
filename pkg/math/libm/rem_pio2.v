// Argument reduction for the trigonometric functions: x - n*pi/2.
// Origins (through the `libm` crate's ports):
// - rem_pio2_large: FreeBSD /usr/src/lib/msun/src/k_rem_pio2.c
// - rem_pio2:       FreeBSD /usr/src/lib/msun/src/e_rem_pio2.c,
//                   optimized by Bruce D. Evans
// - rem_pio2f:      FreeBSD /usr/src/lib/msun/src/e_rem_pio2f.c,
//                   conversion to float by Ian Lance Taylor, Cygnus
//                   Support, ian@cygnus.com; debugged and optimized by
//                   Bruce D. Evans
//
// ====================================================
// Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.
//
// Developed at SunPro, a Sun Microsystems, Inc. business.
// Permission to use, copy, modify, and distribute this
// software is freely granted, provided that this notice
// is preserved.
// ====================================================
//
// (k_rem_pio2.c carries the same notice with "Developed at SunSoft".)
module libm

// Initial value for jk, by precision.
const init_jk = [3, 4, 4, 6]!

// Table of constants for 2/pi, 396 hex digits (476 decimal) of 2/pi.
// ipio2[i] holds bits 24*i to 24*i+23 of 2/pi after the binary point, so
// its value is ipio2[i] * 2^(-24(i+1)). This is the crate's 64-bit table
// (690 terms, enough for quad precision).
const ipio2 = [i32(0xa2f983), 0x6e4e44, 0x1529fc, 0x2757d1, 0xf534dd, 0xc0db62, 0x95993c, 0x439041,
	0xfe5163, 0xabdebb, 0xc561b7, 0x246e3a, 0x424dd2, 0xe00649, 0x2eea09, 0xd1921c, 0xfe1deb, 0x1cb129,
	0xa73ee8, 0x8235f5, 0x2ebb44, 0x84e99c, 0x7026b4, 0x5f7e41, 0x3991d6, 0x398353, 0x39f49c, 0x845f8b,
	0xbdf928, 0x3b1ff8, 0x97ffde, 0x05980f, 0xef2f11, 0x8b5a0a, 0x6d1f6d, 0x367ecf, 0x27cb09, 0xb74f46,
	0x3f669e, 0x5fea2d, 0x7527ba, 0xc7ebe5, 0xf17b3d, 0x0739f7, 0x8a5292, 0xea6bfb, 0x5fb11f, 0x8d5d08,
	0x560330, 0x46fc7b, 0x6babf0, 0xcfbc20, 0x9af436, 0x1da9e3, 0x91615e, 0xe61b08, 0x659985, 0x5f14a0,
	0x68408d, 0xffd880, 0x4d7327, 0x310606, 0x1556ca, 0x73a8c9, 0x60e27b, 0xc08c6b, 0x47c419, 0xc367cd,
	0xdce809, 0x2a8359, 0xc4768b, 0x961ca6, 0xddaf44, 0xd15719, 0x053ea5, 0xff0705, 0x3f7e33, 0xe832c2,
	0xde4f98, 0x327dbb, 0xc33d26, 0xef6b1e, 0x5ef89f, 0x3a1f35, 0xcaf27f, 0x1d87f1, 0x21907c, 0x7c246a,
	0xfa6ed5, 0x772d30, 0x433b15, 0xc614b5, 0x9d19c3, 0xc2c4ad, 0x414d2c, 0x5d000c, 0x467d86, 0x2d71e3,
	0x9ac69b, 0x006233, 0x7cd2b4, 0x97a7b4, 0xd55537, 0xf63ed7, 0x1810a3, 0xfc764d, 0x2a9d64, 0xabd770,
	0xf87c63, 0x57b07a, 0xe71517, 0x5649c0, 0xd9d63b, 0x3884a7, 0xcb2324, 0x778ad6, 0x23545a, 0xb91f00,
	0x1b0af1, 0xdfce19, 0xff319f, 0x6a1e66, 0x615799, 0x47fbac, 0xd87f7e, 0xb76522, 0x89e832, 0x60bfe6,
	0xcdc4ef, 0x09366c, 0xd43f5d, 0xd7de16, 0xde3b58, 0x929bde, 0x2822d2, 0xe88628, 0x4d58e2, 0x32cac6,
	0x16e308, 0xcb7de0, 0x50c017, 0xa71df3, 0x5be018, 0x34132e, 0x621283, 0x014883, 0x5b8ef5, 0x7fb0ad,
	0xf2e91e, 0x434a48, 0xd36710, 0xd8ddaa, 0x425fae, 0xce616a, 0xa4280a, 0xb499d3, 0xf2a606, 0x7f775c,
	0x83c2a3, 0x883c61, 0x78738a, 0x5a8caf, 0xbdd76f, 0x63a62d, 0xcbbff4, 0xef818d, 0x67c126, 0x45ca55,
	0x36d9ca, 0xd2a828, 0x8d61c2, 0x77c912, 0x142604, 0x9b4612, 0xc459c4, 0x44c5c8, 0x91b24d, 0xf31700,
	0xad43d4, 0xe54929, 0x10d5fd, 0xfcbe00, 0xcc941e, 0xeece70, 0xf53e13, 0x80f1ec, 0xc3e7b3, 0x28f8c7,
	0x940593, 0x3e71c1, 0xb3092e, 0xf3450b, 0x9c1288, 0x7b20ab, 0x9fb52e, 0xc29247, 0x2f327b, 0x6d550c,
	0x90a772, 0x1fe76b, 0x96cb31, 0x4a1679, 0xe27941, 0x89dff4, 0x9794e8, 0x84e6e2, 0x973199, 0x6bed88,
	0x365f5f, 0x0efdbb, 0xb49a48, 0x6ca467, 0x427271, 0x325d8d, 0xb8159f, 0x09e5bc, 0x25318d, 0x3974f7,
	0x1c0530, 0x010c0d, 0x68084b, 0x58ee2c, 0x90aa47, 0x02e774, 0x24d6bd, 0xa67df7, 0x72486e, 0xef169f,
	0xa6948e, 0xf691b4, 0x5153d1, 0xf20acf, 0x339820, 0x7e4bf5, 0x6863b2, 0x5f3edd, 0x035d40, 0x7f8985,
	0x295255, 0xc06437, 0x10d86d, 0x324832, 0x754c5b, 0xd4714e, 0x6e5445, 0xc1090b, 0x69f52a, 0xd56614,
	0x9d0727, 0x50045d, 0xdb3bb4, 0xc576ea, 0x17f987, 0x7d6b49, 0xba271d, 0x296996, 0xacccc6, 0x5414ad,
	0x6ae290, 0x89d988, 0x50722c, 0xbea404, 0x940777, 0x7030f3, 0x27fc00, 0xa871ea, 0x49c266, 0x3de064,
	0x83dd97, 0x973fa3, 0xfd9443, 0x8c860d, 0xde4131, 0x9d3992, 0x8c70dd, 0xe7b717, 0x3bdf08, 0x2b3715,
	0xa0805c, 0x93805a, 0x921110, 0xd8e80f, 0xaf806c, 0x4bffdb, 0x0f9038, 0x761859, 0x15a562, 0xbbcb61,
	0xb989c7, 0xbd4010, 0x04f2d2, 0x277549, 0xf6b6eb, 0xbb22db, 0xaa140a, 0x2f2689, 0x768364, 0x333b09,
	0x1a940e, 0xaa3a51, 0xc2a31d, 0xaeedaf, 0x12265c, 0x4dc26d, 0x9c7a2d, 0x9756c0, 0x833f03, 0xf6f009,
	0x8c402b, 0x99316d, 0x07b439, 0x15200c, 0x5bc3d8, 0xc492f5, 0x4badc6, 0xa5ca4e, 0xcd37a7, 0x36a9e6,
	0x9492ab, 0x6842dd, 0xde6319, 0xef8c76, 0x528b68, 0x37dbfc, 0xaba1ae, 0x3115df, 0xa1ae00, 0xdafb0c,
	0x664d64, 0xb705ed, 0x306529, 0xbf5657, 0x3aff47, 0xb9f96a, 0xf3be75, 0xdf9328, 0x3080ab, 0xf68c66,
	0x15cb04, 0x0622fa, 0x1de4d9, 0xa4b33d, 0x8f1b57, 0x09cd36, 0xe9424e, 0xa4be13, 0xb52333, 0x1aaaf0,
	0xa8654f, 0xa5c1d2, 0x0f3f0b, 0xcd785b, 0x76f923, 0x048b7b, 0x721789, 0x53a6c6, 0xe26e6f, 0x00ebef,
	0x584a9b, 0xb7dac4, 0xba66aa, 0xcfcf76, 0x1d02d1, 0x2df1b1, 0xc1998c, 0x77adc3, 0xda4886, 0xa05df7,
	0xf480c6, 0x2ff0ac, 0x9aecdd, 0xbc5c3f, 0x6dded0, 0x1fc790, 0xb6db2a, 0x3a25a3, 0x9aaf00, 0x9353ad,
	0x0457b6, 0xb42d29, 0x7e804b, 0xa707da, 0x0eaa76, 0xa1597b, 0x2a1216, 0x2db7dc, 0xfde5fa, 0xfedb89,
	0xfdbe89, 0x6c76e4, 0xfca906, 0x70803e, 0x156e85, 0xff87fd, 0x073e28, 0x336761, 0x86182a, 0xeabd4d,
	0xafe7b3, 0x6e6d8f, 0x396795, 0x5bbf31, 0x48d784, 0x16df30, 0x432dc7, 0x356125, 0xce70c9, 0xb8cb30,
	0xfd6cbf, 0xa200a4, 0xe46c05, 0xa0dd5a, 0x476f21, 0xd21262, 0x845cb9, 0x496170, 0xe0566b, 0x015299,
	0x375550, 0xb7d51e, 0xc4f133, 0x5f6e13, 0xe4305d, 0xa92e85, 0xc3b21d, 0x3632a1, 0xa4b708, 0xd4b1ea,
	0x21f716, 0xe4698f, 0x77ff27, 0x80030c, 0x2d408d, 0xa0cd4f, 0x99a520, 0xd3a2b3, 0x0a5d2f, 0x42f9b4,
	0xcbda11, 0xd0be7d, 0xc1db9b, 0xbd17ab, 0x81a2ca, 0x5c6a08, 0x17552e, 0x550027, 0xf0147f, 0x8607e1,
	0x640b14, 0x8d4196, 0xdebe87, 0x2afdda, 0xb6256b, 0x34897b, 0xfef305, 0x9ebfb9, 0x4f6a68, 0xa82a4a,
	0x5ac44f, 0xbcf82d, 0x985ad7, 0x95c7f4, 0x8d4d0d, 0xa63a20, 0x5f57a4, 0xb13f14, 0x953880, 0x0120cc,
	0x86dd71, 0xb6dec9, 0xf560bf, 0x11654d, 0x6b0701, 0xacb08c, 0xd0c0b2, 0x485551, 0x0efb1e, 0xc37295,
	0x3b06a3, 0x3540c0, 0x7bdc06, 0xcc45e0, 0xfa294e, 0xc8cad6, 0x41f3e8, 0xde647c, 0xd8649b, 0x31bed9,
	0xc397a4, 0xd45877, 0xc5e369, 0x13daf0, 0x3c3aba, 0x461846, 0x5f7555, 0xf5bdd2, 0xc6926e, 0x5d2eac,
	0xed440e, 0x423e1c, 0x87c461, 0xe9fd29, 0xf3d6e7, 0xca7c22, 0x35916f, 0xc5e008, 0x8dd7ff, 0xe26a6e,
	0xc6fdb0, 0xc10893, 0x745d7c, 0xb2ad6b, 0x9d6ecd, 0x7b723e, 0x6a11c6, 0xa9cff7, 0xdf7329, 0xbac9b5,
	0x5100b7, 0x0db2e2, 0x24ba74, 0x607de5, 0x8ad874, 0x2c150d, 0x0c1881, 0x94667e, 0x162901, 0x767a9f,
	0xbefdfd, 0xef4556, 0x367ed9, 0x13d9ec, 0xb9ba8b, 0xfc97c4, 0x27a831, 0xc36ef1, 0x36c594, 0x56a8d8,
	0xb5a8b4, 0x0ecccf, 0x2d8912, 0x34576f, 0x89562c, 0xe3ce99, 0xb920d6, 0xaa5e6b, 0x9c2a3e, 0xcc5f11,
	0x4a0bfd, 0xfbf4e1, 0x6d3b8e, 0x2c86e2, 0x84d4e9, 0xa9b4fc, 0xd1eeef, 0xc9352e, 0x61392f, 0x442138,
	0xc8d91b, 0x0afc81, 0x6a4afb, 0xd81c2f, 0x84b453, 0x8c994e, 0xcc2254, 0xdc552a, 0xd6c6c0, 0x96190b,
	0xb8701a, 0x649569, 0x605a26, 0xee523f, 0x0f117f, 0x11b5f4, 0xf5cbfc, 0x2dbc34, 0xeebc34, 0xcc5de8,
	0x605edd, 0x9b8e67, 0xef3392, 0xb817c9, 0x9b5861, 0xbc57e1, 0xc68351, 0x103ed8, 0x4871dd, 0xdd1c2d,
	0xa118af, 0x462c21, 0xd7f359, 0x987ad9, 0xc0549e, 0xfa864f, 0xfc0656, 0xae79e5, 0x362289, 0x22ad38,
	0xdc9367, 0xaae855, 0x382682, 0x9be7ca, 0xa40d51, 0xb13399, 0x0ed7a9, 0x480569, 0xf0b265, 0xa7887f,
	0x974c88, 0x36d1f9, 0xb39221, 0x4a827b, 0x21cf98, 0xdc9f40, 0x5547dc, 0x3a74e1, 0x42eb67, 0xdf9dfe,
	0x5fd45e, 0xa4677b, 0x7aacba, 0xa2f655, 0x23882b, 0x55ba41, 0x086e59, 0x862a21, 0x834739, 0xe6e389,
	0xd49ee5, 0x40fb49, 0xe956ff, 0xca0f1c, 0x8a59c5, 0x2bfa94, 0xc5c1d3, 0xcfc50f, 0xae5adb, 0x86c547,
	0x624385, 0x3b8621, 0x94792c, 0x876110, 0x7b4c2a, 0x1a2c80, 0x12bf43, 0x902688, 0x893c78, 0xe4c4a8,
	0x7bdbe5, 0xc23ac4, 0xeaf426, 0x8a67f7, 0xbf920d, 0x2ba365, 0xb1933d, 0x0b7cbd, 0xdc51a4, 0x63dd27,
	0xdde169, 0x19949a, 0x9529a8, 0x28ce68, 0xb4ed09, 0x209f44, 0xca984e, 0x638270, 0x237c7e, 0x32b90f,
	0x8ef5a7, 0xe75614, 0x08f121, 0x2a9db5, 0x4d7e6f, 0x5119a5, 0xabf9b5, 0xd6df82, 0x61dd96, 0x023616,
	0x9f3ac4, 0xa1a283, 0x6ded72, 0x7a8d39, 0xa9b882, 0x5c326b, 0x5b2746, 0xed3400, 0x7700d2, 0x55f4fc,
	0x4d5901, 0x8071e0]!

// pi/2 cut into 24-bit chunks.
const pio2_chunks = [
	f64_from_bits(0x3ff921fb40000000), // 1.57079625129699707031e+00
	f64_from_bits(0x3e74442d00000000), // 7.54978941586159635335e-08
	f64_from_bits(0x3cf8469880000000), // 5.39030252995776476554e-15
	f64_from_bits(0x3b78cc5160000000), // 3.28200341580791294123e-22
	f64_from_bits(0x39f01b8380000000), // 1.27065575308067607349e-29
	f64_from_bits(0x387a252040000000), // 1.22933308981111328932e-36
	f64_from_bits(0x36e3822280000000), // 2.73370053816464559624e-44
	f64_from_bits(0x3569f31d00000000), // 2.16741683877804819444e-51
]!

// rem_pio2_large returns the last three bits of N with y = x - N*pi/2, so
// that |y| < pi/2.
//
// x[0..nx] is the input (positive) broken into 24-bit integers in double
// precision; x[0]*2^e0 matches x up to 24 bits. y receives the result as a
// sum of 1 (prec 0, 24 bits), 2 (prec 1 and 2, 53 and 64 bits) or 3 (prec
// 3, 113 bits) doubles. e0 must be <= 16360.
//
// The method computes the integer (mod 8) and fraction parts of (2/pi)*x
// without doing the full multiplication: the part of the product known to
// be 0 mod 8 is skipped, so the cost does not depend on the exponent.
//
// Local variables, as in the original: jk+1 is the initial number of ipio2
// terms used (3, 4, 4, 6 by precision; 2 more than expected so that the
// recomputation test works); jz the number used; jx = nx - 1; jv the index
// of the first useful ipio2 term, max(0, (e0-3)/24); jp+1 the number of
// pio2_chunks terms (jp = jk); q[] the 24-bit chunks of x*(2/pi), q0 the
// exponent of q[0] (q[i] has q0-24*i); f[] ipio2 as doubles; iq[] q[] as
// integers; fq[] the final product; ih > 0 when q[] >= 0.5, and so also
// the sign of the result.
fn rem_pio2_large(x [3]f64, nx int, mut y [3]f64, e0 i32, prec int) i32 {
	x1p24 := f64_from_bits(0x4170000000000000) // 2^24
	x1p_24 := f64_from_bits(0x3e70000000000000) // 2^-24

	mut fw := 0.0
	mut n := i32(0)
	mut ih := i32(0)
	mut z := 0.0
	mut f := [20]f64{}
	mut fq := [20]f64{}
	mut q := [20]f64{}
	mut iq := [20]i32{}

	// initialize jk
	jk := init_jk[prec]
	jp := jk

	// determine jx, jv, q0; note that 3 > q0
	jx := nx - 1
	mut jv := (e0 - 3) / 24
	if jv < 0 {
		jv = 0
	}
	mut q0 := e0 - 24 * (jv + 1)
	jvu := int(jv)

	// set up f[0] to f[jx+jk] where f[jx+jk] = ipio2[jv+jk]
	mut j := jvu - jx
	m := jx + jk
	for i in 0 .. m + 1 {
		f[i] = if j < 0 { 0.0 } else { f64(ipio2[j]) }
		j++
	}

	// compute q[0], q[1], ... q[jk]
	for i in 0 .. jk + 1 {
		fw = 0.0
		for k in 0 .. jx + 1 {
			fw += x[k] * f[jx + i - k]
		}
		q[i] = fw
	}

	mut jz := jk

	for {
		// distill q[] into iq[] reversingly
		mut ii := i32(0)
		z = q[jz]
		for k := jz; k >= 1; k-- {
			fw = f64(i32(x1p_24 * z))
			iq[ii] = i32(z - x1p24 * fw)
			z = q[k - 1] + fw
			ii++
		}

		// compute n
		z = scalbn(z, q0) // actual value of z
		z -= 8.0 * floor(z * 0.125) // trim off integer >= 8
		n = i32(z)
		z -= f64(n)
		ih = 0
		if q0 > 0 {
			// need iq[jz-1] to determine n
			ii = iq[jz - 1] >> (24 - q0)
			n += ii
			// ii >= 0: shift as u32 (same bits; avoids V's signed-shift notice)
			iq[jz - 1] -= i32(u32(ii) << u32(24 - q0))
			ih = iq[jz - 1] >> (23 - q0)
		} else if q0 == 0 {
			ih = iq[jz - 1] >> 23
		} else if z >= 0.5 {
			ih = 2
		}

		if ih > 0 {
			// q > 0.5
			n += 1
			mut carry := i32(0)
			for i in 0 .. jz {
				// compute 1-q
				k := iq[i]
				if carry == 0 {
					if k != 0 {
						carry = 1
						iq[i] = 0x1000000 - k
					}
				} else {
					iq[i] = 0xffffff - k
				}
			}
			if q0 > 0 {
				// rare case: chance is 1 in 12
				match q0 {
					1 { iq[jz - 1] &= 0x7fffff }
					2 { iq[jz - 1] &= 0x3fffff }
					else {}
				}
			}
			if ih == 2 {
				z = 1.0 - z
				if carry != 0 {
					z -= scalbn(1.0, q0)
				}
			}
		}

		// check if recomputation is needed
		if z == 0.0 {
			mut acc := i32(0)
			for i := jz - 1; i >= jk; i-- {
				acc |= iq[i]
			}
			if acc == 0 {
				// need recomputation
				mut k := 1
				for iq[jk - k] == 0 {
					k++ // k = no. of terms needed
				}
				for i in jz + 1 .. jz + k + 1 {
					// add q[jz+1] to q[jz+k]
					f[jx + i] = f64(ipio2[jvu + i])
					fw = 0.0
					for l in 0 .. jx + 1 {
						fw += x[l] * f[jx + i - l]
					}
					q[i] = fw
				}
				jz += k
				continue
			}
		}
		break
	}

	// chop off zero terms
	if z == 0.0 {
		jz--
		q0 -= 24
		for iq[jz] == 0 {
			jz--
			q0 -= 24
		}
	} else {
		// break z into 24-bit if necessary
		z = scalbn(z, -q0)
		if z >= x1p24 {
			fw = f64(i32(x1p_24 * z))
			iq[jz] = i32(z - x1p24 * fw)
			jz++
			q0 += 24
			iq[jz] = i32(fw)
		} else {
			iq[jz] = i32(z)
		}
	}

	// convert integer "bit" chunk to floating-point value
	fw = scalbn(1.0, q0)
	for i := jz; i >= 0; i-- {
		q[i] = fw * f64(iq[i])
		fw *= x1p_24
	}

	// compute pio2_chunks[0, ..., jp] * q[jz, ..., 0]
	for i := jz; i >= 0; i-- {
		fw = 0.0
		mut k := 0
		for k <= jp && k <= jz - i {
			fw += pio2_chunks[k] * q[i + k]
			k++
		}
		fq[jz - i] = fw
	}

	// compress fq[] into y[]
	match prec {
		0 {
			fw = 0.0
			for i := jz; i >= 0; i-- {
				fw += fq[i]
			}
			y[0] = if ih == 0 { fw } else { -fw }
		}
		1, 2 {
			fw = 0.0
			for i := jz; i >= 0; i-- {
				fw += fq[i]
			}
			y[0] = if ih == 0 { fw } else { -fw }
			fw = fq[0] - fw
			for i in 1 .. jz + 1 {
				fw += fq[i]
			}
			y[1] = if ih == 0 { fw } else { -fw }
		}
		3 {
			// painful
			for i := jz; i >= 1; i-- {
				fw = fq[i - 1] + fq[i]
				fq[i] += fq[i - 1] - fw
				fq[i - 1] = fw
			}
			for i := jz; i >= 2; i-- {
				fw = fq[i - 1] + fq[i]
				fq[i] += fq[i - 1] - fw
				fq[i - 1] = fw
			}
			fw = 0.0
			for i := jz; i >= 2; i-- {
				fw += fq[i]
			}
			if ih == 0 {
				y[0] = fq[0]
				y[1] = fq[1]
				y[2] = fw
			} else {
				y[0] = -fq[0]
				y[1] = -fq[1]
				y[2] = -fw
			}
		}
		else {}
	}
	return n & 7
}

// Constants for rem_pio2 (comments give the original decimal literals).
const rem_pio2_to_int = f64_from_bits(0x4338000000000000) // 1.5 / EPS, EPS = 2.2204460492503131e-16
// 53 bits of 2/pi
const rem_pio2_inv_pio2 = f64_from_bits(0x3fe45f306dc9c883) // 6.36619772367581382433e-01
// first 33 bits of pi/2
const rem_pio2_pio2_1 = f64_from_bits(0x3ff921fb54400000) // 1.57079632673412561417e+00
// pi/2 - pio2_1
const rem_pio2_pio2_1t = f64_from_bits(0x3dd0b4611a626331) // 6.07710050650619224932e-11
// second 33 bits of pi/2
const rem_pio2_pio2_2 = f64_from_bits(0x3dd0b4611a600000) // 6.07710050630396597660e-11
// pi/2 - (pio2_1 + pio2_2)
const rem_pio2_pio2_2t = f64_from_bits(0x3ba3198a2e037073) // 2.02226624879595063154e-21
// third 33 bits of pi/2
const rem_pio2_pio2_3 = f64_from_bits(0x3ba3198a2e000000) // 2.02226624871116645580e-21
// pi/2 - (pio2_1 + pio2_2 + pio2_3)
const rem_pio2_pio2_3t = f64_from_bits(0x397b839a252049c1) // 8.47842766036889956997e-32

// rem_pio2_medium reduces a medium-size x: rint(x/(pi/2)) in up to three
// rounds, assuming round-to-nearest.
fn rem_pio2_medium(x f64, ix u32) (i32, f64, f64) {
	tmp := x * rem_pio2_inv_pio2 + rem_pio2_to_int
	f_n := tmp - rem_pio2_to_int
	n := i32(f_n)
	mut r := x - f_n * rem_pio2_pio2_1
	mut w := f_n * rem_pio2_pio2_1t // 1st round, good to 85 bits
	mut y0 := r - w
	ui := f64_to_bits(y0)
	ey := i32(ui >> 52) & 0x7ff
	ex := i32(ix >> 20)
	if ex - ey > 16 {
		// 2nd round, good to 118 bits
		t := r
		w = f_n * rem_pio2_pio2_2
		r = t - w
		w = f_n * rem_pio2_pio2_2t - ((t - r) - w)
		y0 = r - w
		ey2 := i32(f64_to_bits(y0) >> 52) & 0x7ff
		if ex - ey2 > 49 {
			// 3rd round, good to 151 bits, covers all cases
			t2 := r
			w = f_n * rem_pio2_pio2_3
			r = t2 - w
			w = f_n * rem_pio2_pio2_3t - ((t2 - r) - w)
			y0 = r - w
		}
	}
	y1 := (r - y0) - w
	return n, y0, y1
}

// rem_pio2 returns n and the remainder of x rem pi/2 as y0 + y1. It uses
// rem_pio2_large for large x. The caller must handle |x| ~<= pi/4, where
// no reduction is needed.
fn rem_pio2(x f64) (i32, f64, f64) {
	x1p24 := f64_from_bits(0x4170000000000000)

	sign := i32(f64_to_bits(x) >> 63)
	ix := u32(f64_to_bits(x) >> 32) & 0x7fffffff

	if ix <= 0x400f6a7a {
		// |x| ~<= 5pi/4
		if (ix & 0xfffff) == 0x921fb {
			// |x| ~= pi/2 or 2pi/2
			return rem_pio2_medium(x, ix) // cancellation -- use medium case
		}
		if ix <= 0x4002d97c {
			// |x| ~<= 3pi/4
			if sign == 0 {
				z := x - rem_pio2_pio2_1 // one round good to 85 bits
				y0 := z - rem_pio2_pio2_1t
				y1 := (z - y0) - rem_pio2_pio2_1t
				return 1, y0, y1
			} else {
				z := x + rem_pio2_pio2_1
				y0 := z + rem_pio2_pio2_1t
				y1 := (z - y0) + rem_pio2_pio2_1t
				return -1, y0, y1
			}
		} else if sign == 0 {
			z := x - 2.0 * rem_pio2_pio2_1
			y0 := z - 2.0 * rem_pio2_pio2_1t
			y1 := (z - y0) - 2.0 * rem_pio2_pio2_1t
			return 2, y0, y1
		} else {
			z := x + 2.0 * rem_pio2_pio2_1
			y0 := z + 2.0 * rem_pio2_pio2_1t
			y1 := (z - y0) + 2.0 * rem_pio2_pio2_1t
			return -2, y0, y1
		}
	}
	if ix <= 0x401c463b {
		// |x| ~<= 9pi/4
		if ix <= 0x4015fdbc {
			// |x| ~<= 7pi/4
			if ix == 0x4012d97c {
				// |x| ~= 3pi/2
				return rem_pio2_medium(x, ix)
			}
			if sign == 0 {
				z := x - 3.0 * rem_pio2_pio2_1
				y0 := z - 3.0 * rem_pio2_pio2_1t
				y1 := (z - y0) - 3.0 * rem_pio2_pio2_1t
				return 3, y0, y1
			} else {
				z := x + 3.0 * rem_pio2_pio2_1
				y0 := z + 3.0 * rem_pio2_pio2_1t
				y1 := (z - y0) + 3.0 * rem_pio2_pio2_1t
				return -3, y0, y1
			}
		} else {
			if ix == 0x401921fb {
				// |x| ~= 4pi/2
				return rem_pio2_medium(x, ix)
			}
			if sign == 0 {
				z := x - 4.0 * rem_pio2_pio2_1
				y0 := z - 4.0 * rem_pio2_pio2_1t
				y1 := (z - y0) - 4.0 * rem_pio2_pio2_1t
				return 4, y0, y1
			} else {
				z := x + 4.0 * rem_pio2_pio2_1
				y0 := z + 4.0 * rem_pio2_pio2_1t
				y1 := (z - y0) + 4.0 * rem_pio2_pio2_1t
				return -4, y0, y1
			}
		}
	}
	if ix < 0x413921fb {
		// |x| ~< 2^20*(pi/2), medium size
		return rem_pio2_medium(x, ix)
	}
	// all other (large) arguments
	if ix >= 0x7ff00000 {
		// x is inf or NaN
		y0 := x - x
		y1 := y0
		return 0, y0, y1
	}
	// set z = scalbn(|x|, -ilogb(x) + 23)
	mut ui := f64_to_bits(x)
	ui &= ~u64(1) >> 12
	ui |= u64(0x3ff + 23) << 52
	mut z := f64_from_bits(ui)
	mut tx := [3]f64{}
	for i in 0 .. 2 {
		tx[i] = f64(i32(z))
		z = (z - tx[i]) * x1p24
	}
	tx[2] = z
	// skip zero terms, first term is non-zero
	mut i := 2
	for i != 0 && tx[i] == 0.0 {
		i--
	}
	mut ty := [3]f64{}
	n := rem_pio2_large(tx, i + 1, mut ty, (i32(ix) >> 20) - (0x3ff + 23), 1)
	if sign != 0 {
		return -n, -ty[0], -ty[1]
	}
	return n, ty[0], ty[1]
}

// Constants for rem_pio2f.
const rem_pio2f_toint = f64_from_bits(0x4338000000000000) // 1.5 / f64::EPSILON
// 53 bits of 2/pi
const rem_pio2f_inv_pio2 = f64_from_bits(0x3fe45f306dc9c883) // 6.36619772367581382433e-01
// first 25 bits of pi/2
const rem_pio2f_pio2_1 = f64_from_bits(0x3ff921fb50000000) // 1.57079631090164184570e+00
// pi/2 - pio2_1
const rem_pio2f_pio2_1t = f64_from_bits(0x3e5110b4611a6263) // 1.58932547735281966916e-08

// rem_pio2f returns n and the remainder of x rem pi/2. It uses double
// precision for everything except passing x, and rem_pio2_large for large x.
fn rem_pio2f(x f32) (i32, f64) {
	x64 := f64(x)

	ix := f32_to_bits(x) & 0x7fffffff
	// 25+53 bit pi is good enough for medium size
	if ix < 0x4dc90fdb {
		// |x| ~< 2^28*(pi/2), medium size
		// Use a specialized rint() to get fn. Assume round-to-nearest.
		tmp := x64 * rem_pio2f_inv_pio2 + rem_pio2f_toint
		f_n := tmp - rem_pio2f_toint
		return i32(f_n), x64 - f_n * rem_pio2f_pio2_1 - f_n * rem_pio2f_pio2_1t
	}
	if ix >= 0x7f800000 {
		// x is inf or NaN
		return 0, x64 - x64
	}
	// scale x into [2^23, 2^24-1]
	sign := (f32_to_bits(x) >> 31) != 0
	e0 := i32((ix >> 23) - (0x7f + 23)) // e0 = ilogb(|x|)-23, positive
	mut tx := [3]f64{}
	tx[0] = f64(f32_from_bits(ix - u32(e0 << 23)))
	mut ty := [3]f64{}
	n := rem_pio2_large(tx, 1, mut ty, e0, 0)
	if sign {
		return -n, -ty[0]
	}
	return n, ty[0]
}
