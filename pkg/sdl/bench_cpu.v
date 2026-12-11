module sdl

// The process's CPU counters for the bench mode. A frame's work time
// depends on the clock speed and the kind of core the system gives the
// process, which change from run to run; the instructions a frame executes
// do not. macOS reports both per process (`proc_pid_rusage`); elsewhere the
// counters are zero and the bench line leaves the fields out.

$if macos {
	#include <libproc.h>
	#include <unistd.h>
	#include <mach/mach_time.h>
}

@[typedef]
struct C.mach_timebase_info_data_t {
	numer u32
	denom u32
}

struct C.rusage_info_v6 {
	ri_user_time     u64
	ri_system_time   u64
	ri_instructions  u64
	ri_cycles        u64
	ri_pinstructions u64
	ri_pcycles       u64
}

fn C.proc_pid_rusage(pid int, flavor int, buffer voidptr) int
fn C.mach_timebase_info(info &C.mach_timebase_info_data_t) int
fn C.getpid() int

// BenchCpu is the process's CPU use so far, all threads.
struct BenchCpu {
	ok bool
	// cpu_ns is user plus system time.
	cpu_ns       u64
	instructions u64
	cycles       u64
	// p_cycles are the cycles spent on performance cores.
	p_cycles u64
}

// bench_cpu_now reads the counters; `ok` is false where there are none.
fn bench_cpu_now() BenchCpu {
	$if macos {
		info := C.rusage_info_v6{}
		// 6 is RUSAGE_INFO_V6 (macOS 13).
		if C.proc_pid_rusage(C.getpid(), 6, voidptr(&info)) != 0 {
			return BenchCpu{}
		}
		tb := C.mach_timebase_info_data_t{}
		C.mach_timebase_info(&tb)
		ticks := info.ri_user_time + info.ri_system_time
		return BenchCpu{
			ok:           true
			cpu_ns:       if tb.denom > 0 { ticks * tb.numer / tb.denom } else { ticks }
			instructions: info.ri_instructions
			cycles:       info.ri_cycles
			p_cycles:     info.ri_pcycles
		}
	} $else {
		return BenchCpu{}
	}
}

// bench_cpu_fields describes the CPU use between two readings over
// `frames` frames as `key=value` fields: CPU time per frame in
// milliseconds (all threads, so it can exceed the frame's work time),
// millions of instructions and of cycles per frame, the mean clock in GHz
// while running, and the share of cycles on performance cores. Empty
// without counters.
fn bench_cpu_fields(a BenchCpu, b BenchCpu, frames u64) string {
	if !a.ok || !b.ok || frames == 0 {
		return ''
	}
	cpu_ns := f64(b.cpu_ns - a.cpu_ns)
	cycles := f64(b.cycles - a.cycles)
	instr := f64(b.instructions - a.instructions)
	n := f64(frames)
	ghz := if cpu_ns > 0 { cycles / cpu_ns } else { 0.0 }
	p := if cycles > 0 { f64(b.p_cycles - a.p_cycles) / cycles } else { 0.0 }
	return ' cpu_ms=${cpu_ns / 1e6 / n:.3f} minstr=${instr / 1e6 / n:.3f} mcycles=${cycles / 1e6 / n:.3f} ghz=${ghz:.2f} pcore=${p:.2f}'
}
