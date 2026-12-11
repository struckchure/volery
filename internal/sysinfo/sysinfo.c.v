// volery.internal.sysinfo: the operating-system queries behind
// `diagnostic.SystemInformationDiagnosticsPlugin` and `SystemInfo` (Bevy
// uses the `sysinfo` crate): system and process CPU time, OS version, CPU
// brand and physical cores, through volery_sysinfo.c
// (macOS: mach `host_statistics`, `getrusage`, `sysctlbyname`; Windows:
// `GetSystemTimes`, `GetProcessTimes`, the registry; Linux: `/proc`).
// Memory comes from vlib's `runtime`. Only `diagnostic` may import this
// module (docs/modules.md allowlist).
module sysinfo

import os
import runtime
import time

#flag -I @DIR
#flag @DIR/volery_sysinfo.o
#flag windows -ladvapi32
#include "volery_sysinfo.h"

fn C.volery_sysinfo_cpu_ticks(busy &u64, total &u64) int
fn C.volery_sysinfo_process_cpu_ns(ns &u64) int
fn C.volery_sysinfo_text(what int, buf &char, len uint) int
fn C.volery_sysinfo_physical_cores(cores &int) int

// CpuTimes is the system's busy and total CPU time since boot, in the OS's
// units; usage is `Δbusy / Δtotal`.
pub struct CpuTimes {
pub:
	busy  u64
	total u64
}

// cpu_times returns the system's CPU times.
pub fn cpu_times() !CpuTimes {
	mut busy := u64(0)
	mut total := u64(0)
	if C.volery_sysinfo_cpu_ticks(&busy, &total) != 0 {
		return error('sysinfo: system CPU times are not available')
	}
	return CpuTimes{busy, total}
}

// cpu_usage returns the system's CPU use between two samples, in percent.
pub fn cpu_usage(before CpuTimes, after CpuTimes) f64 {
	if after.total <= before.total {
		return 0
	}
	return f64(after.busy - before.busy) / f64(after.total - before.total) * 100.0
}

// process_cpu_time returns the CPU time (user and system) this process has
// used.
pub fn process_cpu_time() !time.Duration {
	mut ns := u64(0)
	if C.volery_sysinfo_process_cpu_ns(&ns) != 0 {
		return error('sysinfo: process CPU time is not available')
	}
	return time.Duration(i64(ns))
}

// process_memory returns this process's resident memory in bytes.
pub fn process_memory() !u64 {
	return runtime.used_memory()!
}

// total_memory returns the physical memory in bytes.
pub fn total_memory() !u64 {
	return u64(runtime.total_memory()!)
}

// used_memory returns the physical memory in use (total minus free), in
// bytes.
pub fn used_memory() !u64 {
	total := total_memory()!
	free := u64(runtime.free_memory()!)
	return if free > total { 0 } else { total - free }
}

// cpu_count returns the number of logical CPUs.
pub fn cpu_count() int {
	return runtime.nr_cpus()
}

fn text(what int) ?string {
	mut buf := []u8{len: 256}
	if C.volery_sysinfo_text(what, &char(buf.data), uint(buf.len)) != 0 {
		return none
	}
	s := unsafe { cstring_to_vstring(&char(buf.data)) }.trim_space()
	return if s == '' { none } else { s }
}

// os_version returns the OS name and version (`sysinfo`'s
// `long_os_version`: "macOS 26.1", the `PRETTY_NAME` of /etc/os-release,
// or Windows' `uname` version).
pub fn os_version() ?string {
	$if macos {
		v := text(0)?
		return 'macOS ${v}'
	} $else $if linux {
		for line in os.read_lines('/etc/os-release') or { return none } {
			if line.starts_with('PRETTY_NAME=') {
				return line.all_after('=').trim('"')
			}
		}
		return none
	} $else $if windows {
		u := os.uname()
		return 'Windows ${u.release} ${u.version}'.trim_space()
	} $else {
		return none
	}
}

// kernel_version returns the kernel release (`uname -r`).
pub fn kernel_version() ?string {
	r := os.uname().release
	return if r == '' { none } else { r }
}

// cpu_brand returns the first CPU's model name.
pub fn cpu_brand() ?string {
	$if linux {
		for line in os.read_lines('/proc/cpuinfo') or { return none } {
			if line.starts_with('model name') {
				return line.all_after(':').trim_space()
			}
		}
		return none
	} $else {
		return text(1)
	}
}

// physical_core_count returns the number of physical cores.
pub fn physical_core_count() ?int {
	$if linux {
		mut cores := map[string]bool{}
		mut physical := '0'
		for line in os.read_lines('/proc/cpuinfo') or { return none } {
			if line.starts_with('physical id') {
				physical = line.all_after(':').trim_space()
			} else if line.starts_with('core id') {
				cores['${physical}:${line.all_after(':').trim_space()}'] = true
			}
		}
		return if cores.len > 0 { cores.len } else { none }
	} $else {
		mut n := 0
		if C.volery_sysinfo_physical_cores(&n) != 0 {
			return none
		}
		return n
	}
}
