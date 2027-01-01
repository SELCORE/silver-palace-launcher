/* sp-selfread: can macOS read a file into memory that is a mapping of the same file? A native program, no wine:
 * cc -O1 -o sp-selfread sp-selfread.c; ./sp-selfread <an empty folder> [children [mode]]
 *
 * Each child makes a file, maps a part of it and reads another part (or the same one) into the mapping, again and again
 * with other places and sizes, over a buffer. A child that makes no step for 3 s is named with what it did.
 *
 * Mode "direct" reads right into the mapping. It can't, every child stands in the kernel within a few steps (macOS 27,
 * x86_64 and arm64) when it reads the very part that is mapped there, AND NOTHING BUT A RESTART OF THE MAC ENDS THEM.
 * Only for a Mac that nobody needs, like those of github. */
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
#define PAGES 64
struct step { volatile int count, flags, map_page, pages, dst, src, size; volatile long ret; };
static struct step *step;
static char path[1000], buf[PAGES * PAGE];

static void copy( void *dst, const void *src, size_t size )
{
#ifdef __APPLE__
    mach_vm_size_t done = 0;
    mach_vm_read_overwrite( mach_task_self(), (mach_vm_address_t)src, size, (mach_vm_address_t)dst, &done );
#else
    memcpy( dst, src, size );
#endif
}

/* flags: 1 shared, 2 touched before, 4 mapped read-only and made writable after, 8 a new file each time, 16 read-only fd,
 * 32 from the very page that is mapped there, 64 inside of other memory as in wine */
static void child( int seed, int detour )
{
    int fd = -1, i, n;

    srandom( seed );
    for (n = 0; n < 1500; n++)
    {
        int flags = random() & 127, pages = 1 + random() % 20, map_page = random() % (PAGES - pages), dst = random() % pages;
        int size = 1 + random() % ((pages - dst) * PAGE), src = (random() % (PAGES * 8)) * 0x200;
        char *area = mmap( NULL, 2 * PAGES * PAGE, PROT_NONE, MAP_PRIVATE | MAP_ANON, -1, 0 ), *map = area + PAGE * (flags & 64 ? random() % 32 : 0);
        ssize_t ret;

        if (flags & 32) src = (map_page + dst) * PAGE + (random() & 1) * 0x200;
        if (fd == -1 || flags & 8)
        {
            if (fd != -1) close( fd );
            unlink( path );
            fd = open( path, O_RDWR | O_CREAT, 0600 );
            for (i = 0; i < PAGES; i++) memset( buf + i * PAGE, i + 1, PAGE );
            if (write( fd, buf, sizeof(buf) ) != sizeof(buf)) _exit( 2 );
        }
        if (flags & 16) { close( fd ); fd = open( path, O_RDONLY ); }
        step->flags = flags; step->map_page = map_page; step->pages = pages; step->dst = dst; step->src = src; step->size = size; step->ret = -99;
        map = mmap( map, pages * PAGE, PROT_READ | (flags & 4 ? 0 : PROT_WRITE), (flags & 1 ? MAP_SHARED : MAP_PRIVATE) | MAP_FIXED, fd, map_page * PAGE );
        if (map != MAP_FAILED)
        {
            if (flags & 2) for (i = 0; i < pages; i++) ((volatile char *)map)[i * PAGE];
            if (flags & 4) mprotect( map, pages * PAGE, PROT_READ | PROT_WRITE );
            if (!detour) ret = pread( fd, map + dst * PAGE, size, src );
            else if ((ret = pread( fd, buf, size, src )) > 0) copy( map + dst * PAGE, buf, ret );
            step->ret = ret;
        }
        munmap( area, 2 * PAGES * PAGE );
        if (flags & 16) { close( fd ); fd = -1; }
        step->count++;
    }
    _exit( 0 );
}

int main( int argc, char **argv )
{
    int i, stands = 0, count = argc > 2 ? atoi( argv[2] ) : 20, detour = argc <= 3 || strcmp( argv[3], "direct" );

    setvbuf( stdout, NULL, _IONBF, 0 );
    step = mmap( NULL, PAGE, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANON, -1, 0 );
    for (i = 1; i <= count && stands < 5; i++)
    {
        int status = 0, t, last = -1;
        pid_t pid;

        snprintf( path, sizeof(path), "%s/selfread-%d", argv[1], i );
        step->count = 0;
        if (!(pid = fork())) child( i, detour );
        for (t = 0; t < 300; t++)
        {
            if (waitpid( pid, &status, WNOHANG )) break;
            if (step->count != last) { last = step->count; t = 0; }
            usleep( 10000 );
        }
        if (t == 300)
        {
            printf( "child %d STANDS in step %d: flags %d, page %d + %d mapped, read into page %d from %#x, %#x bytes, ret %ld, pid %d\n",
                    i, step->count, step->flags, step->map_page, step->pages, step->dst, step->src, step->size, step->ret, pid );
            stands++;
            kill( pid, SIGKILL );
            step = mmap( NULL, PAGE, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANON, -1, 0 );
        }
        else if (status) printf( "child %d: status %x in step %d\n", i, status, step->count );
        unlink( path );
    }
    printf( "%d of %d stand\n", stands, i - 1 );
    return stands != 0;
}
