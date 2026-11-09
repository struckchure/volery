module sokol_gfx

fn test_setup_and_shutdown_on_dummy_backend() {
	assert !is_valid()
	desc := default_desc()
	setup(&desc)
	assert is_valid()
	assert query_backend() == u32(C.SG_BACKEND_DUMMY)
	shutdown()
	assert !is_valid()
}
