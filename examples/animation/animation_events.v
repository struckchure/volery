// animation_events: a two-second looping clip with two events, "HELLO" at
// 0 s and "BYE" at 1 s; an observer of the event writes the message into a
// 2D text whose opacity then fades (Bevy's animation/animation_events).
// Bevy's `#[derive(AnimationEvent)]` is not needed: any struct is an
// event (`clip.add_event`). Bevy adds `Bloom` to the camera; Volery's bloom
// has no render plugin yet, so the text is drawn without it.
import volery
import volery.pkg.animation
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.css
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.sprite_render
import volery.pkg.text
import volery.pkg.time as vtime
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
	a.add_plugins(sprite_render.Text2dPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
		.add_plugins(animation.AnimationPlugin{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(AnimateTextOpacity{}))
	a.add_observer(ecs.observer(OnSetMessage{}))
	a.run()
}

struct MessageText {}

// SetMessage is the animation event.
struct SetMessage {
	value string
	tint  color.Color
}

struct MessageItem {
mut:
	text  ecs.Mut[sprite_render.Text2d]
	color ecs.Mut[text.TextColor]
	_     ecs.With[MessageText]
}

struct OnSetMessage {
mut:
	ev   ecs.On[SetMessage]
	text ecs.Single[MessageItem]
}

fn (mut o OnSetMessage) run() ! {
	mut item := o.text.get()
	msg := o.ev.event()
	mut t := item.text.get_mut()
	unsafe {
		*t = sprite_render.Text2d{msg.value}
	}
	item.color.get_mut().color = msg.tint
}

struct Setup {
mut:
	commands   ecs.Commands
	animations ecs.ResMut[asset.Assets[animation.AnimationClip]]
	graphs     ecs.ResMut[asset.Assets[animation.AnimationGraph]]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera2d{})
		.insert(camera.Camera{
			clear_color: camera.ClearColorConfig{
				kind:  .custom
				color: color.Color(css.black)
			}
		})
	s.commands.spawn(MessageText{})
		.insert(sprite_render.Text2d{})
		.insert(text.TextFont{
			font_size: text.FontSize.px(119)
		})
		.insert(text.TextColor{color.color_none})
	mut clip := animation.AnimationClip{}
	clip.set_duration(2.0)
	clip.add_event(0.0, SetMessage{
		value: 'HELLO'
		tint:  color.Color(css.alice_blue)
	})
	clip.add_event(1.0, SetMessage{
		value: 'BYE'
		tint:  color.Color(css.crimson)
	})
	graph, index := animation.animation_graph_from_clip(s.animations.get_mut().add(clip))
	mut player := animation.AnimationPlayer{}
	player.play(index).repeat()
	s.commands.spawn(animation.AnimationGraphHandle{s.graphs.get_mut().add(graph)})
		.insert(player)
}

struct TextColorItem {
mut:
	color ecs.Mut[text.TextColor]
}

struct AnimateTextOpacity {
	time ecs.Res[vtime.Time[vtime.Empty]]
mut:
	colors ecs.Query[TextColorItem]
}

fn (mut s AnimateTextOpacity) run() ! {
	dt := s.time.get().delta_secs()
	for mut item in s.colors.iter_mut() {
		mut c := item.color.get_mut()
		a := c.color.alpha()
		c.color.set_alpha(a - dt)
	}
}
