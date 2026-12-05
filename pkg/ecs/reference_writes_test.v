module ecs

@[heap]
struct ClaimProbeCounts {
mut:
	claims   int
	releases int
}

struct ClaimProbe {
	counts &ClaimProbeCounts
}

// component_reference marks `ClaimProbe` as ComponentReference; it is never called.
fn (_ ClaimProbe) component_reference() {}

fn (probe ClaimProbe) component_claim(mut world DeferredWorld) ?ComponentClaim {
	_ = world
	mut counts := probe.counts
	counts.claims++
	return ComponentClaim{
		release_fn: fn (data voidptr) {
			mut c := unsafe { &ClaimProbeCounts(data) }
			c.releases++
		}
		data:       counts
	}
}

struct ClaimProbeComponent {
	probe ClaimProbe
}

fn test_bulk_clear_discards_dirty_identities_before_entity_reuse() {
	mut world := World.new()
	counts := &ClaimProbeCounts{}
	first := world.spawn(ClaimProbeComponent{ probe: ClaimProbe{counts} })
	mut access := world.get_mut[ClaimProbeComponent](first)?
	access.get_mut()
	world.clear_entities()
	world.init_resource[DefaultQueryFilters]()
	second := world.spawn(ClaimProbeComponent{ probe: ClaimProbe{counts} })
	assert first.to_bits() == second.to_bits()
	assert counts.claims == 2
	assert counts.releases == 1
	world.flush_component_references()
	assert counts.claims == 2
	assert counts.releases == 1
}
