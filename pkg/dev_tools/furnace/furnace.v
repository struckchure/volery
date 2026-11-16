// Independent acceptance arithmetic; never calls the shader's BRDF/DFG fit.
module furnace

import math as stdmath
import volery.pkg.camera
import volery.pkg.environment
import volery.pkg.image

pub const radiance = f32(500)

// environment_map builds constant HDR radiance, invariant under diffuse and GGX convolution.
pub fn environment_map(mip_chain bool) environment.EnvironmentMap {
	if !mip_chain {
		return environment.EnvironmentMap.solid([radiance, radiance, radiance, f32(1)]!)
	}
	mut levels := []environment.CubeLevel{}
	for size in [8, 4, 2, 1] {
		mut data := []f32{cap: size * size * 24}
		for _ in 0 .. size * size * 6 {
			data << [radiance, radiance, radiance, f32(1)]
		}
		levels << environment.CubeLevel{ size: size, data: data }
	}
	return environment.EnvironmentMap{ diffuse: levels, specular: levels }
}

// decode_srgb converts an encoded sRGB channel to linear light.
pub fn decode_srgb(value f64) f64 {
	return if value <= 0.04045 { value / 12.92 } else { stdmath.pow((value + 0.055) / 1.055, 2.4) }
}

// mean_radiance measures an opaque square patch after undoing sRGB and camera exposure.
pub fn mean_radiance(capture &image.Image, x u32, y u32, size u32, exposure camera.Exposure) !f64 {
	if capture.format !in [.rgba8_unorm, .rgba8_unorm_srgb] || size == 0
		|| x >= capture.width || y >= capture.height || size > capture.width - x
		|| size > capture.height - y || capture.data.len != int(capture.width) * int(capture.height) * 4
		|| !stdmath.is_finite(exposure.ev100) || exposure.ev100 < -32 || exposure.ev100 > 32 {
		return error('furnace: invalid RGBA8 capture, patch or exposure')
	}
	mut sum := f64(0)
	for py in y .. y + size {
		for px in x .. x + size {
			pixel := capture.pixel_rgba8(px, py)
			if pixel[3] != 255 { return error('furnace: interior patch is not opaque') }
			sum += 0.2126 * decode_srgb(f64(pixel[0]) / 255) +
				0.7152 * decode_srgb(f64(pixel[1]) / 255) +
				0.0722 * decode_srgb(f64(pixel[2]) / 255)
		}
	}
	return sum / f64(size * size) / f64(exposure.exposure())
}

// accept checks the reference budget: 1% energy plus half an sRGB8 quantization step.
// Do not replace with a broad "nonblack" or shader-self-consistency assertion.
pub fn accept(mean f64, exposure camera.Exposure) ! {
	target := f64(radiance) * exposure.exposure()
	if !stdmath.is_finite(mean) || !stdmath.is_finite(target) || target <= 0 || target >= 1 {
		return error('furnace: nonfinite measurement or clipped reference exposure')
	}
	srgb := if target <= 0.0031308 {
		12.92 * target
	} else {
		1.055 * stdmath.pow(target, 1.0 / 2.4) - 0.055
	}
	quantization := (decode_srgb(srgb + 0.5 / 255) - decode_srgb(srgb - 0.5 / 255)) * 0.5 / exposure.exposure()
	tolerance := f64(radiance) * 0.01 + quantization
	if stdmath.abs(mean - radiance) > tolerance {
		return error('furnace energy mismatch: measured ${mean:.3f}, authored ${radiance}, tolerance ${tolerance:.3f}')
	}
}
