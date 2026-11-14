#ifndef VOLERY_TOOLCHAIN_CANCEL_H
#define VOLERY_TOOLCHAIN_CANCEL_H
#include <signal.h>
#ifndef _WIN32
#include <unistd.h>
#endif
/* Only this signal-safe scalar store runs in the V signal callback. */
static volatile sig_atomic_t volery_toolchain_cancelled = 0;
static void volery_toolchain_cancel_set(int value) {
	volery_toolchain_cancelled = value;
}
static int volery_toolchain_cancel_get(void) {
	return volery_toolchain_cancelled;
}
static void volery_toolchain_forward(int pid, int sig) {
#ifndef _WIN32
	if (pid > 0) {
		(void)kill(-pid, sig);
	}
#else
	(void)pid;
	(void)sig;
#endif
}
#endif
