#include "CrashMark.h"
#include <fcntl.h>
#include <pthread.h>
#include <pthread/introspection.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ucontext.h>
#include <unistd.h>

// The handler needs a stack of its own to survive a stack overflow, and sigaltstack covers only the calling
// thread: each thread gets one as it starts and frees it, through a thread key, as it ends. backtrace_from_fp
// finds nothing from that stack, so the handler follows the frame chain by hand, inside the thread's real stack.
static pthread_key_t stack_key;
static pthread_introspection_hook_t previous_hook;
static char mark_path[1024];
static const int signals[] = {SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGABRT, SIGFPE};

void crash_mark_write(void *const *frames, int count) {
    int file = open(mark_path, O_CREAT | O_WRONLY | O_EXCL, 0600);
    if (file < 0) return;
    write(file, frames, count * sizeof(void *));
    close(file);
}

static void add_signal_stack(void) {
    stack_t stack = {.ss_sp = malloc(SIGSTKSZ), .ss_size = SIGSTKSZ};
    sigaltstack(&stack, NULL);
    pthread_setspecific(stack_key, stack.ss_sp);
}

static void drop_signal_stack(void *memory) {
    stack_t none = {.ss_flags = SS_DISABLE, .ss_size = MINSIGSTKSZ};
    sigaltstack(&none, NULL);
    free(memory);
}

static void thread_event(unsigned int event, pthread_t thread, void *address, size_t size) {
    if (event == PTHREAD_INTROSPECTION_THREAD_START) add_signal_stack();
    if (previous_hook) previous_hook(event, thread, address, size);
}

static void handle(int number, siginfo_t *info, void *context) {
    ucontext_t *state = context;
    void *frames[256];
    frames[0] = (void *)__darwin_arm_thread_state64_get_pc(state->uc_mcontext->__ss);
    frames[1] = (void *)__darwin_arm_thread_state64_get_lr(state->uc_mcontext->__ss);
    void **frame = (void **)__darwin_arm_thread_state64_get_fp(state->uc_mcontext->__ss);
    void **top = pthread_get_stackaddr_np(pthread_self());
    void **bottom = top - pthread_get_stacksize_np(pthread_self()) / sizeof *top;
    int count = 2;
    while (count < 256 && frame >= bottom && frame + 2 <= top) {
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
    pthread_key_create(&stack_key, drop_signal_stack);
    add_signal_stack();
    previous_hook = pthread_introspection_hook_install(thread_event);
    struct sigaction action = {.sa_sigaction = handle, .sa_flags = SA_SIGINFO | SA_ONSTACK | SA_RESETHAND};
    sigemptyset(&action.sa_mask);
    for (size_t i = 0; i < sizeof signals / sizeof *signals; i++) sigaction(signals[i], &action, NULL);
}
