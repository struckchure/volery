// Module codecs wraps vlib's pure-V decoders for `volery.image`, which
// cannot import vlib's `image` modules itself (same module name).
module codecs

import image.decoders.png
import image.decoders.jpeg
import image.decoders.bmp

// Decoded is RGBA8 pixels.
pub struct Decoded {
pub:
	width  int
	height int
	rgba   []u8
}

// decode_png decodes a PNG.
pub fn decode_png(b []u8) !Decoded {
	d := png.decode(b)!
	return Decoded{d.width, d.height, d.rgba}
}

// decode_jpeg decodes a JPEG.
pub fn decode_jpeg(b []u8) !Decoded {
	d := jpeg.decode(b)!
	return Decoded{d.width, d.height, d.rgba}
}

// decode_bmp decodes a BMP.
pub fn decode_bmp(b []u8) !Decoded {
	d := bmp.decode(b)!
	return Decoded{d.width, d.height, d.rgba}
}
