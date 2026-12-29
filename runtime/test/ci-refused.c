/* linux connects a refused socket again, macOS never does (EISCONN). LD_PRELOAD this to get the mac's way:
 *   gcc -shared -fPIC -o ci-refused.so ci-refused.c -ldl */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <sys/socket.h>
#include <unistd.h>

static char dead[65536];

int socket( int family, int type, int protocol )
{
    int fd = ((int (*)( int, int, int ))dlsym( RTLD_NEXT, "socket" ))( family, type, protocol );
    if (fd >= 0) dead[fd] = 0;
    return fd;
}

int accept( int s, struct sockaddr *addr, socklen_t *len )
{
    int fd = ((int (*)( int, struct sockaddr *, socklen_t * ))dlsym( RTLD_NEXT, "accept" ))( s, addr, len );
    if (fd >= 0) dead[fd] = 0;
    return fd;
}

int dup2( int from, int to )
{
    int fd = ((int (*)( int, int ))dlsym( RTLD_NEXT, "dup2" ))( from, to );
    if (fd >= 0) dead[fd] = dead[from];
    return fd;
}

int connect( int fd, const struct sockaddr *addr, socklen_t len )
{
    if (dead[fd]) { errno = EISCONN; return -1; }
    return ((int (*)( int, const struct sockaddr *, socklen_t ))dlsym( RTLD_NEXT, "connect" ))( fd, addr, len );
}

int getsockopt( int fd, int level, int name, void *value, socklen_t *len )
{
    int ret = ((int (*)( int, int, int, void *, socklen_t * ))dlsym( RTLD_NEXT, "getsockopt" ))( fd, level, name, value, len );
    if (!ret && level == SOL_SOCKET && name == SO_ERROR && *(int *)value) dead[fd] = 1;
    return ret;
}
