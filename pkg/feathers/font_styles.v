module feathers

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.text

// Inheritable font styles, ported from Bevy 0.20
// `bevy_feathers/src/font_styles.rs`.
//
// Differences from Bevy: Bevy's `InheritableFont.font` is a `Handle<Font>`
// that its scene template loads from a path; here `font` is the asset path
// itself and `OnChangedFont` loads it (an empty path is the default font).
// The scene templates' other loads (a `TextFont` or `ImageNode` from a path)
// are the queued commands `insert_text_font` and `insert_image_node`.

// InheritableFont loads a font and propagates it to the `ThemedText`
// descendants (Bevy's `InheritableFont`).
pub struct InheritableFont {
pub:
	font      string // asset path, such as `fonts_regular`
	font_size text.FontSize
	weight    text.FontWeight
}

// required adds `ThemedText` and `PropagateOver[TextFont]`.
pub fn (f InheritableFont) required() []ecs.Required {
	return [ecs.require(ThemedText{}), ecs.require(app.PropagateOver[text.TextFont]{})]
}

// load_font returns the font at `path`, or the default font when the path
// is empty or there is no asset server (headless tests).
fn load_font(server ?&asset.AssetServer, path string) text.FontSource {
	if path != '' {
		if s := server {
			return text.font(s.load[text.Font](path))
		}
	}
	return text.FontSource(text.default_font_handle())
}

// world_asset_server returns the world's asset server, if any.
fn world_asset_server(w &ecs.World) ?&asset.AssetServer {
	s := w.get_resource[asset.AssetServer]() or { return none }
	return unsafe { &asset.AssetServer(s) }
}

struct InheritableFontItem {
	font &InheritableFont
}

// OnChangedFont propagates a newly inserted `InheritableFont` (Bevy's
// `on_changed_font`).
struct OnChangedFont {
	server ecs.Res[asset.AssetServer] @[optional]
mut:
	ev         ecs.On[ecs.Insert[InheritableFont]]
	font_style ecs.Query[InheritableFontItem]
	commands   ecs.Commands
}

fn (mut o OnChangedFont) run() ! {
	e := o.ev.entity()
	it := o.font_style.get(e) or { return }
	o.commands.entity(e).insert(app.Propagate[text.TextFont]{text.TextFont{
		font:      load_font(o.server.opt(), it.font.font)
		font_size: it.font.font_size
		weight:    it.font.weight
	}})
}

// insert_text_font queues inserting a `TextFont` loaded from `path` (Bevy's
// `TextFont { font: FontSourceTemplate::Handle(path), .. }`).
pub fn insert_text_font(ec ecs.EntityCommands, path string, size text.FontSize, weight text.FontWeight) ecs.EntityCommands {
	return ec.queue_command(InsertTextFont{path, size, weight})
}

struct InsertTextFont {
	path   string
	size   text.FontSize
	weight text.FontWeight
}

fn (c InsertTextFont) apply(e ecs.Entity, mut w ecs.World) ! {
	w.insert(e, text.TextFont{
		font:      load_font(world_asset_server(w), c.path)
		font_size: c.size
		weight:    c.weight
	})!
}

// load_image returns the image at `path` (a default handle without an
// asset server).
fn load_image(server ?&asset.AssetServer, path string) asset.Handle[image.Image] {
	if s := server {
		return s.load[image.Image](path)
	}
	return asset.Handle[image.Image]{}
}
