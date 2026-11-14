module pbr

// Bevy's legacy specular alpha modulates reflectance; Khronos specular alpha
// multiplies dielectric F0 directly. Keep authored texture semantics explicit.
pub enum SpecularTextureEncoding {
	bevy
	khronos
}
