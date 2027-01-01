/* macOS itself, no wine: what giving back a big piece of memory costs, and how long mmap and first writes of other
 * threads wait meanwhile. usage: ci-bigfree [MB] */
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>

static volatile int stop, watching;
static volatile double worst[2];
static double now( void ) { struct timespec t; clock_gettime( CLOCK_MONOTONIC, &t ); return t.tv_sec * 1e3 + t.tv_nsec / 1e6; }
static char *get( size_t n ) { return mmap( NULL, n, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0 ); }

static void *small_calls( void *arg )
{
    long kind = (long)arg;
    char *fresh = NULL;
    size_t used = 0;
    while (!stop)
    {
        if (kind && !(used % 0x400000)) { if (fresh) munmap( fresh, 0x400000 ); fresh = get( 0x400000 ); used = 0; }
        double start = now();
        if (!kind) munmap( get( 0x10000 ), 0x10000 );
        else { fresh[used] = 1; used += 0x4000; }
        double took = now() - start;
        if (watching && took > worst[kind]) worst[kind] = took;
    }
    return NULL;
}

int main( int argc, char **argv )
{
    size_t size = (size_t)(argc > 1 ? atoi( argv[1] ) : 1024) << 20, step;
    static const char *names[] = { "munmap", "map over it", "map over it, 4 MB steps", "nothing" };
    pthread_t threads[2];
    for (long i = 0; i < 2; i++) pthread_create( &threads[i], NULL, small_calls, (void *)i );
    for (int round = 0; round < 3; round++) for (int how = 0; how < 4; how++)
    {
        char *big = get( size );
        double one = 0;
        for (size_t i = 0; i < size; i += 0x1000) *(size_t *)(big + i) = i * 2654435761u + 1;
        usleep( 50000 );
        worst[0] = worst[1] = 0;
        watching = 1;
        double start = now();
        step = how == 2 ? 0x400000 : size;
        if (how == 3) usleep( 100000 );
        else for (size_t at = 0; at < size; at += step)
        {
            double t = now();
            if (!how) munmap( big, size );
            else mmap( big + at, step, PROT_NONE, MAP_PRIVATE | MAP_ANON | MAP_FIXED, -1, 0 );
            if (now() - t > one) one = now() - t;
        }
        double took = now() - start;
        usleep( 3000 );
        watching = 0;
        if (how) munmap( big, size );
        printf( "%-24s %zu MB: %7.2f ms, longest step %6.2f, longest wait of others: mmap %6.2f  first write %6.2f\n",
                names[how], size >> 20, took, one, worst[0], worst[1] );
    }
    stop = 1;
    for (int i = 0; i < 2; i++) pthread_join( threads[i], NULL );
    return 0;
}
