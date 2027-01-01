/* Memory, exceptions and files as games, engines and protection code use them, by a few threads at the same time:
 * registers across a fault, single steps, stack overflows, code written at run time, write watches, placeholders,
 * file locks, scattered reads, renames, listings, waits on many objects (sp-storm.h). Nothing here may hang, crash or give
 * a wrong answer on Windows. No window, no sound, no network.
 *
 * sp-memstorm [seconds [threads [seed [op,op,...]]]]: all actions or the named ones. Files go to %TEMP%.
 * Build (i686 for the 32-bit one):
 *   x86_64-w64-mingw32-gcc -O2 -Wall -static -o sp-memstorm.exe sp-memstorm.c -lversion
 */
#define _WIN32_WINNT 0x0a00
#include "sp-storm.h"

#define PAGE 0x1000
#define GRANULE 0x10000

/* what the exception handler has to do for a thread */
static __thread struct
{
    enum { NONE, UNPROTECT, STEP, OVERFLOW_STACK } kind;
    char *page;
    int left, count;
    ULONG_PTR ip, sp, bp;
} trap;

#ifdef __x86_64__
#define IP Rip
#define SP Rsp
#define BP Rbp
#else
#define IP Eip
#define SP Esp
#define BP Ebp
#endif

static int deeper( volatile char *up );

static LONG CALLBACK handler( EXCEPTION_POINTERS *info )
{
    EXCEPTION_RECORD *rec = info->ExceptionRecord;
    CONTEXT *context = info->ContextRecord;
    DWORD old;

    switch (trap.kind)
    {
    case UNPROTECT:
        if (rec->ExceptionCode != EXCEPTION_ACCESS_VIOLATION && rec->ExceptionCode != STATUS_GUARD_PAGE_VIOLATION) break;
        if ((char *)rec->ExceptionInformation[1] < trap.page || (char *)rec->ExceptionInformation[1] >= trap.page + PAGE) break;
        trap.count++;
        VirtualProtect( trap.page, PAGE, PAGE_READWRITE, &old );
        return EXCEPTION_CONTINUE_EXECUTION;
    case STEP:
        if (rec->ExceptionCode != EXCEPTION_SINGLE_STEP) break;
        trap.count++;
        if (--trap.left) context->EFlags |= 0x100;
        else context->EFlags &= ~0x100;
        return EXCEPTION_CONTINUE_EXECUTION;
    case OVERFLOW_STACK:
        if (rec->ExceptionCode != EXCEPTION_STACK_OVERFLOW) break;
        trap.count++;
        if (!trap.ip) deeper( (char *)&old );   /* op_lost */
        context->IP = trap.ip;
        context->SP = trap.sp;
        context->BP = trap.bp;
        return EXCEPTION_CONTINUE_EXECUTION;
    default: break;
    }
    return EXCEPTION_CONTINUE_SEARCH;
}

/* every register, the vector ones included, is the same after a fault that a handler repaired */
struct regs { ULONG_PTR gpr[16]; unsigned char vec[16][16]; ULONG_PTR flags; };

#ifdef __i386__
__attribute__((target("sse2")))
#endif
static void op_regs( void )
{
    char *page = VirtualAlloc( NULL, PAGE, MEM_RESERVE | MEM_COMMIT, PAGE_NOACCESS );
    struct regs in, out;
    DWORD old;
    int n;

    for (int i = 0; i < 16; i++) in.gpr[i] = ((ULONG_PTR)rnd( 0x10000 ) << 16 | rnd( 0x10000 )) * (ULONG_PTR)0x100000001ull;
    for (int i = 0; i < 256; i++) in.vec[i / 16][i % 16] = rnd( 256 );
    if (rnd( 2 )) VirtualProtect( page, PAGE, PAGE_READWRITE | PAGE_GUARD, &old );
    memset( &out, 0, sizeof(out) );
    trap.page = page;
    trap.count = 0;
    trap.kind = UNPROTECT;
#ifdef __x86_64__
    n = 15;
    in.gpr[0] = (ULONG_PTR)page;
    __asm__ volatile (
        "push %%rbx; push %%rbp; push %%r12; push %%r13; push %%r14; push %%r15; push %1\n\t"
        "mov %0, %%rax\n\t"
#define V(i) "movdqu 128+16*" #i "(%%rax), %%xmm" #i "\n\t"
        V(0) V(1) V(2) V(3) V(4) V(5) V(6) V(7) V(8) V(9) V(10) V(11) V(12) V(13) V(14) V(15)
#undef V
        "mov 8(%%rax), %%rbx; mov 16(%%rax), %%rcx; mov 24(%%rax), %%rdx; mov 32(%%rax), %%rsi; mov 40(%%rax), %%rdi\n\t"
        "mov 48(%%rax), %%rbp; mov 56(%%rax), %%r8; mov 64(%%rax), %%r9; mov 72(%%rax), %%r10; mov 80(%%rax), %%r11\n\t"
        "mov 88(%%rax), %%r12; mov 96(%%rax), %%r13; mov 104(%%rax), %%r14; mov 112(%%rax), %%r15\n\t"
        "mov (%%rax), %%rax\n\t"
        "stc\n\t"
        "movb $1, (%%rax)\n\t"   /* faults */
        "push %%rax\n\t"
        "mov 8(%%rsp), %%rax\n\t"
        "mov %%rbx, 8(%%rax); mov %%rcx, 16(%%rax); mov %%rdx, 24(%%rax); mov %%rsi, 32(%%rax); mov %%rdi, 40(%%rax)\n\t"
        "mov %%rbp, 48(%%rax); mov %%r8, 56(%%rax); mov %%r9, 64(%%rax); mov %%r10, 72(%%rax); mov %%r11, 80(%%rax)\n\t"
        "mov %%r12, 88(%%rax); mov %%r13, 96(%%rax); mov %%r14, 104(%%rax); mov %%r15, 112(%%rax)\n\t"
        "pop %%rbx; mov %%rbx, (%%rax); pushfq; pop %%rbx; mov %%rbx, 384(%%rax)\n\t"
#define V(i) "movdqu %%xmm" #i ", 128+16*" #i "(%%rax)\n\t"
        V(0) V(1) V(2) V(3) V(4) V(5) V(6) V(7) V(8) V(9) V(10) V(11) V(12) V(13) V(14) V(15)
#undef V
        "pop %%rax; pop %%r15; pop %%r14; pop %%r13; pop %%r12; pop %%rbp; pop %%rbx\n\t"
        : : "r" (&in), "r" (&out) : "rax", "rcx", "rdx", "rsi", "rdi", "r8", "r9", "r10", "r11", "memory", "cc",
        "xmm0", "xmm1", "xmm2", "xmm3", "xmm4", "xmm5", "xmm6", "xmm7", "xmm8", "xmm9", "xmm10", "xmm11", "xmm12", "xmm13", "xmm14", "xmm15" );
    CHECK( !memcmp( in.vec, out.vec, sizeof(in.vec) ), 0, 0 );
#else
    n = 6;
    in.gpr[0] = (ULONG_PTR)page;
    __asm__ volatile (
        "push %%ebp; push %%ebx; push %%esi; push %%edi; push %1\n\t"
        "mov %0, %%eax\n\t"
#define V(i) "movdqu 64+16*" #i "(%%eax), %%xmm" #i "\n\t"
        V(0) V(1) V(2) V(3) V(4) V(5) V(6) V(7)
#undef V
        "mov 4(%%eax), %%ebx; mov 8(%%eax), %%ecx; mov 12(%%eax), %%edx; mov 16(%%eax), %%esi; mov 20(%%eax), %%edi; mov (%%eax), %%eax\n\t"
        "stc\n\t"
        "movb $1, (%%eax)\n\t"
        "push %%eax\n\t"
        "mov 4(%%esp), %%eax\n\t"
        "mov %%ebx, 4(%%eax); mov %%ecx, 8(%%eax); mov %%edx, 12(%%eax); mov %%esi, 16(%%eax); mov %%edi, 20(%%eax)\n\t"
        "pop %%ebx; mov %%ebx, (%%eax); pushfl; pop %%ebx; mov %%ebx, 320(%%eax)\n\t"
#define V(i) "movdqu %%xmm" #i ", 64+16*" #i "(%%eax)\n\t"
        V(0) V(1) V(2) V(3) V(4) V(5) V(6) V(7)
#undef V
        "pop %%eax; pop %%edi; pop %%esi; pop %%ebx; pop %%ebp\n\t"
        : : "a" (&in), "c" (&out) : "edx", "memory", "cc", "xmm0", "xmm1", "xmm2", "xmm3", "xmm4", "xmm5", "xmm6", "xmm7" );
    CHECK( !memcmp( in.vec, out.vec, 128 ), 0, 0 );
#endif
    trap.kind = NONE;
    for (int i = 0; i < n; i++) CHECK( in.gpr[i] == out.gpr[i], i, out.gpr[i] );
    CHECK( trap.count == 1 && *page == 1, trap.count, *page );
    CHECK( out.flags & 1, out.flags, 0 );
    VirtualFree( page, 0, MEM_RELEASE );
}

/* the trap flag gives one exception for each instruction until the handler takes it away */
static void op_step( void )
{
    int left = 1 + rnd( 6 );

    trap.left = left;
    trap.count = 0;
    trap.kind = STEP;
#ifdef __x86_64__
    __asm__ volatile ( "pushfq; orl $0x100, (%%rsp); popfq; nop; nop; nop; nop; nop; nop; nop; nop" : : : "memory", "cc" );
#else
    __asm__ volatile ( "pushfl; orl $0x100, (%%esp); popfl; nop; nop; nop; nop; nop; nop; nop; nop" : : : "memory", "cc" );
#endif
    trap.kind = NONE;
    CHECK( trap.count == left, trap.count, left );
}

static volatile int forever = 1;

static int __attribute__((noinline)) deeper( volatile char *up )
{
    volatile char here[512];

    here[0] = up[0] + 1;
    return (forever ? deeper( here ) : 0) + here[0];
}

static unsigned int rnd_of( struct state *state, unsigned int max ) { self = state; return rnd( max ); }

/* a thread that ran out of stack goes on after its handler moved it back up, and can do it again */
static DWORD WINAPI overflow_thread( void *arg )
{
    ULONG room = rnd_of( arg, 2 ) ? 0x4000 : 0x2000, size = room;
    int again = 3;

    self = arg;
    if (room != 0x2000) SetThreadStackGuarantee( &size );   /* 0x2000 is there without asking */
    while (again--)
    {
        volatile char start = 0;
        MEMORY_BASIC_INFORMATION info;
        char *base, *page;
        DWORD old;

        trap.count = 0;
        trap.kind = OVERFLOW_STACK;
#ifdef __x86_64__
        __asm__ volatile ( "leaq 1f(%%rip), %%rax; movq %%rax, %0; movq %%rsp, %1; movq %%rbp, %2\n\t" : "=m" (trap.ip), "=m" (trap.sp), "=m" (trap.bp) : : "rax" );
#else
        __asm__ volatile ( "movl $1f, %0; movl %%esp, %1; movl %%ebp, %2\n\t" : "=m" (trap.ip), "=m" (trap.sp), "=m" (trap.bp) );
#endif
        if (!trap.count) deeper( &start );
        __asm__ volatile ( "1:\n\t" : : : "memory", "cc", "eax", "ebx", "ecx", "edx", "esi", "edi"
#ifdef __x86_64__
                           , "r8", "r9", "r10", "r11", "r12", "r13", "r14", "r15"
#endif
                         );
        trap.kind = NONE;
        CHECK( trap.count == 1, trap.count, again );
        /* as _resetstkoflw: the guard page goes back below the part in use */
        VirtualQuery( (void *)&start, &info, sizeof(info) );
        base = info.AllocationBase;
        for (page = base; page < (char *)&start; page += info.RegionSize)
        {
            VirtualQuery( page, &info, sizeof(info) );
            if (info.State == MEM_COMMIT) break;
        }
        CHECK( VirtualProtect( page, room + PAGE, PAGE_READWRITE | PAGE_GUARD, &old ), page - base, 0 );
    }
    return 7;
}

static void op_overflow( void )
{
    HANDLE thread = CreateThread( NULL, 0x40000, overflow_thread, self, STACK_SIZE_PARAM_IS_A_RESERVATION, NULL );
    DWORD code = 0;

    CHECK( thread != NULL, 0, 0 );
    WaitForSingleObject( thread, INFINITE );
    GetExitCodeThread( thread, &code );
    CHECK( code == 7, code, 0 );
    CloseHandle( thread );
}

static DWORD WINAPI lost_thread( void *arg )
{
    volatile char start = 0;

    trap.kind = OVERFLOW_STACK;
    return deeper( &start );
}

/* a thread whose handler has no stack left either takes the program with it */
static void op_lost( void )
{
    char path[MAX_PATH + 10] = "\"";
    STARTUPINFOA startup = { sizeof(startup) };
    PROCESS_INFORMATION info;
    DWORD code = 0;

    GetModuleFileNameA( NULL, path + 1, MAX_PATH );
    strcat( path, "\" lost" );
    CHECK( CreateProcessA( NULL, path, NULL, NULL, FALSE, 0, NULL, NULL, &startup, &info ), 0, 0 );
    CHECK( !WaitForSingleObject( info.hProcess, 20000 ), 0, 0 );
    GetExitCodeProcess( info.hProcess, &code );
    CHECK( code == STATUS_STACK_OVERFLOW || code == STATUS_ACCESS_VIOLATION, code, 0 );
    TerminateProcess( info.hProcess, 1 );
    CloseHandle( info.hProcess );
    CloseHandle( info.hThread );
}

/* code written a moment ago is what runs, with pages that stay writable and with ones that switch */
static void op_codegen( void )
{
    BOOL both = rnd( 2 );
    unsigned char *code = VirtualAlloc( NULL, GRANULE, MEM_RESERVE | MEM_COMMIT, both ? PAGE_EXECUTE_READWRITE : PAGE_READWRITE );
    DWORD old;

    for (int i = 0; i < 20; i++)
    {
        unsigned int value = rnd( 1 << 20 ), pos = rnd( GRANULE - 16 );
        int got;

        code[pos] = 0xb8;                       /* mov eax, value; ret */
        memcpy( code + pos + 1, &value, 4 );
        code[pos + 5] = 0xc3;
        if (!both) CHECK( VirtualProtect( code, GRANULE, PAGE_EXECUTE_READ, &old ) && old == PAGE_READWRITE, old, 0 );
        if (rnd( 2 )) FlushInstructionCache( GetCurrentProcess(), code + pos, 6 );
        got = ((int (*)(void))(code + pos))();
        CHECK( got == value, got, value );
        if (!both) CHECK( VirtualProtect( code, GRANULE, PAGE_READWRITE, &old ) && old == PAGE_EXECUTE_READ, old, 0 );
    }
    VirtualFree( code, 0, MEM_RELEASE );
}

#ifdef __x86_64__
static __thread void *trace[8];
static __thread int traced;

static void __attribute__((noinline)) callback( void ) { traced = RtlCaptureStackBackTrace( 0, 8, trace, NULL ); }

/* a stack goes through code made at run time when its unwind table was added */
static void op_table( void )
{
    static const unsigned char body[] = { 0x48,0x83,0xec,0x28, 0x48,0xb8,0,0,0,0,0,0,0,0, 0xff,0xd0, 0x48,0x83,0xc4,0x28, 0xc3 };
    unsigned char *code = VirtualAlloc( NULL, GRANULE, MEM_RESERVE | MEM_COMMIT, PAGE_EXECUTE_READWRITE );
    RUNTIME_FUNCTION *func = (RUNTIME_FUNCTION *)(code + 0x100), *found;
    void *target = callback;
    ULONG64 base = 0;

    memcpy( code, body, sizeof(body) );
    memcpy( code + 6, &target, 8 );
    memcpy( code + 0x200, "\x01\x04\x01\x00\x04\x42\x00\x00", 8 );   /* sub rsp, 0x28 */
    func->BeginAddress = 0;
    func->EndAddress = sizeof(body);
    func->UnwindData = 0x200;
    CHECK( RtlAddFunctionTable( func, 1, (ULONG64)code ), 0, 0 );
    found = RtlLookupFunctionEntry( (ULONG64)code + 5, &base, NULL );
    CHECK( found == func && base == (ULONG64)code, found, base );
    trace[2] = NULL;
    ((void (*)(void))code)();
    CHECK( traced > 3 && trace[1] == code + 16, traced, trace[1] );
    CHECK( traced > 3 && (char *)trace[2] > (char *)op_table && (char *)trace[2] < (char *)op_table + 0x1000, trace[2], op_table );
    CHECK( RtlDeleteFunctionTable( func ), 0, 0 );
    found = RtlLookupFunctionEntry( (ULONG64)code + 5, &base, NULL );
    CHECK( !found, found, 0 );
    VirtualFree( code, 0, MEM_RELEASE );
}
#endif

/* GetWriteWatch lists the pages that were written, by the program or by the system, and no others */
static void op_watch( void )
{
    enum { PAGES = 64 };
    char *mem = VirtualAlloc( NULL, PAGES * PAGE, MEM_RESERVE | MEM_COMMIT | MEM_WRITE_WATCH, PAGE_READWRITE ), wrote[PAGES] = {0};
    void *list[PAGES];
    ULONG_PTR count = PAGES;
    HANDLE read, write;
    DWORD size = 0, done;

    CHECK( mem != NULL, 0, 0 );
    if (!mem) return;
    CreatePipe( &read, &write, NULL, 0 );
    for (int round = 0; round < 3; round++)
    {
        int expect = 0;

        for (int i = rnd( 20 ); i; i--)
        {
            int page = rnd( PAGES );

            if (rnd( 4 )) mem[page * PAGE + rnd( PAGE )] = i;
            else
            {
                WriteFile( write, "x", 1, &done, NULL );
                CHECK( ReadFile( read, mem + page * PAGE + rnd( PAGE ), 1, &done, NULL ) && done == 1, page, done );
            }
            wrote[page] = 1;
        }
        for (int i = 0; i < PAGES; i++) expect += wrote[i];
        count = PAGES;
        CHECK( !GetWriteWatch( WRITE_WATCH_FLAG_RESET, mem, PAGES * PAGE, list, &count, &size ) && size == PAGE, size, 0 );
        CHECK( count == expect, count, expect );
        for (int i = 0; i < count; i++) CHECK( wrote[((char *)list[i] - mem) / PAGE], ((char *)list[i] - mem) / PAGE, i );
        memset( wrote, 0, sizeof(wrote) );
    }
    VirtualFree( mem, 0, MEM_RELEASE );
    CloseHandle( read );
    CloseHandle( write );
}

static PVOID (WINAPI *pVirtualAlloc2)( HANDLE, PVOID, SIZE_T, ULONG, ULONG, MEM_EXTENDED_PARAMETER *, ULONG );
static PVOID (WINAPI *pMapViewOfFile3)( HANDLE, HANDLE, PVOID, ULONG64, SIZE_T, ULONG, ULONG, MEM_EXTENDED_PARAMETER *, ULONG );
static BOOL (WINAPI *pUnmapViewOfFile2)( HANDLE, PVOID, ULONG );

/* big pieces given back while the other threads allocate: what was not given back keeps its contents, what was is gone,
 * and committed again it is empty */
static void op_big( void )
{
    SIZE_T pages = 1500 + rnd( 4000 ), from = rnd( pages - 1 ), count = 1 + rnd( pages - from ), gone = 0;
    BOOL top = rnd( 2 );
    char *mem = VirtualAlloc( NULL, pages * PAGE, MEM_RESERVE | MEM_COMMIT | (top ? MEM_TOP_DOWN : 0), PAGE_READWRITE ), *again;
    MEMORY_BASIC_INFORMATION info;
    ULONG_PTR tag = GetCurrentThreadId() * 65537u;

    if (!mem) return;  /* the 32-bit one can be full */
    for (SIZE_T i = 0; i < pages; i++) *(ULONG_PTR *)(mem + i * PAGE) = tag + i;
    CHECK( VirtualFree( mem + from * PAGE, count * PAGE, MEM_DECOMMIT ), from, count );
    for (SIZE_T i = 0; i < pages; i++)
    {
        if (i == from) i += count;
        if (i < pages && *(ULONG_PTR *)(mem + i * PAGE) != tag + i) gone++;
    }
    CHECK( !gone, gone, from );
    CHECK( VirtualQuery( mem + from * PAGE, &info, sizeof(info) ) && info.State == MEM_RESERVE, info.State, from );
    CHECK( info.RegionSize == count * PAGE && info.AllocationBase == mem, info.RegionSize, count * PAGE );
    CHECK( !VirtualFree( mem + PAGE, 0, MEM_RELEASE ) && GetLastError() == ERROR_INVALID_ADDRESS, GetLastError(), 0 );
    if (rnd( 2 ))
    {
        again = VirtualAlloc( mem + from * PAGE, count * PAGE, MEM_COMMIT, PAGE_READWRITE );
        CHECK( again == mem + from * PAGE, again, mem );
        gone = 0;
        if (again) for (SIZE_T i = 0; i < count; i++) if (*(ULONG_PTR *)(again + i * PAGE)) gone++;
        CHECK( !gone, gone, count );
    }
    CHECK( VirtualFree( mem, 0, MEM_RELEASE ), mem, pages );
}

/* two views of one section side by side in a reserved placeholder: a ring buffer, as sound code makes them */
static void op_ring( void )
{
    HANDLE map = CreateFileMappingA( INVALID_HANDLE_VALUE, NULL, PAGE_READWRITE, 0, GRANULE, NULL );
    char *room = pVirtualAlloc2( NULL, NULL, 2 * GRANULE, MEM_RESERVE | MEM_RESERVE_PLACEHOLDER, PAGE_NOACCESS, NULL, 0 ), *one, *two;
    int pos = rnd( GRANULE );

    CHECK( room != NULL, 0, 0 );
    if (!room) { CloseHandle( map ); return; }
    CHECK( VirtualFree( room, GRANULE, MEM_RELEASE | MEM_PRESERVE_PLACEHOLDER ), 0, 0 );
    one = pMapViewOfFile3( map, NULL, room, 0, GRANULE, MEM_REPLACE_PLACEHOLDER, PAGE_READWRITE, NULL, 0 );
    two = pMapViewOfFile3( map, NULL, room + GRANULE, 0, GRANULE, MEM_REPLACE_PLACEHOLDER, PAGE_READWRITE, NULL, 0 );
    CHECK( one == room && two == room + GRANULE, one, two );
    if (one && two)
    {
        one[pos] = 42;
        CHECK( two[pos] == 42, two[pos], pos );
        memset( room + GRANULE - 100, 7, 200 );
        CHECK( one[50] == 7 && two[GRANULE - 50] == 7, one[50], two[GRANULE - 50] );
    }
    if (rnd( 2 ))   /* back to placeholders, joined, and used as plain memory */
    {
        CHECK( pUnmapViewOfFile2( GetCurrentProcess(), one, MEM_PRESERVE_PLACEHOLDER ), 0, 0 );
        CHECK( pUnmapViewOfFile2( GetCurrentProcess(), two, MEM_PRESERVE_PLACEHOLDER ), 0, 0 );
        CHECK( VirtualFree( room, 2 * GRANULE, MEM_RELEASE | MEM_COALESCE_PLACEHOLDERS ), 0, 0 );
        one = pVirtualAlloc2( NULL, room, 2 * GRANULE, MEM_RESERVE | MEM_COMMIT | MEM_REPLACE_PLACEHOLDER, PAGE_READWRITE, NULL, 0 );
        CHECK( one == room, one, room );
        if (one) { CHECK( !one[pos], one[pos], pos ); one[2 * GRANULE - 1] = 1; }
        CHECK( VirtualFree( room, 0, MEM_RELEASE ), 0, 0 );
    }
    else
    {
        CHECK( UnmapViewOfFile( one ), 0, 0 );
        CHECK( UnmapViewOfFile( two ), 0, 0 );
    }
    CloseHandle( map );
}

/* memory that may be thrown away, brought in early or forgotten */
static void op_advise( void )
{
    char *mem = VirtualAlloc( NULL, 16 * GRANULE, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE );
    WIN32_MEMORY_RANGE_ENTRY range = { mem, 16 * GRANULE };
    MEMORY_BASIC_INFORMATION info;
    int pos = rnd( GRANULE );

    CHECK( mem != NULL, 0, 0 );
    if (!mem) return;
    mem[pos] = 1;
    CHECK( PrefetchVirtualMemory( GetCurrentProcess(), 1, &range, 0 ), 0, 0 );
    CHECK( mem[pos] == 1, mem[pos], pos );
    CHECK( VirtualAlloc( mem, GRANULE, MEM_RESET, PAGE_READWRITE ) == mem, 0, 0 );
    CHECK( VirtualFree( mem + GRANULE, GRANULE, MEM_DECOMMIT ), 0, 0 );
    CHECK( VirtualQuery( mem + GRANULE, &info, sizeof(info) ) && info.State == MEM_RESERVE && info.RegionSize == GRANULE, info.State, info.RegionSize );
    CHECK( VirtualAlloc( mem + GRANULE, GRANULE, MEM_COMMIT, PAGE_READWRITE ) == mem + GRANULE && !mem[GRANULE + pos], 0, 0 );
    mem[pos] = 3;
    CHECK( mem[pos] == 3, mem[pos], pos );
    VirtualFree( mem, 0, MEM_RELEASE );
}

/* the system refuses memory it may not touch instead of crashing the program, and changes nothing around it */
static void op_badbuf( void )
{
    char *mem = VirtualAlloc( NULL, 3 * PAGE, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE ), path[MAX_PATH];
    DWORD done = 99, old;
    HANDLE file;
    BOOL ret;

    sprintf( path, "%s\\badbuf", self->dir );
    file = CreateFileA( path, GENERIC_READ | GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, FILE_FLAG_DELETE_ON_CLOSE, NULL );
    memset( mem, 5, 3 * PAGE );
    CHECK( WriteFile( file, mem, 3 * PAGE, &done, NULL ) && done == 3 * PAGE, done, 0 );
    VirtualProtect( mem + PAGE, PAGE, rnd( 2 ) ? PAGE_NOACCESS : PAGE_READONLY, &old );
    SetFilePointer( file, 0, NULL, FILE_BEGIN );
    ret = ReadFile( file, mem + PAGE, 100, &done, NULL );
    CHECK( !ret && GetLastError() == ERROR_NOACCESS, ret, GetLastError() );
    VirtualProtect( mem + PAGE, PAGE, PAGE_NOACCESS, &old );
    ret = WriteFile( file, mem + PAGE, 100, &done, NULL );
    CHECK( !ret && (GetLastError() == ERROR_NOACCESS || GetLastError() == ERROR_INVALID_USER_BUFFER), ret, GetLastError() );
    CHECK( mem[PAGE - 1] == 5 && mem[2 * PAGE] == 5, mem[PAGE - 1], mem[2 * PAGE] );
    CHECK( GetFileSize( file, NULL ) == 3 * PAGE, GetFileSize( file, NULL ), 0 );
    CloseHandle( file );
    VirtualFree( mem, 0, MEM_RELEASE );
}

/* a size that reaches into memory that isn't there: an error, and the thread goes on */
static void op_badsize( void )
{
    static LONG count;
    SIZE_T good = PAGE * (1 + rnd( 20 )), start = rnd( 2 ) ? rnd( 100 ) : rnd( good ), size = good - start + 1 + rnd( PAGE );
    char *mem = VirtualAlloc( NULL, good + PAGE, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE ), name[60];
    DWORD done = 99, value = GetTickCount(), back = 0, mode, old;
    HANDLE server, client;
    LONG err;
    HKEY key;
    BOOL ret;

    memset( mem, 'a', good + PAGE );
    VirtualProtect( mem + good, PAGE, PAGE_NOACCESS, &old );

    sprintf( name, "Software\\sp-memstorm-%lu-%lu", GetCurrentProcessId(), GetCurrentThreadId() );
    CHECK( !(err = RegCreateKeyA( HKEY_CURRENT_USER, name, &key )), err, 0 );
    err = RegSetValueExA( key, "bad", 0, REG_BINARY, (BYTE *)mem + start, size );
    CHECK( err == ERROR_NOACCESS, err, size );
    CHECK( !(err = RegSetValueExA( key, "good", 0, REG_BINARY, (BYTE *)mem + start, good - start )), err, size );
    CHECK( !(err = RegSetValueExA( key, "v", 0, REG_DWORD, (BYTE *)&value, 4 )), err, 0 );
    done = 4;
    CHECK( !(err = RegQueryValueExA( key, "v", NULL, NULL, (BYTE *)&back, &done )) && back == value, err, back );
    CHECK( RegQueryValueExA( key, "bad", NULL, NULL, NULL, &done ) == ERROR_FILE_NOT_FOUND, 0, 0 );
    RegCloseKey( key );
    RegDeleteKeyA( HKEY_CURRENT_USER, name );

    sprintf( name, "\\\\.\\pipe\\sp-memstorm-%lu-%lu", GetCurrentProcessId(), InterlockedIncrement( &count ) );
    server = CreateNamedPipeA( name, PIPE_ACCESS_DUPLEX, PIPE_TYPE_MESSAGE | PIPE_READMODE_MESSAGE, 1, 0x40000, 0x40000, 0, NULL );
    client = CreateFileA( name, GENERIC_READ | GENERIC_WRITE, 0, NULL, OPEN_EXISTING, 0, NULL );
    ret = WriteFile( client, mem + start, size, &done, NULL );
    CHECK( !ret && (GetLastError() == ERROR_NOACCESS || GetLastError() == ERROR_INVALID_USER_BUFFER), GetLastError(), size );
    mode = PIPE_READMODE_MESSAGE;
    CHECK( SetNamedPipeHandleState( client, &mode, NULL, NULL ), 0, 0 );
    ret = TransactNamedPipe( client, mem + start, size, &back, 4, &done, NULL );
    CHECK( !ret && (GetLastError() == ERROR_NOACCESS || GetLastError() == ERROR_INVALID_USER_BUFFER), GetLastError(), size );
    CHECK( WriteFile( client, &value, 4, &done, NULL ) && done == 4, done, 0 );
    CHECK( ReadFile( server, &back, 4, &done, NULL ) && done == 4 && back == value, done, back );
    CloseHandle( client );
    CloseHandle( server );
    VirtualFree( mem, 0, MEM_RELEASE );
}

static HANDLE lock_file;
static LONG lock_owner[4];

/* A program file that is cut off or has wrong numbers in its headers, as after a download that broke: every call says
 * something, right or wrong, and nothing else suffers. */
static void op_badimage( void )
{
    static const DWORD odd[] = { 0, 1, 0x7f, 0xffff, 0x10000, 0x7fffffff, 0x80000000, 0xfffffff0, 0xffffffff };
    static BYTE *good;
    static DWORD good_size;
    static LONG once, ready;
    DWORD done, size, start, end, value;
    char path[MAX_PATH], *view;
    IMAGE_NT_HEADERS *nt;
    HANDLE file, map;
    HMODULE module;
    BYTE *data;

    if (!InterlockedExchange( &once, 1 ))
    {
        GetSystemDirectoryA( path, MAX_PATH );
        strcat( path, "\\version.dll" );
        file = CreateFileA( path, GENERIC_READ, FILE_SHARE_READ, NULL, OPEN_EXISTING, 0, 0 );
        good_size = GetFileSize( file, NULL );
        good = malloc( good_size );
        CHECK( ReadFile( file, good, good_size, &done, NULL ) && done == good_size, done, good_size );
        CloseHandle( file );
        InterlockedExchange( &ready, 1 );
    }
    while (!ready) Sleep( 1 );

    data = malloc( good_size );
    memcpy( data, good, good_size );
    nt = (IMAGE_NT_HEADERS *)(data + ((IMAGE_DOS_HEADER *)data)->e_lfanew);
    start = (BYTE *)nt - data;
    end = (BYTE *)(IMAGE_FIRST_SECTION( nt ) + nt->FileHeader.NumberOfSections) - data;
    size = good_size;
    switch (rnd( 4 ))
    {
    case 0:
        size = rnd( 2 ) ? rnd( good_size ) : rnd( 0x600 );
        break;
    case 1:
        value = rnd( 2 ) ? odd[rnd( ARRAYSIZE(odd) )] : rnd( 2 ) ? good_size - rnd( 200 ) : (DWORD)-1 - rnd( 0x1000 );
        memcpy( data + 0x3c, &value, 4 );
        break;
    default:
        for (int i = 0, n = 1 + rnd( 4 ); i < n; i++)
        {
            value = rnd( 2 ) ? odd[rnd( ARRAYSIZE(odd) )] : rnd( 2 ) ? rnd( good_size * 2 ) : rnd( 0x7fffffff ) * 2;
            memcpy( data + start + rnd( (end - start) / 4 ) * 4, &value, 4 );
        }
        break;
    }

    sprintf( path, "%s\\bad.dll", self->dir );
    file = CreateFileA( path, GENERIC_READ | GENERIC_WRITE, FILE_SHARE_READ, NULL, CREATE_ALWAYS, 0, 0 );
    CHECK( file != INVALID_HANDLE_VALUE && WriteFile( file, data, size, &done, NULL ) && done == size, done, size );
    CloseHandle( file );
    free( data );

    file = CreateFileA( path, GENERIC_READ, FILE_SHARE_READ, NULL, OPEN_EXISTING, 0, 0 );
    if ((map = CreateFileMappingA( file, NULL, PAGE_READONLY | SEC_IMAGE, 0, 0, NULL )))
    {
        if ((view = MapViewOfFile( map, FILE_MAP_READ, 0, 0, 0 )))
        {
            MEMORY_BASIC_INFORMATION info;
            CHECK( VirtualQuery( view, &info, sizeof(info) ) && info.AllocationBase == view && info.Type == MEM_IMAGE, info.Type, 0 );
            CHECK( UnmapViewOfFile( view ), 0, 0 );
        }
        CloseHandle( map );
    }
    CloseHandle( file );
    if ((size = GetFileVersionInfoSizeA( path, &done )))
    {
        data = malloc( size );
        GetFileVersionInfoA( path, 0, size, data );
        free( data );
    }
    if ((module = LoadLibraryExA( path, NULL, rnd( 2 ) ? LOAD_LIBRARY_AS_DATAFILE : LOAD_LIBRARY_AS_IMAGE_RESOURCE )))
    {
        HRSRC res = FindResourceA( module, MAKEINTRESOURCEA( 1 ), RT_VERSION );
        if (res) LockResource( LoadResource( module, res ) );
        FreeLibrary( module );
    }
    CHECK( DeleteFileA( path ), 0, 0 );
}

/* one owner at a time for a locked piece of a file; a second handle waits, fails at once or is told by its event */
static void op_lockfile( void )
{
    int piece = rnd( 4 ), how = rnd( 3 );
    OVERLAPPED ov = { .Offset = piece * 100 };
    HANDLE file, event = CreateEventW( NULL, TRUE, FALSE, NULL );
    char path[MAX_PATH];
    DWORD done;
    BOOL ret;

    GetFinalPathNameByHandleA( lock_file, path, sizeof(path), 0 );
    file = CreateFileA( path, GENERIC_READ | GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, NULL,
                        OPEN_EXISTING, how == 2 ? FILE_FLAG_OVERLAPPED : 0, NULL );
    CHECK( file != INVALID_HANDLE_VALUE, 0, 0 );
    if (file == INVALID_HANDLE_VALUE) return;
    ov.hEvent = event;
    ret = LockFileEx( file, LOCKFILE_EXCLUSIVE_LOCK | (how == 1 ? LOCKFILE_FAIL_IMMEDIATELY : 0), 0, 100, 0, &ov );
    if (!ret && how == 1) CHECK( GetLastError() == ERROR_LOCK_VIOLATION || GetLastError() == ERROR_IO_PENDING, how, 0 );
    if (!ret && how == 2)
    {
        CHECK( GetLastError() == ERROR_IO_PENDING, how, 0 );
        ret = GetOverlappedResult( file, &ov, &done, TRUE );
    }
    if (how != 1) CHECK( ret, how, piece );
    if (ret)
    {
        LONG was = InterlockedCompareExchange( &lock_owner[piece], self->id + 1, 0 );

        CHECK( !was, was, piece );
        if (rnd( 2 )) SwitchToThread();
        InterlockedExchange( &lock_owner[piece], 0 );
        ov.Offset = piece * 100;
        if (rnd( 4 )) CHECK( UnlockFileEx( file, 0, 100, 0, &ov ), piece, how );
    }
    CloseHandle( file );   /* lets go of what is still locked */
    CloseHandle( event );
}

/* pages read and written piece by piece, without the cache */
static void op_scatter( void )
{
    enum { N = 8 };
    FILE_SEGMENT_ELEMENT pieces[N + 1] = {0};
    char *mem = VirtualAlloc( NULL, 2 * N * PAGE, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE ), path[MAX_PATH];
    OVERLAPPED ov = {0};
    HANDLE file;
    DWORD done = 0;
    BOOL ret;

    sprintf( path, "%s\\scatter", self->dir );
    file = CreateFileA( path, GENERIC_READ | GENERIC_WRITE, 0, NULL, CREATE_ALWAYS,
                        FILE_FLAG_DELETE_ON_CLOSE | FILE_FLAG_NO_BUFFERING | FILE_FLAG_OVERLAPPED, NULL );
    ov.hEvent = CreateEventW( NULL, TRUE, FALSE, NULL );
    for (int i = 0; i < N; i++) { memset( mem + i * PAGE, i + 1, PAGE ); pieces[i].Buffer = PtrToPtr64( mem + (N - 1 - i) * PAGE ); }
    ret = WriteFileGather( file, pieces, N * PAGE, NULL, &ov );
    CHECK( ret || GetLastError() == ERROR_IO_PENDING, ret, 0 );
    CHECK( GetOverlappedResult( file, &ov, &done, TRUE ) && done == N * PAGE, done, 0 );
    for (int i = 0; i < N; i++) pieces[i].Buffer = PtrToPtr64( mem + (N + i) * PAGE );
    ret = ReadFileScatter( file, pieces, N * PAGE, NULL, &ov );
    CHECK( ret || GetLastError() == ERROR_IO_PENDING, ret, 0 );
    CHECK( GetOverlappedResult( file, &ov, &done, TRUE ) && done == N * PAGE, done, 0 );
    for (int i = 0; i < N; i++) CHECK( mem[(N + i) * PAGE + rnd( PAGE )] == N - i, i, mem[(N + i) * PAGE] );
    CloseHandle( file );
    CloseHandle( ov.hEvent );
    VirtualFree( mem, 0, MEM_RELEASE );
}

static void put( const char *path, const char *text )
{
    HANDLE file = CreateFileA( path, GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, 0, NULL );
    DWORD done;

    CHECK( file != INVALID_HANDLE_VALUE && WriteFile( file, text, strlen( text ), &done, NULL ), 0, 0 );
    CloseHandle( file );
}

static int is( const char *path, const char *text )
{
    HANDLE file = CreateFileA( path, GENERIC_READ, 7, NULL, OPEN_EXISTING, 0, NULL );
    char got[32] = "";
    DWORD done;

    if (file == INVALID_HANDLE_VALUE) return 0;
    ReadFile( file, got, sizeof(got) - 1, &done, NULL );
    CloseHandle( file );
    return !strcmp( got, text );
}

/* files that change their name, take the place of others, go away with their last handle */
static void op_rename( void )
{
    char a[MAX_PATH], b[MAX_PATH], c[MAX_PATH], name[MAX_PATH], buffer[sizeof(FILE_RENAME_INFO) + MAX_PATH * sizeof(WCHAR)] = {0};
    FILE_RENAME_INFO *rename = (FILE_RENAME_INFO *)buffer;
    FILE_DISPOSITION_INFO gone = { TRUE };
    BY_HANDLE_FILE_INFORMATION info;
    HANDLE file, other;

    sprintf( a, "%s\\old", self->dir );
    sprintf( b, "%s\\new name", self->dir );
    sprintf( c, "%s\\kept", self->dir );
    put( a, "one" );
    put( b, "two" );
    CHECK( !MoveFileExA( a, b, 0 ) && GetLastError() == ERROR_ALREADY_EXISTS, 0, 0 );
    CHECK( ReplaceFileA( b, a, c, 0, NULL, NULL ), 0, 0 );
    CHECK( is( b, "one" ) && is( c, "two" ) && GetFileAttributesA( a ) == INVALID_FILE_ATTRIBUTES, 0, 0 );

    file = CreateFileA( b, GENERIC_READ | DELETE, 7, NULL, OPEN_EXISTING, 0, NULL );
    rename->ReplaceIfExists = TRUE;
    rename->FileNameLength = MultiByteToWideChar( CP_ACP, 0, c, -1, rename->FileName, MAX_PATH ) * sizeof(WCHAR) - sizeof(WCHAR);
    CHECK( SetFileInformationByHandle( file, FileRenameInfo, rename, sizeof(buffer) ), 0, 0 );
    CHECK( is( c, "one" ) && !is( b, "one" ), 0, 0 );
    CHECK( GetFinalPathNameByHandleA( file, name, sizeof(name), 0 ) && strlen( name ) > 5 && !strcmp( name + strlen( name ) - 5, "\\kept" ), 0, 0 );
    CHECK( CreateHardLinkA( a, c, NULL ), 0, 0 );
    CHECK( GetFileInformationByHandle( file, &info ) && info.nNumberOfLinks == 2, info.nNumberOfLinks, 0 );
    CHECK( SetFileInformationByHandle( file, FileDispositionInfo, &gone, sizeof(gone) ), 0, 0 );
    CloseHandle( file );
    CHECK( GetFileAttributesA( c ) == INVALID_FILE_ATTRIBUTES && is( a, "one" ), 0, 0 );

    file = CreateFileA( a, GENERIC_READ | DELETE, 7, NULL, OPEN_EXISTING, FILE_FLAG_DELETE_ON_CLOSE, NULL );
    other = CreateFileA( a, GENERIC_READ, 7, NULL, OPEN_EXISTING, 0, NULL );
    CHECK( file != INVALID_HANDLE_VALUE && other != INVALID_HANDLE_VALUE, 0, 0 );
    CHECK( CreateFileA( a, GENERIC_READ, 3, NULL, OPEN_EXISTING, 0, NULL ) == INVALID_HANDLE_VALUE && GetLastError() == ERROR_SHARING_VIOLATION, 0, 0 );
    CloseHandle( file );
    CloseHandle( other );
    CHECK( GetFileAttributesA( a ) == INVALID_FILE_ATTRIBUTES, 0, 0 );
}

static char list_dir[MAX_PATH];
enum { KEPT = 150 };

/* the files that stay in a folder are listed once each while others come and go */
/* a folder that is gone by the time somebody wants to know what is in it */
static void op_gone( void )
{
    char path[MAX_PATH], info[4096];
    WIN32_FIND_DATAA data;
    HANDLE dir, find;

    sprintf( path, "%s\\gone", self->dir );
    CHECK( CreateDirectoryA( path, NULL ), 0, 0 );
    dir = CreateFileA( path, FILE_LIST_DIRECTORY, 7, NULL, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, 0 );
    CHECK( dir != INVALID_HANDLE_VALUE, 0, 0 );
    CHECK( RemoveDirectoryA( path ), 0, 0 );
    GetFileInformationByHandleEx( dir, FileIdBothDirectoryRestartInfo, info, sizeof(info) );  /* must only come back */
    GetFileInformationByHandleEx( dir, FileIdBothDirectoryInfo, info, sizeof(info) );
    CloseHandle( dir );
    sprintf( path, "%s\\*", self->dir );
    find = FindFirstFileA( path, &data );  /* and so must every other listing */
    CHECK( find != INVALID_HANDLE_VALUE, 0, 0 );
    FindClose( find );
}

/* a folder that isn't empty doesn't become so by asking twice, and a lock that isn't there can't be taken off */
static void op_notempty( void )
{
    FILE_DISPOSITION_INFO gone = { TRUE };
    char path[MAX_PATH], inside[MAX_PATH + 10];
    HANDLE dir, file;

    sprintf( path, "%s\\full", self->dir );
    CHECK( CreateDirectoryA( path, NULL ), 0, 0 );
    sprintf( inside, "%s\\file", path );
    put( inside, "x" );
    dir = CreateFileA( path, DELETE | FILE_LIST_DIRECTORY, 7, NULL, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, 0 );
    CHECK( dir != INVALID_HANDLE_VALUE, 0, 0 );
    for (int i = 0; i < 3; i++)
        CHECK( !SetFileInformationByHandle( dir, FileDispositionInfo, &gone, sizeof(gone) ) && GetLastError() == ERROR_DIR_NOT_EMPTY, i, GetLastError() );
    file = CreateFileA( inside, GENERIC_READ, 7, NULL, OPEN_EXISTING, 0, 0 );
    CHECK( file != INVALID_HANDLE_VALUE, 0, 0 );
    CHECK( !UnlockFile( file, rnd( 100 ), 0, 1 + rnd( 100 ), 0 ) && GetLastError() == ERROR_NOT_LOCKED, GetLastError(), 0 );
    CloseHandle( file );
    CHECK( DeleteFileA( inside ), 0, 0 );
    CHECK( SetFileInformationByHandle( dir, FileDispositionInfo, &gone, sizeof(gone) ), 0, 0 );
    CloseHandle( dir );
    CHECK( GetFileAttributesA( path ) == INVALID_FILE_ATTRIBUTES, 0, 0 );
}

static void op_list( void )
{
    char path[MAX_PATH], seen[KEPT] = {0};
    WIN32_FIND_DATAA data;
    HANDLE find;
    int count = 0;

    sprintf( path, "%s\\new-%d-%d", list_dir, self->id, rnd( 5 ));
    if (rnd( 2 )) put( path, "x" );
    else DeleteFileA( path );
    sprintf( path, "%s\\%s", list_dir, rnd( 2 ) ? "*" : "kept-*" );
    find = FindFirstFileExA( path, rnd( 2 ) ? FindExInfoBasic : FindExInfoStandard, &data, FindExSearchNameMatch, NULL,
                             rnd( 2 ) ? FIND_FIRST_EX_LARGE_FETCH : 0 );
    CHECK( find != INVALID_HANDLE_VALUE, 0, 0 );
    if (find == INVALID_HANDLE_VALUE) return;
    do
    {
        int n;

        if (strncmp( data.cFileName, "kept-", 5 )) continue;
        n = atoi( data.cFileName + 5 );
        CHECK( n < KEPT && !seen[n] && data.nFileSizeLow == n, n, data.nFileSizeLow );
        seen[n % KEPT] = 1;
        count++;
    } while (FindNextFileA( find, &data ));
    CHECK( GetLastError() == ERROR_NO_MORE_FILES && count == KEPT, count, KEPT );
    FindClose( find );
}

HRESULT WINAPI SetThreadDescription( HANDLE, const WCHAR * );
HRESULT WINAPI GetThreadDescription( HANDLE, WCHAR ** );

/* what a thread says about itself */
static void op_self( void )
{
    WCHAR name[32], *got = NULL;
    FILETIME made, ended, kernel, user, again;
    PROCESSOR_NUMBER ideal;
    DWORD_PTR process, system;
    HANDLE thread = OpenThread( THREAD_ALL_ACCESS, FALSE, GetCurrentThreadId() );
    int cpu = GetCurrentProcessorNumber();

    CHECK( thread != NULL && GetThreadId( thread ) == GetCurrentThreadId(), 0, 0 );
    swprintf( name, 32, L"storm %u", rnd( 1000 ));
    CHECK( SetThreadDescription( thread, name ) >= 0 && GetThreadDescription( thread, &got ) >= 0 && got && !wcscmp( got, name ), 0, 0 );
    LocalFree( got );
    CHECK( SetThreadPriority( thread, THREAD_PRIORITY_ABOVE_NORMAL ) && GetThreadPriority( thread ) == THREAD_PRIORITY_ABOVE_NORMAL, 0, 0 );
    CHECK( SetThreadPriority( thread, THREAD_PRIORITY_NORMAL ) && !GetThreadPriority( thread ), 0, 0 );
    CHECK( GetProcessAffinityMask( GetCurrentProcess(), &process, &system ) && process, process, system );
    CHECK( cpu < 64 && (system >> cpu & 1), cpu, system );
    CHECK( SetThreadAffinityMask( thread, process ), process, 0 );
    CHECK( GetThreadIdealProcessorEx( thread, &ideal ), ideal.Number, 0 );
    CHECK( GetThreadTimes( thread, &made, &ended, &kernel, &user ) && GetThreadTimes( thread, &again, &ended, &kernel, &user ) &&
           !CompareFileTime( &made, &again ), 0, 0 );
    CloseHandle( thread );
}

static void CALLBACK special( ULONG_PTR arg ) { ++*(volatile int *)arg; }

/* APCs come once each, at the latest with an alertable wait (Wine keeps a special one until then too: known) */
static void op_apc2( void )
{
    static BOOL (WINAPI *queue)( PAPCFUNC, HANDLE, ULONG_PTR, int );
    volatile int plain = 0, hit = 0, both;

    if (!queue) queue = (void *)GetProcAddress( GetModuleHandleA( "kernel32" ), "QueueUserAPC2" );
    if (!queue) return;
    QueueUserAPC( special, GetCurrentThread(), (ULONG_PTR)&plain );
    both = queue( special, GetCurrentThread(), (ULONG_PTR)&hit, 1 );   /* not for 32-bit programs */
    CHECK( !plain, plain, 0 );
    CHECK( SleepEx( 0, TRUE ) == WAIT_IO_COMPLETION && plain == 1 && hit == both, plain, hit );
}

/* a wait on 64 objects gives the first one that is ready, and takes only that; a wait for all takes all or none */
static void op_many( void )
{
    HANDLE objects[64];
    int kind[64], first = 64, count = 2 + rnd( 63 ), ready = 0, alertable = rnd( 2 );
    DWORD ret;

    for (int i = 0; i < count; i++)
    {
        BOOL set = !rnd( 20 );

        kind[i] = rnd( 4 );
        if (kind[i] == 0) objects[i] = CreateEventW( NULL, FALSE, set, NULL );
        if (kind[i] == 1) objects[i] = CreateEventW( NULL, TRUE, set, NULL );
        if (kind[i] == 2) objects[i] = CreateSemaphoreW( NULL, set, 5, NULL );
        if (kind[i] == 3) { objects[i] = CreateMutexW( NULL, FALSE, NULL ); set = TRUE; }   /* nobody has it */
        ready += set;
        if (set && first == 64) first = i;
    }
    ret = WaitForMultipleObjectsEx( count, objects, TRUE, rnd( 2 ), alertable );
    CHECK( ret == (ready == count ? 0 : WAIT_TIMEOUT), ret, ready );
    if (ready < count)
    {
        ret = WaitForMultipleObjectsEx( count, objects, FALSE, rnd( 2 ), alertable );
        CHECK( ret == (first < 64 ? first : WAIT_TIMEOUT), ret, first );
        if (first < 64)
        {
            ret = WaitForSingleObject( objects[first], 0 );
            CHECK( ret == (kind[first] == 1 || kind[first] == 3 ? 0 : WAIT_TIMEOUT), ret, kind[first] );
        }
    }
    for (int i = 0; i < count; i++) CloseHandle( objects[i] );
}

static const struct storm_op ops[] =
{
    { "regs", op_regs }, { "step", op_step }, { "overflow", op_overflow }, { "lost", op_lost }, { "codegen", op_codegen },
#ifdef __x86_64__
    { "table", op_table },
#endif
    { "watch", op_watch }, { "ring", op_ring }, { "big", op_big }, { "advise", op_advise }, { "badbuf", op_badbuf }, { "badsize", op_badsize }, { "badimage", op_badimage }, { "lockfile", op_lockfile },
    { "scatter", op_scatter }, { "rename", op_rename }, { "list", op_list }, { "gone", op_gone }, { "notempty", op_notempty }, { "self", op_self }, { "apc2", op_apc2 }, { "many", op_many },
};

int main( int argc, char **argv )
{
    HMODULE base = LoadLibraryA( "kernelbase" );
    char temp[MAX_PATH - 40], path[MAX_PATH], text[KEPT + 1];

    SetErrorMode( SEM_NOGPFAULTERRORBOX | SEM_FAILCRITICALERRORS );
    AddVectoredExceptionHandler( TRUE, handler );
    if (argc > 1 && !strcmp( argv[1], "lost" ))
    {
        CloseHandle( CreateThread( NULL, 0, lost_thread, NULL, 0, NULL ));
        Sleep( 5000 );
        return 1;
    }
    pVirtualAlloc2 = (void *)GetProcAddress( base, "VirtualAlloc2" );
    pMapViewOfFile3 = (void *)GetProcAddress( base, "MapViewOfFile3" );
    pUnmapViewOfFile2 = (void *)GetProcAddress( base, "UnmapViewOfFile2" );
    self = &states[0];
    GetTempPathA( sizeof(temp), temp );
    sprintf( path, "%smemstorm-lock-%lu", temp, GetCurrentProcessId() );
    lock_file = CreateFileA( path, GENERIC_READ | GENERIC_WRITE | DELETE, 7, NULL, CREATE_ALWAYS, FILE_FLAG_DELETE_ON_CLOSE, NULL );
    sprintf( list_dir, "%smemstorm-%lu", temp, GetCurrentProcessId() );
    CreateDirectoryA( list_dir, NULL );
    memset( text, 'k', KEPT );
    for (int i = KEPT - 1; i >= 0; i--)
    {
        text[i] = 0;
        sprintf( path, "%s\\kept-%d", list_dir, i );
        put( path, text );
    }
    storm( argc, argv, ops, ARRAYSIZE(ops) );
}
