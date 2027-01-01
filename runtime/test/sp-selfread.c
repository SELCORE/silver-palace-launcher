/* sp-selfread: can macOS read a file into memory that is a mapping of the same file? A native program, no wine:
 * cc -O1 -o sp-selfread sp-selfread.c; ./sp-selfread <an empty folder>
 *
 * Each case runs in a child of its own and has 3 s. A child that stands in the kernel can't be killed, it ends when it can. */
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <unistd.h>
#ifdef __APPLE__
#include <mach/mach.h>
#include <mach/mach_vm.h>
#endif

#define PAGE 0x1000
#define SIZE (64 * PAGE)
static char path[1000];

static int copy( void *dst, const void *src, size_t size )
{
#ifdef __APPLE__
    mach_vm_size_t done = 0;
    return mach_vm_read_overwrite( mach_task_self(), (mach_vm_address_t)src, size, (mach_vm_address_t)dst, &done );
#else
    memcpy( dst, src, size );
    return 0;
#endif
}

/* how: 0 = pread right into the mapping, 1 = over a buffer. cut: the file ends before the place that is read into */
static int child( int shared, int touched, int how, int cut )
{
    static char buf[2 * PAGE];
    int fd, i;
    char *map;
    ssize_t ret;

    unlink( path );
    fd = open( path, O_RDWR | O_CREAT, 0600 );
    for (i = 0; i < SIZE / PAGE; i++) { memset( buf, i + 1, PAGE ); write( fd, buf, PAGE ); }
    if (cut) ftruncate( fd, 4 * PAGE );
    map = mmap( NULL, SIZE, PROT_READ | PROT_WRITE, shared ? MAP_SHARED : MAP_PRIVATE, fd, 0 );
    if (touched) for (i = 0; i < (cut ? 4 : SIZE / PAGE); i++) ((volatile char *)map)[i * PAGE];
    if (!how) ret = pread( fd, map + 8 * PAGE, 2 * PAGE, 0x200 );
    else
    {
        ret = pread( fd, buf, 2 * PAGE, 0x200 );
        if (copy( map + 8 * PAGE, buf, ret )) ret = -2;
    }
    if (ret == 2 * PAGE && map[8 * PAGE] != 1) return 3;
    return ret == 2 * PAGE ? 0 : ret == -2 ? 2 : 1;
}

int main( int argc, char **argv )
{
    static const char *said[] = { "read", "an error", "the copy gives an error", "wrong bytes" };
    int i, round, stands = 0;

    setvbuf( stdout, NULL, _IONBF, 0 );
    for (round = 0; round < 3; round++)
    for (i = 0; i < 16; i++)
    {
        int status = 0, t;
        pid_t pid;

        snprintf( path, sizeof(path), "%s/selfread-%d-%d", argv[1], round, i );
        if (!(pid = fork())) _exit( child( i & 1, (i >> 1) & 1, (i >> 2) & 1, (i >> 3) & 1 ) );
        for (t = 0; t < 300 && !waitpid( pid, &status, WNOHANG ); t++) usleep( 10000 );
        printf( "%s, %s, %s%s: ", i & 1 ? "shared " : "private", i & 2 ? "touched" : "fresh  ", i & 4 ? "over a buffer" : "directly", i & 8 ? ", past the end" : "" );
        if (t == 300) { printf( "STANDS, pid %d\n", pid ); stands++; kill( pid, SIGKILL ); }
        else if (WIFSIGNALED( status )) printf( "signal %d\n", WTERMSIG( status ));
        else printf( "%s\n", said[WEXITSTATUS( status ) & 3] );
        unlink( path );
    }
    printf( "%d stand\n", stands );
    return stands != 0;
}
