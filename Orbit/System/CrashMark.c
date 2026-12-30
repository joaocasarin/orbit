#include "CrashMark.h"
#include <fcntl.h>
#include <pthread.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ucontext.h>
#include <unistd.h>

static char mark_path[1024];
static const int signals[] = {SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGABRT, SIGFPE};

void crash_mark_write(void *const *frames, int count) {
    int file = open(mark_path, O_CREAT | O_WRONLY | O_EXCL, 0600);
    if (file < 0) return;
    write(file, frames, count * sizeof(void *));
    close(file);
}

static void handle(int number, siginfo_t *info, void *context) {
    ucontext_t *state = context;
    void *frames[64];
    frames[0] = (void *)__darwin_arm_thread_state64_get_pc(state->uc_mcontext->__ss);
    frames[1] = (void *)__darwin_arm_thread_state64_get_lr(state->uc_mcontext->__ss);
    // backtrace_from_fp finds nothing from the signal stack, so the frame chain is followed by hand.
    void **frame = (void **)__darwin_arm_thread_state64_get_fp(state->uc_mcontext->__ss);
    void **bottom = (void **)__darwin_arm_thread_state64_get_sp(state->uc_mcontext->__ss);
    void **top = pthread_get_stackaddr_np(pthread_self());
    int count = 2;
    while (count < 64 && frame >= bottom && frame + 2 <= top) {
        frames[count++] = frame[1];
        if ((void **)frame[0] <= frame) break;
        frame = frame[0];
    }
    crash_mark_write(frames, count);
    signal(number, SIG_DFL);
    raise(number);
}

void crash_mark_install(const char *path) {
    strlcpy(mark_path, path, sizeof mark_path);
    stack_t stack = {.ss_sp = malloc(65536), .ss_size = 65536};
    sigaltstack(&stack, NULL);
    struct sigaction action = {.sa_sigaction = handle, .sa_flags = SA_SIGINFO | SA_ONSTACK | SA_RESETHAND};
    sigemptyset(&action.sa_mask);
    for (size_t i = 0; i < sizeof signals / sizeof *signals; i++) sigaction(signals[i], &action, NULL);
}
