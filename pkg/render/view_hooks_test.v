module render

@[heap]
struct ViewPreparationTrace {
mut:
	count int
}

fn test_before_view_hooks_are_ordered_and_receive_actual_target_info() ! {
	mut ctx := RenderContext{}
	trace := &ViewPreparationTrace{}
	ctx.add_before_view_hook(fn [trace] (_ &ExtractedView, target &ViewTargetInfo, mut _ RenderContext) ! {
		mut observed := unsafe { trace }
		assert observed.count == 0
		assert target.width == 640 && target.height == 480
		assert target.format.sample_count == 4
		observed.count++
	})
	ctx.add_before_view_hook(fn [trace] (view &ExtractedView, target &ViewTargetInfo, mut _ RenderContext) ! {
		mut observed := unsafe { trace }
		assert observed.count == 1
		assert target.format == view.format
		assert view.viewport == [10, 20, 100, 200]!
		observed.count++
	})
	view := ExtractedView{
		viewport: [10, 20, 100, 200]!
		format:   ViewTargetFormat{ sample_count: 4 }
	}
	ctx.prepare_view(&view, 640, 480)!
	assert trace.count == 2
	assert ctx.view_hooks.len == 0 // Active-pass hooks are a different stage.
}

fn test_before_view_hook_errors_abort_preparation() {
	mut ctx := RenderContext{}
	ctx.add_before_view_hook(fn (_ &ExtractedView, _ &ViewTargetInfo, mut _ RenderContext) ! {
		return error('expected preparation failure')
	})
	if _ := ctx.prepare_view(&ExtractedView{}, 32, 32) {
		assert false, 'the main pass must not proceed after preparation fails'
	} else {
		assert err.msg() == 'expected preparation failure'
	}
}

fn test_batch_hooks_are_ordered_and_receive_resolved_color() ! {
	mut ctx := RenderContext{}
	trace := &ViewPreparationTrace{}
	ctx.add_view_batch_hook(fn [trace] (_ &ExtractedView, target &ViewTargetInfo, stage PostProcessStage, source Texture, mut _ RenderContext) !Texture {
		mut observed := unsafe { trace }
		assert observed.count == 0
		assert stage == .bloom
		assert target.width == 64 && target.height == 32
		assert source.descriptor.sample_count == 1
		observed.count++
		return source
	})
	ctx.add_view_batch_hook(fn [trace] (_ &ExtractedView, _ &ViewTargetInfo, _ PostProcessStage, source Texture, mut _ RenderContext) !Texture {
		mut observed := unsafe { trace }
		assert observed.count == 1
		observed.count++
		return source
	})
	src := Texture{
		descriptor: TextureDescriptor{
			width:  64
			height: 32
			format: .rgba16_float
		}
	}
	result := ctx.process_view_batch(&ExtractedView{}, 64, 32, .bloom, src, none)!
	assert result.descriptor == src.descriptor
	assert trace.count == 2
}

fn test_batch_hook_rejects_multisampled_or_mismatched_output() {
	mut ctx := RenderContext{}
	ctx.add_view_batch_hook(fn (_ &ExtractedView, _ &ViewTargetInfo, _ PostProcessStage, source Texture, mut _ RenderContext) !Texture {
		return Texture{
			...source
			descriptor: TextureDescriptor{
				...source.descriptor
				sample_count: 4
			}
		}
	})
	src := Texture{
		descriptor: TextureDescriptor{
			width:  64
			height: 32
			format: .rgba16_float
		}
	}
	if _ := ctx.process_view_batch(&ExtractedView{}, 64, 32, .bloom, src, none) {
		assert false
	} else {
		assert err.msg().contains('resolved color')
	}
}

fn test_background_and_overlay_order_is_independent_of_plugin_registration() {
	for background_first in [false, true] {
		mut ctx := RenderContext{}
		trace := &ViewPreparationTrace{}
		// Register an overlay before any scene renderer to expose order bugs.
		ctx.add_overlay_view_hook(fn [trace] (_ &ExtractedView, mut _ RenderContext) {
			mut observed := unsafe { trace }
			assert observed.count == 2
			observed.count++
		})
		background := fn [trace] (_ &ExtractedView, mut _ RenderContext) {
			mut observed := unsafe { trace }
			assert observed.count == 0
			observed.count++
		}
		if background_first {
			ctx.add_background_view_hook(background)
		}
		ctx.add_view_hook(fn [trace] (_ &ExtractedView, mut _ RenderContext) {
			mut observed := unsafe { trace }
			assert observed.count == 1
			observed.count++
		})
		if !background_first {
			ctx.add_background_view_hook(background)
		}
		ctx.draw_view_hooks(&ExtractedView{})
		assert trace.count == 3
	}
}

struct StageTrace {
mut:
	stages []PostProcessStage
}

// Bevy 0.20's Core3d order: TAA, motion blur, bloom, depth of field, the
// effect stack and auto exposure before tonemapping; FXAA/SMAA, then CAS.
fn test_stages_run_in_bevy_order() ! {
	mut ctx := RenderContext{}
	trace := &StageTrace{}
	ctx.add_view_batch_hook(fn [trace] (_ &ExtractedView, _ &ViewTargetInfo, stage PostProcessStage, source Texture, mut _ RenderContext) !Texture {
		mut t := unsafe { trace }
		t.stages << stage
		return source
	})
	src := Texture{
		descriptor: TextureDescriptor{
			width:  8
			height: 8
			format: .rgba16_float
		}
	}
	ctx.process_view_stages(&ExtractedView{}, 8, 8, pre_tonemapping_stages, src, none)!
	ctx.process_view_stages(&ExtractedView{}, 8, 8, post_tonemapping_stages, src, none)!
	assert trace.stages == [PostProcessStage.volumetric_fog, .early_post_process, .motion_blur,
		.bloom, .depth_of_field, .effect_stack, .auto_exposure, .after_tonemapping,
		.contrast_adaptive_sharpening, .debug_overlay]
}

// A view's depth is bindable when a query asks for it; multisampled depth
// only on devices that bind multisampled textures.
fn test_depth_texture_queries() {
	mut ctx := RenderContext{}
	single := ExtractedView{
		order:  1
		format: ViewTargetFormat{
			sample_count: 1
		}
	}
	multi := ExtractedView{
		order:  1
		format: ViewTargetFormat{
			sample_count: 4
		}
	}
	assert !ctx.view_depth_texture_binding(&single)
	ctx.add_view_depth_texture_query(fn (view &ExtractedView) bool {
		return view.order == 1
	})
	assert ctx.view_depth_texture_binding(&single)
	assert !ctx.view_depth_texture_binding(&ExtractedView{})
	assert !ctx.view_depth_texture_binding(&multi)
	ctx.capabilities = RenderCapabilities{
		features: .msaa_texture_bindings
	}
	assert ctx.view_depth_texture_binding(&multi)
}
