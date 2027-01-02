/* rosetta-code: does rosetta let go of what it made from code when that code is unmapped? no wine, a plain intel mac program.
 *
 *   clang -arch x86_64 -O1 -Wall -o rosetta-code rosetta-code.c && ./rosetta-code <way> [rounds]
 *
 * every round maps 1 MB, writes 256 small functions, runs them and lets the memory go in one of the ways below. prints the
 * footprint (what activity monitor shows) after a quarter and at the end.
 */
#include <libkern/OSCacheControl.h>
#include <mach/mach.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <unistd.h>

#define SIZE (1 << 20)
#define ALL (PROT_READ | PROT_WRITE | PROT_EXEC)
#define MAP(at, prot, flags) mmap( at, SIZE, prot, MAP_PRIVATE | MAP_ANON | (flags), -1, 0 )

static double footprint( void )
{
    task_vm_info_data_t vm;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    return task_info( mach_task_self(), TASK_VM_INFO, (task_info_t)&vm, &count ) ? -1 : vm.phys_footprint / 1048576.0;
}

static int run( char *p, int value )
{
    int sum = 0;
    for (int i = 0; i < 256; i++)
    {
        unsigned char code[] = { 0xb8, 1, 0, 0, 0, 0xc3 };
        code[1] = value;
        memcpy( p + i * 4096, code, sizeof(code) );
    }
    for (int i = 0; i < 256; i++) sum += ((int (*)( void ))(void *)(p + i * 4096))();
    return sum;
}

int main( int argc, char **argv )
{
    const char *way = argc > 1 ? argv[1] : "unmap";
    int rounds = argc > 2 ? atoi( argv[2] ) : 400, wrong = 0;
    double quarter = 0;
    char *fixed = MAP( NULL, PROT_NONE, 0 ), *p, line[100];

    for (int i = 0; i < rounds; i++)
    {
        int value = 1 + i % 100;

        if (i == rounds / 4) quarter = footprint();
        if (!strcmp( way, "same" )) { mprotect( fixed, SIZE, ALL ); wrong += run( fixed, value ) != 256 * value; continue; }       /* written again and again */
        if (!strcmp( way, "flip" ))   /* and with its rights going back and forth */
        {
            mprotect( fixed, SIZE, PROT_READ | PROT_WRITE ); memset( fixed, 0xcc, SIZE );
            mprotect( fixed, SIZE, ALL ); wrong += run( fixed, value ) != 256 * value; continue;
        }
        if (!strcmp( way, "decommit" ) || !strcmp( way, "fixed" ))   /* always the same place */
        {
            MAP( fixed, ALL, MAP_FIXED ); wrong += run( fixed, value ) != 256 * value;
            if (*way == 'd') MAP( fixed, PROT_NONE, MAP_FIXED | MAP_NORESERVE ); else munmap( fixed, SIZE );
            continue;
        }
        p = MAP( NULL, ALL, 0 );
        if (strcmp( way, "norun" )) wrong += run( p, value ) != 256 * value; else memset( p, 1, SIZE );
        if (!strcmp( way, "rw" )) mprotect( p, SIZE, PROT_READ | PROT_WRITE );
        if (!strcmp( way, "none" )) mprotect( p, SIZE, PROT_NONE );
        if (!strcmp( way, "icache" )) sys_icache_invalidate( p, SIZE );
        if (!strcmp( way, "wipe" )) { memset( p, 0xcc, SIZE ); sys_icache_invalidate( p, SIZE ); }
        munmap( p, SIZE );
    }
    printf( "%-9s %4d rounds: %6.1f MB, then %6.1f MB%s\n", way, rounds, quarter, footprint(), wrong ? "   WRONG RESULTS" : "" );
    fflush( stdout );
    snprintf( line, sizeof(line), "footprint -p %d | grep -i rosetta", getpid() );
    return system( line ) & 0;
}
