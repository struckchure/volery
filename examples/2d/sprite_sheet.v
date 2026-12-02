// sprite_sheet: an animated sprite: a seven-frame sheet in one image as a
// texture atlas, stepping through frames 1–6 every 0.1 s (Bevy's
// 2d/sprite_sheet). Bounded run: it checks the frame order, including the
// wrap from 6 back to 1, and that each capture shows the frame the system
// selected.
import os
import time
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.sprite
import volery.pkg.sprite_render
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

// palette is each sheet frame's colour (frame 0, the idle pose, is unused).
const palette = [[u8(128), 128, 128], [u8(230), 40, 40], [u8(240), 160, 30], [u8(230), 230, 40],
	[u8(40), 200, 60], [u8(40), 120, 240], [u8(170), 60, 220]]

const frame_px = 24

// AnimationIndices is the range of sheet frames the animation plays.
struct AnimationIndices {
	first int
	last  int
}

// AnimationTimer steps the animation.
struct AnimationTimer {
mut:
	timer vtime.Timer
}

struct Probe {
mut:
	indices []int // every index the animation selected, in order
	shown   []int // the index at each capture
}

const capture_frames = [20, 47]

fn main() {
	os.mkdir_all('build') or { panic(err) }
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'sprite_sheet'
				resolution:   window.WindowResolution.new(640, 480)
				present_mode: if os.getenv('VOLERY_PROBE_NO_VSYNC') == '1' {
					.immediate
				} else {
					.auto_vsync
				}
			}
		})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_plugins(sprite_render.SpriteRenderPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(Probe{})
		.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.chain([ecs.system(AnimateSprite{}), ecs.system(Capture{})]))
	if a.run().is_error() {
		eprintln('sprite_sheet exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('sprite_sheet: ${err}')
		exit(1)
	}
}

struct Setup {
mut:
	commands ecs.Commands
	images   ecs.ResMut[asset.Assets[image.Image]]
	layouts  ecs.ResMut[asset.Assets[image.TextureAtlasLayout]]
}

fn (mut s Setup) run() ! {
	w := frame_px * palette.len
	mut sheet := image.Image.new(u32(w), frame_px, .rgba8_unorm_srgb)
	for y in 0 .. frame_px {
		for x in 0 .. w {
			o := (y * w + x) * 4
			c := palette[x / frame_px]
			sheet.data[o] = c[0]
			sheet.data[o + 1] = c[1]
			sheet.data[o + 2] = c[2]
			sheet.data[o + 3] = 255
		}
	}
	texture := s.images.get_mut().add(sheet)
	layout := s.layouts.get_mut().add(image.TextureAtlasLayout.from_grid([
		u32(frame_px),
		u32(frame_px),
	]!,
		u32(palette.len), 1, none, none))
	indices := AnimationIndices{
		first: 1
		last:  6
	}
	s.commands.spawn(camera.Camera2d{}).insert(render.Tonemapping.none)
	s.commands.spawn(sprite.Sprite{
		image:         texture
		texture_atlas: sprite.TextureAtlas{
			layout: layout
			index:  indices.first
		}
	})
		.insert(transform.Transform{ scale: math.Vec3{6, 6, 1} })
		.insert(indices)
		.insert(AnimationTimer{ timer: vtime.new_timer(time.second / 10, .repeating) })
}

struct Animated {
	indices &AnimationIndices
mut:
	timer  &AnimationTimer
	sprite &sprite.Sprite
}

struct AnimateSprite {
mut:
	t     ecs.Res[vtime.Time[vtime.Empty]]
	q     ecs.Query[Animated]
	probe ecs.ResMut[Probe]
}

// run is Bevy's animate_sprite.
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
				s.probe.get_mut().indices << atlas.index
			}
		}
	}
}

struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	q        ecs.Query[Animated]
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	i := capture_frames.index(n)
	if i >= 0 {
		for a in s.q.iter_mut() {
			atlas := a.sprite.texture_atlas or { return error('the sprite lost its atlas') }
			s.probe.get_mut().shown << atlas.index
		}
		s.commands.spawn(render.Screenshot{ path: 'build/sprite_sheet-${i}.png' })
	}
	if n >= 60 {
		s.exit.write(app.AppExit.success())
	}
}

fn check(p &Probe) ! {
	// Every 0.1 s for 1 s: 2, 3, 4, 5, 6, 1, 2, ...
	if p.indices.len < 7 {
		return error('only ${p.indices.len} animation steps')
	}
	for k, idx in p.indices {
		want := (k + 1) % 6 + 1
		if idx != want {
			return error('step ${k}: index ${idx}, want ${want} (${p.indices})')
		}
	}
	if p.shown.len != capture_frames.len || p.shown[0] == p.shown[1] {
		return error('captures show indices ${p.shown}, want two different frames')
	}
	for i, idx in p.shown {
		img := image.decode(os.read_bytes('build/sprite_sheet-${i}.png')!, .png, false)!
		got := img.pixel_rgba8(img.width / 2, img.height / 2)
		want := palette[idx]
		for c in 0 .. 3 {
			d := int(got[c]) - int(want[c])
			if d > 6 || d < -6 {
				return error('capture ${i}: centre ${got}, want frame ${idx} ${want}')
			}
		}
	}
}
