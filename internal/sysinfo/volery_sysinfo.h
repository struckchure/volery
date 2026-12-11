// volery_sysinfo.h: declarations of volery_sysinfo.c, the operating-system
// queries behind volery.internal.sysinfo. Every function returns 0 on
// success and -1 when the value is not available.
#ifndef VOLERY_SYSINFO_H
#define VOLERY_SYSINFO_H

#include <stddef.h>
#include <stdint.h>

// volery_sysinfo_cpu_ticks writes the system's busy and total CPU time
// since boot, in the OS's own units; usage is the ratio of two deltas.
int volery_sysinfo_cpu_ticks(uint64_t* busy, uint64_t* total);

// volery_sysinfo_process_cpu_ns writes the CPU time (user + system) this
// process has used, in nanoseconds.
int volery_sysinfo_process_cpu_ns(uint64_t* ns);

// volery_sysinfo_text writes a description into `buf` (NUL-terminated):
// what 0 = OS version, 1 = CPU brand.
int volery_sysinfo_text(int what, char* buf, size_t len);

// volery_sysinfo_physical_cores writes the number of physical cores.
int volery_sysinfo_physical_cores(int* cores);

#endif
