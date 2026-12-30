#ifndef CrashMark_h
#define CrashMark_h

void crash_mark_write(void *const *frames, int count);
void crash_mark_install(const char *path);

#endif
