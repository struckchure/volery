// GPU timer (T14b): timestamp marks in slots, read back frames later.
// Metal: native_metal.m (frame marks between sokol's command buffers); GL:
// timer_gl.c; D3D11: timer_d3d11.c; otherwise timer_stub.c (no timer).
module sokol_gfx

fn C.volery_timer_create(slots int) voidptr
fn C.volery_timer_destroy(timer voidptr)
fn C.volery_timer_spans() int
fn C.volery_timer_frame_begin(timer voidptr, frame int)
fn C.volery_timer_frame_end(timer voidptr, frame int)
fn C.volery_timer_mark(timer voidptr, slot int, after voidptr, hold bool) bool
fn C.volery_timer_flush_held()
fn C.volery_timer_now(timer voidptr) u64
fn C.volery_timer_read(timer voidptr, slot int, frame int, ns &u64) int

// timer_create makes a timer with `slots` marks; nil without timestamp
// queries.
pub fn timer_create(slots int) voidptr {
	return C.volery_timer_create(slots)
}

// timer_destroy frees a timer from `timer_create`.
pub fn timer_destroy(timer voidptr) {
	C.volery_timer_destroy(timer)
}

// timer_spans reports whether marks may go anywhere in a frame (GL,
// D3D11), or only before the frame's first pass and after its commit (Metal).
pub fn timer_spans() bool {
	return C.volery_timer_spans() != 0
}

// timer_frame_begin and timer_frame_end bracket frame `frame`'s marks
// (D3D11's disjoint query; nothing elsewhere).
pub fn timer_frame_begin(timer voidptr, frame int) {
	C.volery_timer_frame_begin(timer, frame)
}

// timer_frame_end: see `timer_frame_begin`.
pub fn timer_frame_end(timer voidptr, frame int) {
	C.volery_timer_frame_end(timer, frame)
}

// timer_mark records a GPU timestamp into `slot`. On Metal `after` (a
// native texture or buffer the preceding work wrote, or nil) orders the
// mark after that work, and `hold` queues the mark now but submits it at
// `timer_flush`; other backends order and submit marks themselves.
pub fn timer_mark(timer voidptr, slot int, after voidptr, hold bool) bool {
	return C.volery_timer_mark(timer, slot, after, hold)
}

// timer_flush submits marks held by `timer_mark`.
pub fn timer_flush() {
	C.volery_timer_flush_held()
}

// TimerRead is the state of one mark.
pub enum TimerRead {
	failed  = -1
	pending = 0
	ready   = 1
}

// timer_read reads `slot` (marked during frame `frame`) in nanoseconds.
pub fn timer_read(timer voidptr, slot int, frame int) (TimerRead, u64) {
	mut ns := u64(0)
	r := C.volery_timer_read(timer, slot, frame, &ns)
	return unsafe { TimerRead(r) }, ns
}

// timer_now is the GPU clock now in `timer_read`'s nanoseconds, or 0 when
// the backend cannot read it outside a query (D3D11).
pub fn timer_now(timer voidptr) u64 {
	return C.volery_timer_now(timer)
}
