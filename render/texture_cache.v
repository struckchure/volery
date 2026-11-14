module render

// TextureCache hands out textures by descriptor and reuses them across
// frames (Bevy's `TextureCache`): a texture taken this frame is not given
// out again until the next one, and textures unused for 3 frames are freed
// by `update` (run in the cleanup set).
pub struct TextureCache {
mut:
	entries map[string][]CachedTextureEntry
}

struct CachedTextureEntry {
mut:
	texture      Texture
	taken        bool
	frames_since int
}

// get returns a free texture matching `d`, creating one when none is free.
pub fn (mut c TextureCache) get(d TextureDescriptor) !Texture {
	key := d.key()
	mut list := c.entries[key] or { []CachedTextureEntry{} }
	for mut e in list {
		if !e.taken {
			e.taken = true
			e.frames_since = 0
			c.entries[key] = list
			return e.texture
		}
	}
	t := create_texture(d, [])!
	list << CachedTextureEntry{
		texture: t
		taken:   true
	}
	c.entries[key] = list
	return t
}

// update frees textures unused for more than 3 frames and makes every
// texture available again (Bevy's `TextureCache::update`).
pub fn (mut c TextureCache) update() {
	for key, list in c.entries {
		mut kept := []CachedTextureEntry{cap: list.len}
		for e in list {
			mut n := e
			if n.taken {
				n.taken = false
				n.frames_since = 0
			} else {
				n.frames_since++
			}
			if n.frames_since > 3 {
				n.texture.destroy()
				continue
			}
			kept << n
		}
		if kept.len == 0 {
			c.entries.delete(key)
		} else {
			c.entries[key] = kept
		}
	}
}

// len returns the number of cached textures.
// destroy releases all cached view textures, including those taken this frame.
pub fn (mut c TextureCache) destroy() {
	for _, list in c.entries {
		for entry in list {
			entry.texture.destroy()
		}
	}
	c.entries.clear()
}

// len returns the number of cached textures.
pub fn (c &TextureCache) len() int {
	mut n := 0
	for _, list in c.entries {
		n += list.len
	}
	return n
}
