module ecs

// The marker interfaces declare only a never-called marker method (see
// QueryTerm). A missing marker would not fail to compile: the type would be
// classified as something else. These tests pin every engine implementer.

struct MarkerComp {
	v int
}

struct MarkerQuery {
	c &MarkerComp
}

struct MarkerFilters {
	a With[MarkerComp]
}

struct MarkerMessage {}

struct MarkerBuffer {}

fn (mut b MarkerBuffer) apply(mut w World) {}

fn is_system_param[T]() bool {
	$if T is SystemParam {
		return true
	}
	return false
}

fn is_query_term[T]() bool {
	$if T is QueryTerm {
		return true
	}
	return false
}

fn is_lifecycle_event[T]() bool {
	$if T is LifecycleEvent {
		return true
	}
	return false
}

fn is_observer_param[T]() bool {
	$if T is ObserverParam {
		return true
	}
	return false
}

fn is_pipe_input[T]() bool {
	$if T is PipeInput {
		return true
	}
	return false
}

fn test_system_params_are_marked() {
	assert is_system_param[Query[MarkerQuery]]()
	assert is_system_param[Single[MarkerQuery]]()
	assert is_system_param[Populated[MarkerQuery]]()
	assert is_system_param[Res[MarkerComp]]()
	assert is_system_param[ResMut[MarkerComp]]()
	assert is_system_param[WorldAccess]()
	assert is_system_param[WorldId]()
	assert is_system_param[MessageReader[MarkerMessage]]()
	assert is_system_param[PopulatedMessageReader[MarkerMessage]]()
	assert is_system_param[MessageWriter[MarkerMessage]]()
	assert is_system_param[MessageMutator[MarkerMessage]]()
	assert is_system_param[RemovedComponents[MarkerComp]]()
	assert is_system_param[Deferred[MarkerBuffer]]()
	assert is_system_param[Commands]()
	assert is_system_param[MainThread]()
	assert !is_system_param[MarkerComp]()
}

fn test_query_terms_are_marked() {
	assert is_query_term[With[MarkerComp]]()
	assert is_query_term[Without[MarkerComp]]()
	assert is_query_term[Added[MarkerComp]]()
	assert is_query_term[Changed[MarkerComp]]()
	assert is_query_term[Or[MarkerFilters]]()
	assert is_query_term[Has[MarkerComp]]()
	assert is_query_term[Allow[MarkerComp]]()
	assert is_query_term[Ref[MarkerComp]]()
	assert is_query_term[Mut[MarkerComp]]()
	assert !is_query_term[MarkerComp]()
}

fn test_observer_markers() {
	assert is_lifecycle_event[Add[MarkerComp]]()
	assert is_lifecycle_event[Insert[MarkerComp]]()
	assert is_lifecycle_event[Discard[MarkerComp]]()
	assert is_lifecycle_event[Remove[MarkerComp]]()
	assert is_lifecycle_event[Despawn[MarkerComp]]()
	assert !is_lifecycle_event[MarkerMessage]()
	assert is_observer_param[On[MarkerMessage]]()
	assert !is_observer_param[MarkerMessage]()
	assert is_pipe_input[In[int]]()
	assert !is_pipe_input[MarkerMessage]()
}
