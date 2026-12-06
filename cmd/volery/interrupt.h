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
// The supervisor puts itself in the job before starting the real command.
// Its handle is not inherited; exiting or killing the supervisor closes it
// and the kernel stops any descendants that did not handle Ctrl-Break.
static unsigned long volery_enter_job(void) {
    HANDLE job = CreateJobObjectW(NULL, NULL);
    if (!job) return GetLastError();
    JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits = {0};
    limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
    if (!SetInformationJobObject(job, JobObjectExtendedLimitInformation, &limits, sizeof limits) ||
        !AssignProcessToJobObject(job, GetCurrentProcess())) {
        DWORD result = GetLastError();
        CloseHandle(job);
        return result;
    }
    return 0; // owned until supervisor exit
}
#else
#include <sys/types.h>
#include <termios.h>
#include <unistd.h>
static volatile sig_atomic_t volery_cancelled;
static void volery_ctrl(int event) { volery_cancelled = event; }
static void volery_watch_signals(void) {
    signal(SIGINT, volery_ctrl);
    signal(SIGTERM, volery_ctrl);
}
static int volery_interrupted(void) { return volery_cancelled != 0; }
static void volery_terminate_group(int pid) { if (pid > 0) kill(-pid, SIGTERM); }
static int volery_terminal_group(void) {
    return tcgetpgrp(STDIN_FILENO) == getpgrp() ? (int)getpgrp() : 0;
}
static int volery_foreground(int pid) {
    struct sigaction ignore = {0}, previous;
    ignore.sa_handler = SIG_IGN;
    sigemptyset(&ignore.sa_mask);
    if (sigaction(SIGTTOU, &ignore, &previous) != 0) return -1;
    int result = tcsetpgrp(STDIN_FILENO, pid);
    sigaction(SIGTTOU, &previous, NULL);
    return result;
}
#endif
