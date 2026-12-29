/* Preloaded into a Wine on Linux by ci-clock.sh, so that nobody's real clock has to change:
 *  - the system clock is an hour behind (or ahead) while the file $CLOCK_BACK (or $CLOCK_AHEAD) exists
 *  - a futex wait is broken into every half second, as every signal does on macOS, where the kernel doesn't start it again
 *
 * gcc -O2 -Wall -shared -fPIC -o ci-clock.so ci-clock.c -ldl
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <linux/futex.h>
#include <stdarg.h>
#include <stdlib.h>
#include <sys/syscall.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

static int there( const char *variable ) { const char *path = getenv( variable ); int err = errno, ret = path && !access( path, F_OK ); errno = err; return ret; }

int clock_gettime( clockid_t clock, struct timespec *time )
{
    static int (*real)( clockid_t, struct timespec * );
    int ret;

    if (!real) real = dlsym( RTLD_NEXT, "clock_gettime" );
    ret = real( clock, time );
    if (clock != CLOCK_REALTIME && clock != CLOCK_REALTIME_COARSE) return ret;
    if (there( "CLOCK_BACK" )) time->tv_sec -= 3600;
    if (there( "CLOCK_AHEAD" )) time->tv_sec += 3600;
    return ret;
}

int gettimeofday( struct timeval *time, void *zone )
{
    struct timespec now;

    clock_gettime( CLOCK_REALTIME, &now );
    time->tv_sec = now.tv_sec;
    time->tv_usec = now.tv_nsec / 1000;
    return 0;
}

long syscall( long number, ... )
{
    static long (*real)( long, ... );
    const struct timespec half = { 0, 500000000 }, *timeout;
    long arg[6], ret;
    va_list args;

    if (!real) real = dlsym( RTLD_NEXT, "syscall" );
    va_start( args, number );
    for (int i = 0; i < 6; i++) arg[i] = va_arg( args, long );
    va_end( args );
    timeout = (const struct timespec *)arg[3];
    if (number != SYS_futex || (arg[1] & FUTEX_CMD_MASK) != FUTEX_WAIT || !timeout || (!timeout->tv_sec && timeout->tv_nsec <= half.tv_nsec))
        return real( number, arg[0], arg[1], arg[2], arg[3], arg[4], arg[5] );
    ret = real( number, arg[0], arg[1], arg[2], &half, arg[4], arg[5] );
    if (ret == -1 && errno == ETIMEDOUT) errno = EINTR;
    return ret;
}
