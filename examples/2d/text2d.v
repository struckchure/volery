// text2d (Bevy's `examples/2d/text2d.rs`): text rendering with moving,
// rotating and scaling text, wrapping in boxes, font smoothing off and the
// four corner anchors.
import math as stdmath
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.css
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
import volery.pkg.window

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
	// Keep generic plugin chains short on the pinned compiler.
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(sprite_render.Text2dPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(AnimateTranslation{}))
		.add_systems(app.update, ecs.system(AnimateRotation{}))
		.add_systems(app.update, ecs.system(AnimateScale{}))
		.run()
}

struct Translating {}

struct Rotating {}

struct Scaling {}

struct Setup {
mut:
	commands ecs.Commands
	server   ecs.Res[asset.AssetServer]
}

fn (mut s Setup) run() ! {
	font := s.server.get().load[text.Font]('fonts/FiraSans-Bold.ttf')
	text_font := text.TextFont{
		font:      text.font(font)
		font_size: text.FontSize.px(50)
	}
	justification := text.Justify.center
	s.commands.spawn(camera.Camera2d{})
	half_black := color.color_black.with_alpha(0.5)
	// Demonstrate changing translation
	s.commands.spawn(sprite_render.Text2d{' translation '})
		.insert(text_font)
		.insert(text.TextLayout.justify(justification))
		.insert(text.TextBackgroundColor{half_black})
		.insert(sprite_render.Text2dShadow{})
		.insert(Translating{})
	// Demonstrate changing rotation
	s.commands.spawn(sprite_render.Text2d{' rotation '})
		.insert(text_font)
		.insert(text.TextLayout.justify(justification))
		.insert(text.TextBackgroundColor{half_black})
		.insert(sprite_render.Text2dShadow{})
		.insert(Rotating{})
	// Demonstrate changing scale
	s.commands.spawn(sprite_render.Text2d{' scale '})
		.insert(text_font)
		.insert(text.TextLayout.justify(justification))
		.insert(transform.Transform{ translation: math.Vec3{400, 0, 0} })
		.insert(text.TextBackgroundColor{half_black})
		.insert(sprite_render.Text2dShadow{})
		.insert(Scaling{})
	// Demonstrate text wrapping
	smaller := text.TextFont{
		font:      text.font(font)
		font_size: text.FontSize.px(35)
	}
	box_size := math.Vec2{300, 200}
	box_color := color.srgb(0.25, 0.25, 0.55)
	shadow_color := box_color.darker(0.05)
	for i, wrap in [
		['this text wraps in the box\n(Unicode linebreaks)', 'word'],
		['this text wraps in the box\n(AnyCharacter linebreaks)', 'any'],
	] {
		box := s.commands.spawn(sprite.Sprite{
			color:       box_color
			custom_size: box_size
		})
			.insert(transform.Transform{ translation: math.Vec3{f32(i) * 320, -250, 0} })
			.id()
		t := s.commands.spawn(sprite_render.Text2d{wrap[0]})
			.insert(smaller)
			.insert(text.TextLayout{
				justify:   .left
				linebreak: if wrap[1] == 'word' { .word_boundary } else { .any_character }
			})
			.insert(text.TextBounds.from_size(box_size))
			.insert(transform.Transform{ translation: math.Vec3{0, 0, 1} })
			.insert(sprite_render.Text2dShadow{ color: shadow_color })
			.insert(ecs.ChildOf{ parent: box })
		if wrap[1] == 'word' {
			t.insert(text.Underline{})
		}
	}
	// Demonstrate font smoothing off
	s.commands.spawn(sprite_render.Text2d{'This text has\nFontSmoothing::None\nAnd Justify::Center'})
		.insert(smaller.with_font_smoothing(.none))
		.insert(text.TextLayout.justify(.center))
		.insert(transform.Transform{ translation: math.Vec3{-400, -250, 0} })
		.insert(sprite_render.Text2dShadow{})
	marker := s.commands.spawn(sprite.Sprite{
		color:       css.light_cyan
		custom_size: math.Vec2{10, 10}
	})
		.insert(transform.Transform{ translation: math.Vec3{0, 250, 0} })
		.id()
	for corner in anchor_corners() {
		parent := s.commands.spawn(sprite_render.Text2d{' Anchor'})
			.insert(smaller)
			.insert(corner.anchor)
			.insert(text.TextBackgroundColor{color.color_white.darker(0.8)})
			.insert(transform.Transform{ translation: math.Vec3{0, 0, -1} })
			.insert(ecs.ChildOf{ parent: marker })
			.id()
		s.commands.spawn(text.TextSpan{'::'})
			.insert(smaller)
			.insert(text.TextColor{css.light_grey})
			.insert(text.TextBackgroundColor{css.dark_blue})
			.insert(ecs.ChildOf{ parent: parent })
		s.commands.spawn(text.TextSpan{'${corner.name} '})
			.insert(smaller)
			.insert(text.TextColor{corner.color})
			.insert(text.TextBackgroundColor{corner.color.darker(0.3)})
			.insert(ecs.ChildOf{ parent: parent })
	}
}

struct Corner {
	anchor sprite.Anchor
	color  color.Color
	name   string
}

fn anchor_corners() []Corner {
	return [
		Corner{sprite.anchor_top_left, css.light_salmon, 'TOP_LEFT'},
		Corner{sprite.anchor_top_right, css.light_green, 'TOP_RIGHT'},
		Corner{sprite.anchor_bottom_right, css.light_blue, 'BOTTOM_RIGHT'},
		Corner{sprite.anchor_bottom_left, css.light_yellow, 'BOTTOM_LEFT'},
	]
}

struct TranslatingItem {
	tr ecs.Mut[transform.Transform]
	_  ecs.With[Translating]
}

struct AnimateTranslation {
	clock ecs.Res[vtime.Time[vtime.Empty]]
mut:
	q ecs.Query[TranslatingItem]
}

fn (mut s AnimateTranslation) run() ! {
	t := s.clock.get().elapsed_secs()
	for mut item in s.q.iter_mut() {
		mut tr := item.tr.get_mut()
		tr.translation.x = 100 * f32(stdmath.sin(t)) - 400
		tr.translation.y = 100 * f32(stdmath.cos(t))
	}
}

struct RotatingItem {
	tr ecs.Mut[transform.Transform]
	_  ecs.With[Rotating]
}

struct AnimateRotation {
	clock ecs.Res[vtime.Time[vtime.Empty]]
mut:
	q ecs.Query[RotatingItem]
}

fn (mut s AnimateRotation) run() ! {
	t := s.clock.get().elapsed_secs()
	for mut item in s.q.iter_mut() {
		mut tr := item.tr.get_mut()
		tr.rotation = math.quat_from_rotation_z(f32(stdmath.cos(t)))
	}
}

struct ScalingItem {
	tr ecs.Mut[transform.Transform]
	_  ecs.With[Scaling]
}

struct AnimateScale {
	clock ecs.Res[vtime.Time[vtime.Empty]]
mut:
	q ecs.Query[ScalingItem]
}

// Consider changing font-size instead of scaling the transform. Scaling a
// Text2d scales the rendered quad, which looks pixellated.
fn (mut s AnimateScale) run() ! {
	t := s.clock.get().elapsed_secs()
	for mut item in s.q.iter_mut() {
		mut tr := item.tr.get_mut()
		scale := (f32(stdmath.sin(t)) + 1.1) * 2
		tr.scale.x = scale
		tr.scale.y = scale
	}
}
