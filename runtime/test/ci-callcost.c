/* what the single calls cost that wine makes for every memory call, on macos, native and under rosetta (us a call) */
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <mach/mach_vm.h>
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <sys/mman.h>
#include <unistd.h>

#define N 4000
#define T( name, ... ) do { double a = us(); for (int i = 0; i < N; i++) { __VA_ARGS__; } printf( "%-28s %7.2f\n", name, (us() - a) / N ); } while (0)
static double us( void ) { static mach_timebase_info_data_t b; if (!b.denom) mach_timebase_info( &b ); return mach_absolute_time() * (double)b.numer / b.denom / 1e3; }

int main( void )
{
    static char *p[N]; sigset_t set, old; pthread_mutex_t m = PTHREAD_MUTEX_INITIALIZER;
    size_t size = 0x10000;

    sigemptyset( &set ); sigaddset( &set, SIGUSR1 );
    T( "nothing", __asm__ volatile( "" ) );
    T( "mach_absolute_time", mach_absolute_time() );
    T( "getppid", getppid() );
    T( "block + restore signals", pthread_sigmask( SIG_BLOCK, &set, &old ); pthread_sigmask( SIG_SETMASK, &old, NULL ) );
    T( "mutex", pthread_mutex_lock( &m ); pthread_mutex_unlock( &m ) );
    T( "mmap 64k", p[i] = mmap( NULL, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0 ) );
    T( "touch it (16k pages)", for (size_t o = 0; o < size; o += 0x4000) p[i][o] = 1 );
    T( "mprotect", mprotect( p[i], size, PROT_READ ) );
    T( "mprotect back", mprotect( p[i], size, PROT_READ | PROT_WRITE ) );
    T( "madvise free", madvise( p[i], size, MADV_FREE ) );
    T( "mmap over it, no access", mmap( p[i], size, PROT_NONE, MAP_PRIVATE | MAP_ANON | MAP_FIXED, -1, 0 ) );
    T( "munmap", munmap( p[i], size ) );
    T( "mmap + touch + munmap", char *q = mmap( NULL, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0 ); for (size_t o = 0; o < size; o += 0x4000) q[o] = 1; munmap( q, size ) );
    return 0;
}
