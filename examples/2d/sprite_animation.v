// sprite_animation: two sprites that play a six-frame animation once each
// time an arrow key is pressed; the left one at 10 frames per second, the
// right one at 20 (Bevy's 2d/sprite_animation). Bevy's character sheet is
// not in this repository, so the sheet is a generated row of seven 24-pixel
// frames, each a different colour with a darker border.
// Bounded run: a system sends presses of the right and left arrow keys; it checks
// the frames each sprite stepped through, that a sprite only animates after
// its key, and that a capture shows the frames the systems selected and the
// help text.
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
import volery.pkg.text
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window

// palette is each sheet frame's colour (frame 0, the idle pose, is unused).
const palette = [[u8(128), 128, 128], [u8(230), 40, 40], [u8(240), 160, 30], [u8(230), 230, 40],
	[u8(40), 200, 60], [u8(40), 120, 240], [u8(170), 60, 220]]

const frame_px = 24
const win_w = 1280
const win_h = 720
const capture = 'build/sprite_animation.png'

// The bounded run presses the right arrow, then the left arrow, then captures
// while the left sprite is still animating.
const press_right = 60
const press_left = 100
const capture_frame = 115
const last_frame = 170

// AnimationConfig is one sprite's animation: the sheet frames it plays, its
// speed, and the timer for the frame on screen.
struct AnimationConfig {
	first_sprite_index int
	last_sprite_index  int
	fps                u8
mut:
	frame_timer vtime.Timer
}

fn AnimationConfig.new(first int, last int, fps u8) AnimationConfig {
	return AnimationConfig{
		first_sprite_index: first
		last_sprite_index:  last
		fps:                fps
		frame_timer:        timer_from_fps(fps)
	}
}

fn timer_from_fps(fps u8) vtime.Timer {
	return vtime.timer_from_seconds(1.0 / f32(fps), .once)
}

struct LeftSprite {}

struct RightSprite {}

struct Step {
	frame int // the app frame of the step
	index int // the sheet frame selected
}

struct Probe {
mut:
	left        []Step
	right       []Step
	shown_left  int = -1
	shown_right int = -1
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'sprite_animation'
				resolution: window.WindowResolution.new(win_w, win_h)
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
		.add_plugins(text.TextPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(ui_render.UiRenderPlugin{})
	a.add_plugins(sdl.SdlPlugin{})
		.insert_resource(Probe{})
	if !sdl.interactive() {
		// One frame is 1/60 s whatever the display does, so the steps are exact.
		a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
		a.add_systems(app.first, ecs.system(PressKeys{}))
	}
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(ExecuteAnimations{}))
		.add_systems(
		// Press the right arrow key to animate the right sprite
		app.update, ecs.system(TriggerRight{}).run_if(ecs.condition(JustPressed{ key: .arrow_right })))
		.add_systems(
		// Press the left arrow key to animate the left sprite
		app.update, ecs.system(TriggerLeft{}).run_if(ecs.condition(JustPressed{ key: .arrow_left })))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('sprite_animation exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('sprite_animation: ${err}')
		exit(1)
	}
	println('SPRITE_ANIMATION_PASS: each sprite plays frames 2-6 and returns to 1 at its own speed, once at the start and once per key press')
}

// PressKeys is the bounded run's keyboard: it sends the key messages a
// person's presses would. (The SDL runner's scripted input runs without a
// display, so it cannot be used by a run that captures a frame.)
struct PressKeys {
	frames ecs.Res[app.FrameCount]
mut:
	keys ecs.MessageWriter[input.KeyboardInput]
}

fn (mut s PressKeys) run() ! {
	n := int(s.frames.get().count)
	for at, code in {
		press_right: input.KeyCode.arrow_right
		press_left:  input.KeyCode.arrow_left
	} {
		if n == at || n == at + 2 {
			s.keys.write(input.KeyboardInput{
				key_code: code
				state:    if n == at { .pressed } else { .released }
			})
		}
	}
}

// JustPressed is true in the frame `key` is pressed (Bevy's
// `input_just_pressed`; Volery's `input.input_just_pressed` does not compile
// from an example on the pinned compiler, so the condition is written here).
struct JustPressed {
	key input.KeyCode
mut:
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
}

fn (mut c JustPressed) run() !bool {
	return c.keys.get().just_pressed(c.key)
}

struct LeftConfig {
	_ ecs.With[LeftSprite]
mut:
	config &AnimationConfig
}

struct RightConfig {
	_ ecs.With[RightSprite]
mut:
	config &AnimationConfig
}

// TriggerLeft and TriggerRight are Bevy's `trigger_animation::<S>`: they run
// when their arrow key was just pressed and start a new frame timer.
struct TriggerLeft {
mut:
	q ecs.Query[LeftConfig]
}

fn (mut s TriggerLeft) run() ! {
	for mut item in s.q.iter_mut() {
		item.config.frame_timer = timer_from_fps(item.config.fps)
	}
}

struct TriggerRight {
mut:
	q ecs.Query[RightConfig]
}

fn (mut s TriggerRight) run() ! {
	for mut item in s.q.iter_mut() {
		item.config.frame_timer = timer_from_fps(item.config.fps)
	}
}

struct Animated {
	left ecs.Has[LeftSprite]
mut:
	config &AnimationConfig
	sprite &sprite.Sprite
}

struct ExecuteAnimations {
mut:
	t      ecs.Res[vtime.Time[vtime.Empty]]
	frames ecs.Res[app.FrameCount]
	q      ecs.Query[Animated]
	probe  ecs.ResMut[Probe]
}

// run steps every sprite from `first_sprite_index` to `last_sprite_index`.
fn (mut s ExecuteAnimations) run() ! {
	for mut a in s.q.iter_mut() {
		// How long the current frame has been displayed.
		a.config.frame_timer.tick(s.t.get().delta())
		if !a.config.frame_timer.just_finished() {
			continue
		}
		if mut atlas := a.sprite.texture_atlas {
			if atlas.index == a.config.last_sprite_index {
				// The last frame: back to the first one, and stop.
				atlas.index = a.config.first_sprite_index
			} else {
				// Not the last frame: show the next one and time it afresh.
				atlas.index++
				a.config.frame_timer = timer_from_fps(a.config.fps)
			}
			a.sprite.texture_atlas = atlas
			step := Step{int(s.frames.get().count), atlas.index}
			if a.left.value {
				s.probe.get_mut().left << step
			} else {
				s.probe.get_mut().right << step
			}
		}
	}
}

struct Setup {
mut:
	commands ecs.Commands
	images   ecs.ResMut[asset.Assets[image.Image]]
	layouts  ecs.ResMut[asset.Assets[image.TextureAtlasLayout]]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera2d{}).insert(render.Tonemapping.none)

	// A minimal UI explaining how to interact with the example
	s.commands.spawn(ui.Text{'Left Arrow: Animate Left Sprite\nRight Arrow: Animate Right Sprite'})
		.insert(ui.Node{
			position_type: .absolute
			top:           ui.px(12)
			left:          ui.px(12)
		})

	// The sheet has 7 frames in a row, each 24 x 24 pixels.
	w := frame_px * palette.len
	mut sheet := image.Image.new(u32(w), frame_px, .rgba8_unorm_srgb)
	for y in 0 .. frame_px {
		for x in 0 .. w {
			o := (y * w + x) * 4
			c := palette[x / frame_px]
			fx := x % frame_px
			border := fx < 2 || fx >= frame_px - 2 || y < 2 || y >= frame_px - 2
			for k in 0 .. 3 {
				sheet.data[o + k] = if border { c[k] / 2 } else { c[k] }
			}
			sheet.data[o + 3] = 255
		}
	}
	// Nearest filtering prevents blurry sprites. Bevy sets it for every image
	// with `ImagePlugin::default_nearest()`; Volery's `ImagePlugin.default_sampler`
	// is not read by the renderer yet, so the sheet carries its own sampler.
	sheet.sampler = image.ImageSampler{
		is_default: false
		descriptor: image.ImageSamplerDescriptor{
			mag_filter: .nearest
			min_filter: .nearest
		}
	}
	texture := s.images.get_mut().add(sheet)
	layout := s.layouts.get_mut().add(image.TextureAtlasLayout.from_grid([
		u32(frame_px),
		u32(frame_px),
	]!,
		u32(palette.len), 1, none, none))

	// The first (left-hand) sprite runs at 10 FPS
	config_1 := AnimationConfig.new(1, 6, 10)
	s.commands.spawn(sprite.Sprite{
		image:         texture
		texture_atlas: sprite.TextureAtlas{
			layout: layout
			index:  config_1.first_sprite_index
		}
	})
		.insert(transform.Transform{
			translation: math.Vec3{-70, 0, 0}
			scale:       math.Vec3{6, 6, 6}
		})
		.insert(LeftSprite{})
		.insert(config_1)

	// The second (right-hand) sprite runs at 20 FPS
	config_2 := AnimationConfig.new(1, 6, 20)
	s.commands.spawn(sprite.Sprite{
		image:         texture
		texture_atlas: sprite.TextureAtlas{
			layout: layout
			index:  config_2.first_sprite_index
		}
	})
		.insert(transform.Transform{
			translation: math.Vec3{70, 0, 0}
			scale:       math.Vec3{6, 6, 6}
		})
		.insert(RightSprite{})
		.insert(config_2)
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
	if n == capture_frame {
		for a in s.q.iter_mut() {
			atlas := a.sprite.texture_atlas or { return error('a sprite lost its atlas') }
			if a.left.value {
				s.probe.get_mut().shown_left = atlas.index
			} else {
				s.probe.get_mut().shown_right = atlas.index
			}
		}
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= last_frame {
		s.exit.write(app.AppExit.success())
	}
}

// sample returns the captured pixel at a world position (Camera2d at the
// origin; the capture may be larger than the window on a high-density display).
fn sample(img &image.Image, x f32, y f32) [4]u8 {
	px := u32(f32(img.width) / 2 + x * f32(img.width) / win_w)
	py := u32(f32(img.height) / 2 - y * f32(img.height) / win_h)
	return img.pixel_rgba8(px, py)
}

fn distance(a [4]u8, b [4]u8) int {
	mut d := 0
	for c in 0 .. 3 {
		d += if a[c] > b[c] { int(a[c] - b[c]) } else { int(b[c] - a[c]) }
	}
	return d
}

// check_run checks one play of the animation: frames 2 to 6 then back to 1,
// starting after app frame `after`, each step `every` or `every + 1` app
// frames after the one before (a timer ends on the first frame at or past
// its duration, and 1/60 s frames do not add up to it exactly).
fn check_run(name string, steps []Step, after int, every int) ! {
	if steps.len != 6 {
		return error('${name}: ${steps.len} steps in one play, want 6 (${steps})')
	}
	mut prev := after
	for k, st in steps {
		want := if k == 5 { 1 } else { k + 2 }
		if st.index != want {
			return error('${name}: step ${k} selected frame ${st.index}, want ${want}')
		}
		// The first step also waits for the key event to reach the systems.
		slack := if k == 0 { 3 } else { 1 }
		if st.frame < prev + every || st.frame > prev + every + slack {
			return error('${name}: step ${k} at app frame ${st.frame}, ${st.frame - prev} after the one before; want ${every} or ${every + 1}')
		}
		prev = st.frame
	}
}

fn check(p &Probe) ! {
	// Both timers start with the app, so each animation plays once at once;
	// then once more after its key.
	if p.left.len != 12 || p.right.len != 12 {
		return error('${p.left.len} left and ${p.right.len} right steps, want 12 each')
	}
	check_run('left sprite at the start', p.left[..6], 0, 6)!
	check_run('right sprite at the start', p.right[..6], 0, 3)!
	check_run('right sprite after the right arrow', p.right[6..], press_right, 3)!
	check_run('left sprite after the left arrow', p.left[6..], press_left, 6)!
	// The capture is taken while the left sprite is mid-animation.
	if p.shown_left < 2 || p.shown_right != 1 {
		return error('the capture has the left sprite on frame ${p.shown_left} and the right on ${p.shown_right}; want the left one animating and the right one at rest')
	}
	shot := image.decode(os.read_bytes(capture)!, .png, false)!
	for i, idx in [p.shown_left, p.shown_right] {
		x := f32(-70 + 140 * i)
		c := palette[idx]
		want := [c[0], c[1], c[2], 255]!
		got := sample(shot, x, 0)
		if distance(got, want) > 18 {
			return error('sprite ${i} shows ${got} at its centre, want frame ${idx} ${want}')
		}
		// The frame's 2-pixel border is half as bright and, with nearest
		// filtering, sharp: 12 px wide on screen, starting 72 px left of centre.
		dark := [c[0] / 2, c[1] / 2, c[2] / 2, 255]!
		for dx in [f32(-66), -61.5] {
			edge := sample(shot, x + dx, 0)
			if distance(edge, dark) > 18 {
				return error('sprite ${i} shows ${edge} on its border (${dx}), want ${dark}')
			}
		}
		inside := sample(shot, x - 58.5, 0)
		if distance(inside, want) > 18 {
			return error('sprite ${i} shows ${inside} just inside its border, want ${want}: is the sheet filtered?')
		}
	}
	// The help text is white on the background, in the top left corner.
	bg := sample(shot, 600, -340)
	mut lit := 0
	for y in 12 .. 70 {
		for x in 12 .. 400 {
			px := shot.pixel_rgba8(u32(x * int(shot.width) / win_w), u32(y * int(shot.height) / win_h))
			if distance(px, bg) > 200 {
				lit++
			}
		}
	}
	if lit < 300 {
		return error('the help text did not draw (${lit} bright pixels in the top left corner)')
	}
}
