module asset

struct RevisionAsset {
mut:
	value int
}

fn test_revisions_follow_insert_and_mutable_access() {
	mut assets := Assets.new[RevisionAsset]()
	first := assets.add(RevisionAsset{})
	assert assets.revision(first.id)? == 1
	assets.get(first.id)?
	assert assets.revision(first.id)? == 1
	assets.insert(first.id, RevisionAsset{ value: 2 })
	assert assets.revision(first.id)? == 2
	assets.get_mut(first.id)?
	assert assets.revision(first.id)? == 3
	assets.get_mut_untracked(first.id)?
	assert assets.revision(first.id)? == 4
	assets.remove(first.id)?
	assert assets.revision(first.id) == none
	second := assets.add(RevisionAsset{})
	assert second.id != first.id
	assert assets.revision(second.id)? > 4
}

fn test_uuid_revisions_survive_removal_and_stores_have_distinct_keys() {
	mut assets := Assets.new[RevisionAsset]()
	handle := handle_from_uuid[RevisionAsset]('revision')
	assets.insert(handle.id, RevisionAsset{})
	assert assets.revision(handle.id)? == 1
	assets.insert(handle.id, RevisionAsset{})
	assert assets.revision(handle.id)? == 2
	assets.get_mut_untracked(handle.id)?
	assert assets.revision(handle.id)? == 3
	assets.remove(handle.id)?
	assets.insert(handle.id, RevisionAsset{})
	assert assets.revision(handle.id)? == 4
	other := Assets.new[RevisionAsset]()
	assert assets.cache_key(handle.id) != other.cache_key(handle.id)
}
