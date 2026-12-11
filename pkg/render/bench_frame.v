@[has_globals]
module render

import volery.pkg.ecs
import volery.pkg.log as vlog
import volery.internal.sokol_gfx as sg

// The render side of the bench mode's per-stage line (`VOLERY_BENCH_STAGES`,
// see `volery.log`'s bench_spans.v): the two GPU figures a CPU clock around
// the render stages cannot give.
//
// `frame_wait`: sokol's Metal backend lets two frames be in flight and
// blocks in a frame's first pass (or first upload) until the older one has
// finished on the GPU. Left alone, that wait lands inside whichever system
// opens the first pass. `BenchFrameWait` does the wait first, at the start
// of the render schedule, and times it.
//
// `gpu`: the time from the GPU starting each frame's command buffer to
// finishing it. That is the frame's GPU work when frames are not held back;
// in a run the display paces it also holds the time a frame waits its turn
// (5-8 ms at 120 Hz for a scene whose work is under 1 ms).

// BenchFrameWait runs first in the render schedule in bench mode only.
struct BenchFrameWait {
	ctx voidptr
mut:
	main ecs.MainThread
}

fn (mut s BenchFrameWait) run() ! {
	ctx := unsafe { &RenderContext(s.ctx) }
	if !ctx.device.ready || !ctx.device.is_metal() {
		return
	}
	span := vlog.bench_span('frame_wait')
	sg.metal_bench_frame_wait()
	span.end()
}

// is_metal reports whether the device runs sokol's Metal backend.
fn (d &RenderDevice) is_metal() bool {
	return d.backend in [.metal_macos, .metal_ios, .metal_simulator]
}

struct BenchGpuSeen {
mut:
	ns u64
}

__global bench_gpu_seen = BenchGpuSeen{}

// bench_track_gpu asks for the GPU time of the frame about to be committed
// and adds the time of the frames that completed since the last call to
// the `gpu` total. Completion is asynchronous, so a frame's time arrives a
// frame or two late; over a measured span the mean is right.
fn bench_track_gpu() {
	sg.metal_bench_track_gpu()
	ns, _ := sg.metal_bench_gpu()
	if ns > bench_gpu_seen.ns {
		vlog.bench_add('gpu', ns - bench_gpu_seen.ns)
	}
	bench_gpu_seen.ns = ns
}
