/* The mac calls in our Wine edits, so that the same source builds on linux: gcc -D_GNU_SOURCE -include mac-on-linux.h */
#ifndef _WIN32  /* Wine builds a few files for windows programs with the same flags */
#include <time.h>
#include <unistd.h>
#include <sys/syscall.h>

#define CLOCK_UPTIME_RAW CLOCK_MONOTONIC

static inline unsigned long long clock_gettime_nsec_np( clockid_t clock )
{
    struct timespec ts;

    clock_gettime( clock, &ts );
    return ts.tv_sec * 1000000000ull + ts.tv_nsec;
}

static inline int pthread_threadid_np( void *thread, __uint64_t *id )
{
    *id = syscall( SYS_gettid );
    return 0;
}
#endif
