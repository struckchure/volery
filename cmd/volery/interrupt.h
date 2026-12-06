// Only set a flag from a signal handler. The main loop owns cleanup.
#include <signal.h>
#ifdef _WIN32
#include <windows.h>
static volatile LONG volery_cancelled;
static BOOL WINAPI volery_ctrl(DWORD event) {
    if (event != CTRL_C_EVENT && event != CTRL_BREAK_EVENT) return FALSE;
    InterlockedExchange(&volery_cancelled, 1);
    return TRUE;
}
static void volery_watch_signals(void) {
    static int ready;
    if (!ready) ready = SetConsoleCtrlHandler(volery_ctrl, TRUE);
}
static int volery_interrupted(void) {
    return InterlockedCompareExchange(&volery_cancelled, 0, 0) != 0;
}
static void volery_terminate_group(int pid) {
    GenerateConsoleCtrlEvent(CTRL_BREAK_EVENT, (DWORD)pid);
}
#else
#include <sys/types.h>
static volatile sig_atomic_t volery_cancelled;
static void volery_ctrl(int event) { volery_cancelled = event; }
static void volery_watch_signals(void) {
    signal(SIGINT, volery_ctrl);
    signal(SIGTERM, volery_ctrl);
}
static int volery_interrupted(void) { return volery_cancelled != 0; }
static void volery_terminate_group(int pid) { if (pid > 0) kill(-pid, SIGTERM); }
#endif
