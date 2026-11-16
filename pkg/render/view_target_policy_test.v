module render

import volery.pkg.camera
import volery.pkg.color

fn test_view_target_compatibility_includes_every_postprocessing_policy() {
	base := ExtractedView{
		viewport: [0, 0, 640, 480]!
	}
	assert compatible_view_targets(&base, &base)
	assert !compatible_view_targets(&base, &ExtractedView{
		...base
		tonemapping: .reinhard
	})
	assert !compatible_view_targets(&base, &ExtractedView{
		...base
		deband: true
	})
	assert !compatible_view_targets(&base, &ExtractedView{
		...base
		grading: ColorGrading{
			global: ColorGradingGlobal{ exposure: 1 }
		}
	})
	assert !compatible_view_targets(&base, &ExtractedView{
		...base
		output: camera.CameraOutputMode{ skip: true }
	})
	assert !compatible_view_targets(&base, &ExtractedView{
		...base
		viewport: [320, 0, 320, 480]!
	})
	assert !compatible_view_targets(&base, &ExtractedView{
		...base
		format: ViewTargetFormat{ sample_count: 4 }
	})
}

fn test_post_hooks_never_inherit_another_cameras_policy() {
	first := ExtractedView{
		viewport: [0, 0, 640, 480]!
	}
	mut ctx := RenderContext{}
	assert ctx.can_share_view_target(&first, &first)
	ctx.add_view_batch_hook(fn (_ &ExtractedView, _ &ViewTargetInfo, _ PostProcessStage, source Texture, mut _ RenderContext) !Texture {
		return source
	})
	assert !ctx.can_share_view_target(&first, &first)
}

fn test_loaded_scene_is_not_a_tonemapped_output() {
	scene := Texture{
		descriptor: TextureDescriptor{ label: 'linear scene', width: 1, height: 1 }
	}
	display := Texture{
		descriptor: TextureDescriptor{ label: 'display output', width: 1, height: 1 }
	}
	target := ViewTextures{
		color:     scene
		depth:     scene
		processed: display
	}
	assert target.sampled().descriptor.label == 'display output'
	assert target.scene_color().descriptor.label == 'linear scene'
}

fn test_output_clear_policy_resolves_linear_color_independently_of_scene_clear() {
	default_color := [f32(0.1), 0.2, 0.3, 1]!
	assert output_clear_color(camera.ClearColorConfig{ kind: .none }, default_color) == none
	actual := output_clear_color(camera.ClearColorConfig{}, default_color) or { panic('default clear') }
	assert actual == default_color
	custom := output_clear_color(camera.clear_custom(color.srgb(0.5, 0.5, 0.5)),
		default_color) or { panic('custom clear') }
	assert custom[0] > 0.21 && custom[0] < 0.22
}
