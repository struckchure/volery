// The conversions T12b adds that go through another space, following
// Bevy's `From` impls exactly (`X::from(value).into()`), so each one does
// the arithmetic Bevy's chain does and rounds the same way. Generated from
// bevy_color/src/*.rs: for every pair of spaces where one is Lab, LCH or an
// Ok* space, the impl's intermediate space; each method cites the file the
// impl is in. The direct conversions are in lab.v, oklab.v and okhsx.v, and
// those among the T12a spaces in their own files. Conventions:
// color/README.md.
module color

// to_laba converts through Xyza (Bevy laba.rs).
pub fn (c Srgba) to_laba() Laba {
	return c.to_xyza().to_laba()
}

// to_lcha converts through Laba (Bevy lcha.rs).
pub fn (c Srgba) to_lcha() Lcha {
	return c.to_laba().to_lcha()
}

// to_oklaba converts through LinearRgba (Bevy oklaba.rs).
pub fn (c Srgba) to_oklaba() Oklaba {
	return c.to_linear_rgba().to_oklaba()
}

// to_oklcha converts through Oklaba (Bevy oklcha.rs).
pub fn (c Srgba) to_oklcha() Oklcha {
	return c.to_oklaba().to_oklcha()
}

// to_okhsla converts through Oklaba (Bevy okhsla.rs).
pub fn (c Srgba) to_okhsla() Okhsla {
	return c.to_oklaba().to_okhsla()
}

// to_okhsva converts through Oklaba (Bevy okhsva.rs).
pub fn (c Srgba) to_okhsva() Okhsva {
	return c.to_oklaba().to_okhsva()
}

// to_okhwba converts through Okhsva (Bevy okhwba.rs).
pub fn (c Srgba) to_okhwba() Okhwba {
	return c.to_okhsva().to_okhwba()
}

// to_laba converts through Xyza (Bevy laba.rs).
pub fn (c LinearRgba) to_laba() Laba {
	return c.to_xyza().to_laba()
}

// to_lcha converts through Laba (Bevy lcha.rs).
pub fn (c LinearRgba) to_lcha() Lcha {
	return c.to_laba().to_lcha()
}

// to_oklcha converts through Oklaba (Bevy oklcha.rs).
pub fn (c LinearRgba) to_oklcha() Oklcha {
	return c.to_oklaba().to_oklcha()
}

// to_okhsla converts through Oklaba (Bevy okhsla.rs).
pub fn (c LinearRgba) to_okhsla() Okhsla {
	return c.to_oklaba().to_okhsla()
}

// to_okhsva converts through Oklaba (Bevy okhsva.rs).
pub fn (c LinearRgba) to_okhsva() Okhsva {
	return c.to_oklaba().to_okhsva()
}

// to_okhwba converts through Okhsva (Bevy okhwba.rs).
pub fn (c LinearRgba) to_okhwba() Okhwba {
	return c.to_okhsva().to_okhwba()
}

// to_laba converts through Xyza (Bevy laba.rs).
pub fn (c Hsla) to_laba() Laba {
	return c.to_xyza().to_laba()
}

// to_lcha converts through Hsva (Bevy hsla.rs).
pub fn (c Hsla) to_lcha() Lcha {
	return c.to_hsva().to_lcha()
}

// to_oklaba converts through LinearRgba (Bevy oklaba.rs).
pub fn (c Hsla) to_oklaba() Oklaba {
	return c.to_linear_rgba().to_oklaba()
}

// to_oklcha converts through Oklaba (Bevy oklcha.rs).
pub fn (c Hsla) to_oklcha() Oklcha {
	return c.to_oklaba().to_oklcha()
}

// to_okhsla converts through Oklaba (Bevy okhsla.rs).
pub fn (c Hsla) to_okhsla() Okhsla {
	return c.to_oklaba().to_okhsla()
}

// to_okhsva converts through Oklaba (Bevy okhsva.rs).
pub fn (c Hsla) to_okhsva() Okhsva {
	return c.to_oklaba().to_okhsva()
}

// to_okhwba converts through Okhsva (Bevy okhwba.rs).
pub fn (c Hsla) to_okhwba() Okhwba {
	return c.to_okhsva().to_okhwba()
}

// to_laba converts through Xyza (Bevy laba.rs).
pub fn (c Hsva) to_laba() Laba {
	return c.to_xyza().to_laba()
}

// to_lcha converts through Hwba (Bevy hsva.rs).
pub fn (c Hsva) to_lcha() Lcha {
	return c.to_hwba().to_lcha()
}

// to_oklaba converts through LinearRgba (Bevy oklaba.rs).
pub fn (c Hsva) to_oklaba() Oklaba {
	return c.to_linear_rgba().to_oklaba()
}

// to_oklcha converts through Oklaba (Bevy oklcha.rs).
pub fn (c Hsva) to_oklcha() Oklcha {
	return c.to_oklaba().to_oklcha()
}

// to_okhsla converts through Oklaba (Bevy okhsla.rs).
pub fn (c Hsva) to_okhsla() Okhsla {
	return c.to_oklaba().to_okhsla()
}

// to_okhsva converts through Oklaba (Bevy okhsva.rs).
pub fn (c Hsva) to_okhsva() Okhsva {
	return c.to_oklaba().to_okhsva()
}

// to_okhwba converts through Okhsva (Bevy okhwba.rs).
pub fn (c Hsva) to_okhwba() Okhwba {
	return c.to_okhsva().to_okhwba()
}

// to_laba converts through Xyza (Bevy laba.rs).
pub fn (c Hwba) to_laba() Laba {
	return c.to_xyza().to_laba()
}

// to_lcha converts through Srgba (Bevy hwba.rs).
pub fn (c Hwba) to_lcha() Lcha {
	return c.to_srgba().to_lcha()
}

// to_oklaba converts through LinearRgba (Bevy oklaba.rs).
pub fn (c Hwba) to_oklaba() Oklaba {
	return c.to_linear_rgba().to_oklaba()
}

// to_oklcha converts through Oklaba (Bevy oklcha.rs).
pub fn (c Hwba) to_oklcha() Oklcha {
	return c.to_oklaba().to_oklcha()
}

// to_okhsla converts through Oklaba (Bevy okhsla.rs).
pub fn (c Hwba) to_okhsla() Okhsla {
	return c.to_oklaba().to_okhsla()
}

// to_okhsva converts through Oklaba (Bevy okhsva.rs).
pub fn (c Hwba) to_okhsva() Okhsva {
	return c.to_oklaba().to_okhsva()
}

// to_okhwba converts through Okhsva (Bevy okhwba.rs).
pub fn (c Hwba) to_okhwba() Okhwba {
	return c.to_okhsva().to_okhwba()
}

// to_srgba converts through Xyza (Bevy laba.rs).
pub fn (c Laba) to_srgba() Srgba {
	return c.to_xyza().to_srgba()
}

// to_linear_rgba converts through Xyza (Bevy laba.rs).
pub fn (c Laba) to_linear_rgba() LinearRgba {
	return c.to_xyza().to_linear_rgba()
}

// to_hsla converts through Xyza (Bevy laba.rs).
pub fn (c Laba) to_hsla() Hsla {
	return c.to_xyza().to_hsla()
}

// to_hsva converts through Xyza (Bevy laba.rs).
pub fn (c Laba) to_hsva() Hsva {
	return c.to_xyza().to_hsva()
}

// to_hwba converts through Xyza (Bevy laba.rs).
pub fn (c Laba) to_hwba() Hwba {
	return c.to_xyza().to_hwba()
}

// to_oklaba converts through Xyza (Bevy laba.rs).
pub fn (c Laba) to_oklaba() Oklaba {
	return c.to_xyza().to_oklaba()
}

// to_oklcha converts through Oklaba (Bevy oklcha.rs).
pub fn (c Laba) to_oklcha() Oklcha {
	return c.to_oklaba().to_oklcha()
}

// to_okhsla converts through Oklaba (Bevy okhsla.rs).
pub fn (c Laba) to_okhsla() Okhsla {
	return c.to_oklaba().to_okhsla()
}

// to_okhsva converts through Oklaba (Bevy okhsva.rs).
pub fn (c Laba) to_okhsva() Okhsva {
	return c.to_oklaba().to_okhsva()
}

// to_okhwba converts through Okhsva (Bevy okhwba.rs).
pub fn (c Laba) to_okhwba() Okhwba {
	return c.to_okhsva().to_okhwba()
}

// to_srgba converts through Laba (Bevy lcha.rs).
pub fn (c Lcha) to_srgba() Srgba {
	return c.to_laba().to_srgba()
}

// to_linear_rgba converts through Laba (Bevy lcha.rs).
pub fn (c Lcha) to_linear_rgba() LinearRgba {
	return c.to_laba().to_linear_rgba()
}

// to_hsla converts through Hsva (Bevy hsla.rs).
pub fn (c Lcha) to_hsla() Hsla {
	return c.to_hsva().to_hsla()
}

// to_hsva converts through Hwba (Bevy hsva.rs).
pub fn (c Lcha) to_hsva() Hsva {
	return c.to_hwba().to_hsva()
}

// to_hwba converts through Srgba (Bevy hwba.rs).
pub fn (c Lcha) to_hwba() Hwba {
	return c.to_srgba().to_hwba()
}

// to_oklaba converts through LinearRgba (Bevy oklaba.rs).
pub fn (c Lcha) to_oklaba() Oklaba {
	return c.to_linear_rgba().to_oklaba()
}

// to_oklcha converts through Oklaba (Bevy oklcha.rs).
pub fn (c Lcha) to_oklcha() Oklcha {
	return c.to_oklaba().to_oklcha()
}

// to_xyza converts through Laba (Bevy lcha.rs).
pub fn (c Lcha) to_xyza() Xyza {
	return c.to_laba().to_xyza()
}

// to_okhsla converts through Oklaba (Bevy okhsla.rs).
pub fn (c Lcha) to_okhsla() Okhsla {
	return c.to_oklaba().to_okhsla()
}

// to_okhsva converts through Oklaba (Bevy okhsva.rs).
pub fn (c Lcha) to_okhsva() Okhsva {
	return c.to_oklaba().to_okhsva()
}

// to_okhwba converts through Okhsva (Bevy okhwba.rs).
pub fn (c Lcha) to_okhwba() Okhwba {
	return c.to_okhsva().to_okhwba()
}

// to_srgba converts through LinearRgba (Bevy oklaba.rs).
pub fn (c Oklaba) to_srgba() Srgba {
	return c.to_linear_rgba().to_srgba()
}

// to_hsla converts through LinearRgba (Bevy oklaba.rs).
pub fn (c Oklaba) to_hsla() Hsla {
	return c.to_linear_rgba().to_hsla()
}

// to_hsva converts through LinearRgba (Bevy oklaba.rs).
pub fn (c Oklaba) to_hsva() Hsva {
	return c.to_linear_rgba().to_hsva()
}

// to_hwba converts through LinearRgba (Bevy oklaba.rs).
pub fn (c Oklaba) to_hwba() Hwba {
	return c.to_linear_rgba().to_hwba()
}

// to_laba converts through Xyza (Bevy laba.rs).
pub fn (c Oklaba) to_laba() Laba {
	return c.to_xyza().to_laba()
}

// to_lcha converts through LinearRgba (Bevy oklaba.rs).
pub fn (c Oklaba) to_lcha() Lcha {
	return c.to_linear_rgba().to_lcha()
}

// to_xyza converts through LinearRgba (Bevy oklaba.rs).
pub fn (c Oklaba) to_xyza() Xyza {
	return c.to_linear_rgba().to_xyza()
}

// to_okhwba converts through Okhsva (Bevy okhwba.rs).
pub fn (c Oklaba) to_okhwba() Okhwba {
	return c.to_okhsva().to_okhwba()
}

// to_srgba converts through Oklaba (Bevy oklcha.rs).
pub fn (c Oklcha) to_srgba() Srgba {
	return c.to_oklaba().to_srgba()
}

// to_linear_rgba converts through Oklaba (Bevy oklcha.rs).
pub fn (c Oklcha) to_linear_rgba() LinearRgba {
	return c.to_oklaba().to_linear_rgba()
}

// to_hsla converts through Oklaba (Bevy oklcha.rs).
pub fn (c Oklcha) to_hsla() Hsla {
	return c.to_oklaba().to_hsla()
}

// to_hsva converts through Oklaba (Bevy oklcha.rs).
pub fn (c Oklcha) to_hsva() Hsva {
	return c.to_oklaba().to_hsva()
}

// to_hwba converts through Oklaba (Bevy oklcha.rs).
pub fn (c Oklcha) to_hwba() Hwba {
	return c.to_oklaba().to_hwba()
}

// to_laba converts through Oklaba (Bevy oklcha.rs).
pub fn (c Oklcha) to_laba() Laba {
	return c.to_oklaba().to_laba()
}

// to_lcha converts through Oklaba (Bevy oklcha.rs).
pub fn (c Oklcha) to_lcha() Lcha {
	return c.to_oklaba().to_lcha()
}

// to_xyza converts through Oklaba (Bevy oklcha.rs).
pub fn (c Oklcha) to_xyza() Xyza {
	return c.to_oklaba().to_xyza()
}

// to_okhsla converts through Oklaba (Bevy okhsla.rs).
pub fn (c Oklcha) to_okhsla() Okhsla {
	return c.to_oklaba().to_okhsla()
}

// to_okhsva converts through Oklaba (Bevy okhsva.rs).
pub fn (c Oklcha) to_okhsva() Okhsva {
	return c.to_oklaba().to_okhsva()
}

// to_okhwba converts through Okhsva (Bevy okhwba.rs).
pub fn (c Oklcha) to_okhwba() Okhwba {
	return c.to_okhsva().to_okhwba()
}

// to_lcha converts through Laba (Bevy lcha.rs).
pub fn (c Xyza) to_lcha() Lcha {
	return c.to_laba().to_lcha()
}

// to_oklaba converts through LinearRgba (Bevy oklaba.rs).
pub fn (c Xyza) to_oklaba() Oklaba {
	return c.to_linear_rgba().to_oklaba()
}

// to_oklcha converts through Oklaba (Bevy oklcha.rs).
pub fn (c Xyza) to_oklcha() Oklcha {
	return c.to_oklaba().to_oklcha()
}

// to_okhsla converts through Oklaba (Bevy okhsla.rs).
pub fn (c Xyza) to_okhsla() Okhsla {
	return c.to_oklaba().to_okhsla()
}

// to_okhsva converts through Oklaba (Bevy okhsva.rs).
pub fn (c Xyza) to_okhsva() Okhsva {
	return c.to_oklaba().to_okhsva()
}

// to_okhwba converts through Okhsva (Bevy okhwba.rs).
pub fn (c Xyza) to_okhwba() Okhwba {
	return c.to_okhsva().to_okhwba()
}

// to_srgba converts through Oklaba (Bevy okhsla.rs).
pub fn (c Okhsla) to_srgba() Srgba {
	return c.to_oklaba().to_srgba()
}

// to_linear_rgba converts through Oklaba (Bevy okhsla.rs).
pub fn (c Okhsla) to_linear_rgba() LinearRgba {
	return c.to_oklaba().to_linear_rgba()
}

// to_hsla converts through Oklaba (Bevy okhsla.rs).
pub fn (c Okhsla) to_hsla() Hsla {
	return c.to_oklaba().to_hsla()
}

// to_hsva converts through Oklaba (Bevy okhsla.rs).
pub fn (c Okhsla) to_hsva() Hsva {
	return c.to_oklaba().to_hsva()
}

// to_hwba converts through Oklaba (Bevy okhsla.rs).
pub fn (c Okhsla) to_hwba() Hwba {
	return c.to_oklaba().to_hwba()
}

// to_laba converts through Oklaba (Bevy okhsla.rs).
pub fn (c Okhsla) to_laba() Laba {
	return c.to_oklaba().to_laba()
}

// to_lcha converts through Oklaba (Bevy okhsla.rs).
pub fn (c Okhsla) to_lcha() Lcha {
	return c.to_oklaba().to_lcha()
}

// to_oklcha converts through Oklaba (Bevy okhsla.rs).
pub fn (c Okhsla) to_oklcha() Oklcha {
	return c.to_oklaba().to_oklcha()
}

// to_xyza converts through Oklaba (Bevy okhsla.rs).
pub fn (c Okhsla) to_xyza() Xyza {
	return c.to_oklaba().to_xyza()
}

// to_okhsva converts through Oklaba (Bevy okhsva.rs).
pub fn (c Okhsla) to_okhsva() Okhsva {
	return c.to_oklaba().to_okhsva()
}

// to_okhwba converts through Okhsva (Bevy okhwba.rs).
pub fn (c Okhsla) to_okhwba() Okhwba {
	return c.to_okhsva().to_okhwba()
}

// to_srgba converts through Oklaba (Bevy okhsva.rs).
pub fn (c Okhsva) to_srgba() Srgba {
	return c.to_oklaba().to_srgba()
}

// to_linear_rgba converts through Oklaba (Bevy okhsva.rs).
pub fn (c Okhsva) to_linear_rgba() LinearRgba {
	return c.to_oklaba().to_linear_rgba()
}

// to_hsla converts through Oklaba (Bevy okhsva.rs).
pub fn (c Okhsva) to_hsla() Hsla {
	return c.to_oklaba().to_hsla()
}

// to_hsva converts through Oklaba (Bevy okhsva.rs).
pub fn (c Okhsva) to_hsva() Hsva {
	return c.to_oklaba().to_hsva()
}

// to_hwba converts through Oklaba (Bevy okhsva.rs).
pub fn (c Okhsva) to_hwba() Hwba {
	return c.to_oklaba().to_hwba()
}

// to_laba converts through Oklaba (Bevy okhsva.rs).
pub fn (c Okhsva) to_laba() Laba {
	return c.to_oklaba().to_laba()
}

// to_lcha converts through Oklaba (Bevy okhsva.rs).
pub fn (c Okhsva) to_lcha() Lcha {
	return c.to_oklaba().to_lcha()
}

// to_oklcha converts through Oklaba (Bevy okhsva.rs).
pub fn (c Okhsva) to_oklcha() Oklcha {
	return c.to_oklaba().to_oklcha()
}

// to_xyza converts through Oklaba (Bevy okhsva.rs).
pub fn (c Okhsva) to_xyza() Xyza {
	return c.to_oklaba().to_xyza()
}

// to_okhsla converts through Oklaba (Bevy okhsva.rs).
pub fn (c Okhsva) to_okhsla() Okhsla {
	return c.to_oklaba().to_okhsla()
}

// to_srgba converts through Okhsva (Bevy okhwba.rs).
pub fn (c Okhwba) to_srgba() Srgba {
	return c.to_okhsva().to_srgba()
}

// to_linear_rgba converts through Okhsva (Bevy okhwba.rs).
pub fn (c Okhwba) to_linear_rgba() LinearRgba {
	return c.to_okhsva().to_linear_rgba()
}

// to_hsla converts through Okhsva (Bevy okhwba.rs).
pub fn (c Okhwba) to_hsla() Hsla {
	return c.to_okhsva().to_hsla()
}

// to_hsva converts through Okhsva (Bevy okhwba.rs).
pub fn (c Okhwba) to_hsva() Hsva {
	return c.to_okhsva().to_hsva()
}

// to_hwba converts through Okhsva (Bevy okhwba.rs).
pub fn (c Okhwba) to_hwba() Hwba {
	return c.to_okhsva().to_hwba()
}

// to_laba converts through Okhsva (Bevy okhwba.rs).
pub fn (c Okhwba) to_laba() Laba {
	return c.to_okhsva().to_laba()
}

// to_lcha converts through Okhsva (Bevy okhwba.rs).
pub fn (c Okhwba) to_lcha() Lcha {
	return c.to_okhsva().to_lcha()
}

// to_oklaba converts through Okhsva (Bevy okhwba.rs).
pub fn (c Okhwba) to_oklaba() Oklaba {
	return c.to_okhsva().to_oklaba()
}

// to_oklcha converts through Okhsva (Bevy okhwba.rs).
pub fn (c Okhwba) to_oklcha() Oklcha {
	return c.to_okhsva().to_oklcha()
}

// to_xyza converts through Okhsva (Bevy okhwba.rs).
pub fn (c Okhwba) to_xyza() Xyza {
	return c.to_okhsva().to_xyza()
}

// to_okhsla converts through Okhsva (Bevy okhwba.rs).
pub fn (c Okhwba) to_okhsla() Okhsla {
	return c.to_okhsva().to_okhsla()
}
