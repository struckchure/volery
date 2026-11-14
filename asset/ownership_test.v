module asset

struct Text {
	text string
}

fn test_explicit_owners_and_aliases() {
	mut a := Assets.new[Text]()
	h := a.add(Text{ text: 'owned' })
	copy := h
	assert a.reference_count(copy.id) == 0
	first := a.retain(h)!
	alias := first
	second := first.retain()!
	assert a.reference_count(h.id) == 2
	first.release()!
	alias.release()!
	assert a.reference_count(h.id) == 1
	if _ := first.retain() {
		assert false, 'released owners cannot be retained'
	}
	second.release()!
	assert a.reference_count(h.id) == 0
	// Standalone stores have no App tracking boundary.
	assert a.contains(h.id)
}

fn test_pins_balance_and_missing_assets() {
	mut a := Assets.new[Text]()
	h := a.add(Text{})
	a.pin(h.id)!
	a.pin(h.id)!
	assert a.reference_count(h.id) == 2
	a.unpin(h.id)!
	a.unpin(h.id)!
	if _ := a.unpin(h.id) {
		assert false, 'unbalanced unpin must fail'
	}
	a.remove(h.id)?
	if _ := a.retain(h) {
		assert false, 'cannot retain a missing asset'
	}
	if _ := a.pin(h.id) {
		assert false, 'cannot pin a missing asset'
	}
}

fn test_removal_invalidates_claims_without_touching_recycled_index() {
	mut a := Assets.new[Text]()
	old := a.add(Text{})
	owner := a.retain(old)!
	a.remove(old.id)?
	fresh := a.add(Text{})
	assert fresh.id.index.index == old.id.index.index
	fresh_owner := a.retain(fresh)!
	assert a.reference_count(old.id) == 0
	owner.release()!
	a.unpin(old.id)!
	assert a.reference_count(fresh.id) == 1
	fresh_owner.release()!
}

fn test_uuid_replacement_preserves_claims_but_removal_invalidates_them() {
	mut a := Assets.new[Text]()
	h := handle_from_uuid[Text]('sprite-material')
	a.insert(h.id, Text{ text: 'first' })
	old := a.retain(h)!
	a.insert(h.id, Text{ text: 'replacement' })
	assert a.reference_count(h.id) == 1
	a.remove(h.id)?
	a.insert(h.id, Text{ text: 'new lifetime' })
	new_owner := a.retain(h)!
	if _ := old.retain() {
		assert false, 'old UUID owners must not retain a new lifetime'
	}
	old.release()!
	assert a.reference_count(h.id) == 1
	new_owner.release()!
	assert a.reference_count(h.id) == 0
}

fn test_default_owner_is_safe_to_release() {
	owner := StrongHandle[Text]{}
	owner.release()!
	if _ := owner.retain() {
		assert false, 'default owners do not own an asset'
	}
}
