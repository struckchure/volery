// sprite_picking (Bevy's `examples/picking/sprite_picking.rs`): sprites with
// every anchor, and an animated atlas sprite, recoloured by pointer events. A
// sprite is only hit over an opaque texel (the default `alpha_threshold`).
// Bevy's bird and character images are not in this repository, so the images
// are generated: a disc with transparent corners, and a seven-frame sheet.
import time
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.math.ops
import volery.pkg.picking
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.sprite
import volery.pkg.sprite_render
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(sprite_render.SpriteRenderPlugin{})
		.add_plugins(picking.DefaultPickingPlugins{})
		.add_plugins(sprite.SpritePickingPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.add_systems(app.startup, ecs.chain([ecs.system(Setup{}), ecs.system(SetupAtlas{})]))
		.add_systems(app.update, ecs.group([ecs.system(MoveSprite{}), ecs.system(AnimateSprite{})]))
		.run()
}

// Mover marks the parent that moves the anchor grid.
struct Mover {}

struct MoverItem {
mut:
	tf &transform.Transform
	_  ecs.With[Mover]
}

struct MoveSprite {
	clock ecs.Res[vtime.Time[vtime.Empty]]
mut:
	q ecs.Query[MoverItem]
}

fn (mut s MoveSprite) run() ! {
	t := s.clock.get().elapsed_secs() * 0.1
	for mut m in s.q.iter_mut() {
		m.tf.translation.x = 50 * ops.sin(t)
		m.tf.translation.y = 50 * ops.sin(t * 2)
	}
}

// RecolorOn sets the target sprite's colour when event `E` arrives (Bevy's
// `recolor_on::<E>`).
struct RecolorOn[E] {
	color color.Color
mut:
	ev      ecs.On[E]
	sprites ecs.Query[SpriteItem]
}

struct SpriteItem {
mut:
	s &sprite.Sprite
}

fn (mut o RecolorOn[E]) run() ! {
	mut item := o.sprites.get_mut(o.ev.entity()) or { return }
	item.s.color = o.color
}

// recolor adds the four recolouring observers Bevy adds to each sprite.
fn recolor(ec ecs.EntityCommands, over color.Color, out color.Color, press color.Color, release color.Color) {
	ec.observe(ecs.observer(RecolorOn[picking.PointerOver]{
		color: over
	}))
	ec.observe(ecs.observer(RecolorOn[picking.PointerOut]{
		color: out
	}))
	ec.observe(ecs.observer(RecolorOn[picking.PointerPress]{
		color: press
	}))
	ec.observe(ecs.observer(RecolorOn[picking.PointerRelease]{
		color: release
	}))
}

// disc is a white disc on a transparent square, standing in for Bevy's bird.
fn disc(size int) image.Image {
	mut img := image.Image.new(u32(size), u32(size), .rgba8_unorm_srgb)
	r := f32(size) / 2
	for y in 0 .. size {
		for x in 0 .. size {
			dx := f32(x) + 0.5 - r
			dy := f32(y) + 0.5 - r
			if dx * dx + dy * dy <= r * r {
				o := (y * size + x) * 4
				img.data[o] = 255
				img.data[o + 1] = 255
				img.data[o + 2] = 255
				img.data[o + 3] = 255
			}
		}
	}
	return img
}

struct Setup {
mut:
	commands ecs.Commands
	images   ecs.ResMut[asset.Assets[image.Image]]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera2d{})
	length := f32(128)
	size := math.vec2(length / 2, length / 2)
	bird := s.images.get_mut().add(disc(64))
	anchors := [sprite.anchor_top_left, sprite.anchor_top_center, sprite.anchor_top_right,
		sprite.anchor_center_left, sprite.anchor_center, sprite.anchor_center_right,
		sprite.anchor_bottom_left, sprite.anchor_bottom_center, sprite.anchor_bottom_right]
	parent := s.commands.spawn(transform.Transform{}).insert(camera.Visibility.inherited).insert(Mover{}).id()
	for k, anchor in anchors {
		i := f32(k % 3)
		j := f32(k / 3)
		// A black square behind each sprite shows its anchor point.
		back := s.commands.spawn(sprite.Sprite{
			color:       color.color_black
			custom_size: size
		})
			.insert(transform.from_xyz(i * length - length, j * length - length, -1))
			.insert(picking.Pickable{})
			.insert(ecs.ChildOf{parent})
		recolor(back, color.srgb(0, 1, 1), color.color_black, color.srgb(1, 1, 0), color.srgb(0,
			1, 1))
		front := s.commands.spawn(sprite.Sprite{
			image:       bird
			custom_size: size
			color:       color.srgb(1, 0, 0)
			anchor:      anchor
		})
			.insert(transform.from_xyz(i * length - length, j * length - length, 0).with_scale(math.vec3(1 +
				(i - 1) * 0.2, 1 + (i - 1) * 0.2, 1 + (i - 1) * 0.2)).with_rotation(math.quat_from_rotation_z((j - 1) * 0.2)))
			.insert(picking.Pickable{})
			.insert(ecs.ChildOf{parent})
		recolor(front, color.srgb(0, 1, 0), color.srgb(1, 0, 0), color.srgb(0, 0, 1), color.srgb(0,
			1, 0))
	}
}

struct AnimationIndices {
	first int
	last  int
}

struct AnimationTimer {
mut:
	timer vtime.Timer
}

struct SetupAtlas {
mut:
	commands ecs.Commands
	images   ecs.ResMut[asset.Assets[image.Image]]
	layouts  ecs.ResMut[asset.Assets[image.TextureAtlasLayout]]
}

// run builds a seven-frame sheet of discs in changing shades, standing in for
// Bevy's running character.
fn (mut s SetupAtlas) run() ! {
	frame := 24
	frames := 7
	mut sheet := image.Image.new(u32(frame * frames), u32(frame), .rgba8_unorm_srgb)
	one := disc(frame)
	for f in 0 .. frames {
		for y in 0 .. frame {
			for x in 0 .. frame {
				src := (y * frame + x) * 4
				dst := (y * frame * frames + f * frame + x) * 4
				sheet.data[dst] = u8(120 + f * 20)
				sheet.data[dst + 1] = u8(255 - f * 30)
				sheet.data[dst + 2] = 200
				sheet.data[dst + 3] = one.data[src + 3]
			}
		}
	}
	texture := s.images.get_mut().add(sheet)
	layout := s.layouts.get_mut().add(image.TextureAtlasLayout.from_grid([u32(frame), u32(frame)]!,
		u32(frames), 1, none, none))
	indices := AnimationIndices{1, 6}
	e := s.commands.spawn(sprite.Sprite.from_atlas_image(texture, sprite.TextureAtlas{
		layout: layout
		index:  indices.first
	}))
		.insert(transform.from_xyz(300, 0, 0).with_scale(math.vec3(6, 6, 6)))
		.insert(indices)
		.insert(AnimationTimer{ timer: vtime.new_timer(time.second / 10, .repeating) })
		.insert(picking.Pickable{})
	recolor(e, color.srgb(0, 1, 1), color.srgb(1, 1, 1), color.srgb(1, 1, 0), color.srgb(0, 1,
		1))
}

struct Animated {
	indices &AnimationIndices
mut:
	timer  &AnimationTimer
	sprite &sprite.Sprite
}

struct AnimateSprite {
mut:
	t ecs.Res[vtime.Time[vtime.Empty]]
	q ecs.Query[Animated]
}

fn (mut s AnimateSprite) run() ! {
	for mut a in s.q.iter_mut() {
		if a.timer.timer.tick(s.t.get().delta()).just_finished() {
			if mut atlas := a.sprite.texture_atlas {
				atlas.index = if atlas.index == a.indices.last {
					a.indices.first
				} else {
					atlas.index + 1
				}
				a.sprite.texture_atlas = atlas
			}
		}
	}
}
