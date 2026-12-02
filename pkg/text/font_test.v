module text

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs

// Ported from bevy_text font.rs tests.

fn text_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(TextPlugin{})
	return a
}

fn fonts_of(mut a app.App) asset.Assets[Font] {
	return asset.Assets[Font]{
		store: a.world().resource[asset.Assets[Font]]().store
	}
}

fn changed_tick(a &app.App, e ecs.Entity) u32 {
	w := a.world()
	id := w.component_id[TextFont]() or { panic('no TextFont') }
	return w.ticks_by_id(e, id) or { panic('no ticks') }.changed
}

fn test_font_asset_registration_and_cleanup() {
	mut a := text_app()
	mut fonts := fonts_of(mut a)
	h := fonts.add(Font.from_bytes(default_font_data))
	fonts.pin(h.id)!
	a.update()
	alias := fonts.get(h.id)?.alias
	assert alias == 'asset_id:${font_asset_key(h.id)}'
	cx := a.world().resource[FontCx]()
	assert cx.family_id('Fira Mono') != none
	assert cx.family_id(alias) != none
	fonts.unpin(h.id)!
	fonts.remove(h.id)?
	a.update()
	cx2 := a.world().resource[FontCx]()
	assert cx2.family_id(alias) == none
	// The default font survives the rebuild.
	assert cx2.family_id('Fira Mono') != none
	assert cx2.family_id('asset_id:${default_font_uuid}') != none
}

fn test_text_font_is_set_changed_when_its_font_asset_is_inserted() {
	mut a := text_app()
	mut fonts := fonts_of(mut a)
	h := fonts.reserve()
	mut w := a.world_mut()
	e := w.spawn(TextFont.from_source(font(h)))
	setup := changed_tick(a, e)
	a.update()
	assert changed_tick(a, e) == setup
	fonts.insert(h.id, Font.from_bytes(default_font_data))
	a.update()
	assert changed_tick(a, e) != setup
}

fn test_textfonts_are_not_set_changed_when_a_font_asset_is_inserted_for_other_textfonts() {
	mut a := text_app()
	mut fonts := fonts_of(mut a)
	h1 := fonts.reserve()
	h2 := fonts.reserve()
	mut w := a.world_mut()
	e1 := w.spawn(TextFont.from_source(font(h1)))
	e2 := w.spawn(TextFont.from_source(font(h2)))
	setup1 := changed_tick(a, e1)
	setup2 := changed_tick(a, e2)
	a.update()
	u1 := changed_tick(a, e1)
	u2 := changed_tick(a, e2)
	assert setup1 == u1
	assert setup2 == u2
	fonts.insert(h1.id, Font.from_bytes(default_font_data))
	a.update()
	v1 := changed_tick(a, e1)
	assert v1 != u1
	assert changed_tick(a, e2) == u2
	fonts.insert(h2.id, Font.from_bytes(default_font_data))
	a.update()
	assert changed_tick(a, e1) == v1
	assert changed_tick(a, e2) != u2
}

fn test_default_handle_resolves_to_the_default_font() {
	mut a := text_app()
	a.update()
	fonts := fonts_of(mut a)
	names := font(asset.Handle[Font]{}).resolve_font_family(&fonts)!
	assert names == [FamilyName('asset_id:${default_font_uuid}')]
	assert TextFont{}.font.resolve_font_family(&fonts)! == names
}

fn test_generic_families_map_and_survive_a_rebuild() {
	mut a := text_app()
	mut fonts := fonts_of(mut a)
	h := fonts.add(Font.from_bytes(default_font_data))
	fonts.pin(h.id)!
	a.update()
	mut cx := a.world_mut().resource_mut[FontCx]()
	mut c := cx.bypass()
	c.set_monospace_family('Fira Mono')!
	c.set_serif_family('No Such Family') or {
		assert (err as TextError).kind == .no_such_font_family
	}
	assert c.get_family(generic_family(.monospace))? == 'Fira Mono'
	fonts.unpin(h.id)!
	fonts.remove(h.id)?
	a.update()
	assert a.world().resource[FontCx]().get_family(generic_family(.monospace))? == 'Fira Mono'
}

fn test_faces_are_matched_and_read() {
	mut cx := FontCx{}
	ids := cx.register_fonts(default_font_data)
	assert ids.len == 1
	f := cx.match_face(ids[0], font_weight_bold, font_width_normal, .italic)?
	assert f.family == 'Fira Mono'
	assert f.units_per_em == 1000
	assert f.glyph_index(`H`) == 43
	assert f.glyph_index(`ا`) == 0
	assert f.ascent > 0 && f.descent < 0
	// Registering the same bytes under an alias shares the opened face.
	alias := cx.register_fonts(default_font_data, family_name: 'alias')
	assert alias != ids
	assert cx.family_faces(alias[0])[0].id == f.id
	assert cx.faces().len == 1
}

fn test_loader_rejects_non_fonts() {
	assert is_font_file(default_font_data)
	assert !is_font_file('not a font file'.bytes())
}

fn test_text_font_handles_keep_their_fonts_loaded() {
	mut a := text_app()
	mut fonts := fonts_of(mut a)
	h1 := fonts.add(Font.from_bytes(default_font_data))
	h2 := fonts.add(Font.from_bytes(default_font_data))
	unused := fonts.add(Font.from_bytes(default_font_data))
	mut w := a.world_mut()
	w.spawn(TextFont.from_source(font_list([family('x'), font(h1), font(h2)])))
	a.update()
	a.update()
	a.update()
	assert fonts.contains(h1.id)
	assert fonts.contains(h2.id)
	assert !fonts.contains(unused.id)
}
