// volery_sysinfo.h: the operating-system queries behind
// volery.internal.sysinfo (Bevy uses the `sysinfo` crate). Header only,
// static functions, one section per OS. Every function returns 0 on success
// and -1 when the value is not available.
#ifndef VOLERY_SYSINFO_H
#define VOLERY_SYSINFO_H

#include <stdint.h>
#include <string.h>
#include <stdio.h>
#include <stdlib.h>

#if defined(__APPLE__)
#include <mach/mach.h>
#include <sys/resource.h>
#include <sys/sysctl.h>
#elif defined(_WIN32)
#include <windows.h>
#else
#include <sys/resource.h>
#endif

// volery_sysinfo_cpu_ticks writes the system's busy and total CPU time
// since boot, in the OS's own units; usage is the ratio of two deltas.
static int volery_sysinfo_cpu_ticks(uint64_t* busy, uint64_t* total) {
#if defined(__APPLE__)
	host_cpu_load_info_data_t info;
	mach_msg_type_number_t count = HOST_CPU_LOAD_INFO_COUNT;
	if (host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, (host_info_t)&info, &count) != KERN_SUCCESS) {
		return -1;
	}
	uint64_t user = info.cpu_ticks[CPU_STATE_USER];
	uint64_t sys = info.cpu_ticks[CPU_STATE_SYSTEM];
	uint64_t nice = info.cpu_ticks[CPU_STATE_NICE];
	uint64_t idle = info.cpu_ticks[CPU_STATE_IDLE];
	*busy = user + sys + nice;
	*total = user + sys + nice + idle;
	return 0;
#elif defined(_WIN32)
	FILETIME idle_t, kernel_t, user_t;
	if (!GetSystemTimes(&idle_t, &kernel_t, &user_t)) {
		return -1;
	}
	uint64_t idle = ((uint64_t)idle_t.dwHighDateTime << 32) | idle_t.dwLowDateTime;
	uint64_t kernel = ((uint64_t)kernel_t.dwHighDateTime << 32) | kernel_t.dwLowDateTime;
	uint64_t user = ((uint64_t)user_t.dwHighDateTime << 32) | user_t.dwLowDateTime;
	// Kernel time includes idle time.
	*total = kernel + user;
	*busy = kernel + user - idle;
	return 0;
#else
	FILE* f = fopen("/proc/stat", "r");
	if (!f) {
		return -1;
	}
	unsigned long long v[10] = {0};
	int n = fscanf(f, "cpu %llu %llu %llu %llu %llu %llu %llu %llu %llu %llu", &v[0], &v[1], &v[2],
		&v[3], &v[4], &v[5], &v[6], &v[7], &v[8], &v[9]);
	fclose(f);
	if (n < 4) {
		return -1;
	}
	// user nice system idle iowait irq softirq steal (guest time is already
	// part of user time).
	uint64_t all = 0;
	for (int i = 0; i < 8 && i < n; i++) {
		all += v[i];
	}
	uint64_t idle = v[3] + (n > 4 ? v[4] : 0);
	*total = all;
	*busy = all - idle;
	return 0;
#endif
}

// volery_sysinfo_process_cpu_ns writes the CPU time (user + system) this
// process has used, in nanoseconds.
static int volery_sysinfo_process_cpu_ns(uint64_t* ns) {
#if defined(_WIN32)
	FILETIME create_t, exit_t, kernel_t, user_t;
	if (!GetProcessTimes(GetCurrentProcess(), &create_t, &exit_t, &kernel_t, &user_t)) {
		return -1;
	}
	uint64_t kernel = ((uint64_t)kernel_t.dwHighDateTime << 32) | kernel_t.dwLowDateTime;
	uint64_t user = ((uint64_t)user_t.dwHighDateTime << 32) | user_t.dwLowDateTime;
	*ns = (kernel + user) * 100; // FILETIME counts 100 ns
	return 0;
#else
	struct rusage u;
	if (getrusage(RUSAGE_SELF, &u) != 0) {
		return -1;
	}
	*ns = ((uint64_t)u.ru_utime.tv_sec + (uint64_t)u.ru_stime.tv_sec) * 1000000000ull +
		((uint64_t)u.ru_utime.tv_usec + (uint64_t)u.ru_stime.tv_usec) * 1000ull;
	return 0;
#endif
}

// volery_sysinfo_text writes a description into `buf` (NUL-terminated):
// what 0 = OS version, 1 = CPU brand.
static int volery_sysinfo_text(int what, char* buf, size_t len) {
	if (len == 0) {
		return -1;
	}
	buf[0] = 0;
#if defined(__APPLE__)
	const char* name = what == 0 ? "kern.osproductversion" : "machdep.cpu.brand_string";
	size_t n = len;
	if (sysctlbyname(name, buf, &n, NULL, 0) != 0) {
		return -1;
	}
	buf[len - 1] = 0;
	return 0;
#elif defined(_WIN32)
	if (what == 0) {
		return -1; // the V side uses os.uname()
	}
	DWORD n = (DWORD)len;
	if (RegGetValueA(HKEY_LOCAL_MACHINE, "HARDWARE\\DESCRIPTION\\System\\CentralProcessor\\0",
			"ProcessorNameString", RRF_RT_REG_SZ, NULL, buf, &n) != ERROR_SUCCESS) {
		return -1;
	}
	return 0;
#else
	(void)what;
	return -1; // Linux: read by the V side from /etc/os-release and /proc/cpuinfo
#endif
}

// volery_sysinfo_physical_cores writes the number of physical cores.
static int volery_sysinfo_physical_cores(int* cores) {
#if defined(__APPLE__)
	int n = 0;
	size_t len = sizeof(n);
	if (sysctlbyname("hw.physicalcpu", &n, &len, NULL, 0) != 0 || n <= 0) {
		return -1;
	}
	*cores = n;
	return 0;
#elif defined(_WIN32)
	DWORD len = 0;
	GetLogicalProcessorInformation(NULL, &len);
	if (len == 0) {
		return -1;
	}
	SYSTEM_LOGICAL_PROCESSOR_INFORMATION* info = (SYSTEM_LOGICAL_PROCESSOR_INFORMATION*)malloc(len);
	if (!info || !GetLogicalProcessorInformation(info, &len)) {
		free(info);
		return -1;
	}
	int n = 0;
	for (DWORD i = 0; i < len / sizeof(*info); i++) {
		if (info[i].Relationship == RelationProcessorCore) {
			n++;
		}
	}
	free(info);
	*cores = n;
	return n > 0 ? 0 : -1;
#else
	(void)cores;
	return -1; // Linux: counted by the V side from /proc/cpuinfo
#endif
}

#endif
