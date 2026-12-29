/* C++ errors that are kept and thrown again, what std::exception_ptr, std::future and the parallel tasks of Visual C++ do. Every
 * object that was made has to be destroyed exactly once, and a caught one has to be whole. Made for silver_error_twice.
 * The program is built the Microsoft way without any Microsoft file: clang makes the same tables as cl.exe, and the functions
 * behind them are looked up in the runtime that is asked for, so one program tries all of them.
 *
 * sp-cxxerror [msvcr100|msvcr110|msvcr120|msvcp140]...: exit code 0 = fine, 1 = something was wrong
 * Build, <mingw> is /usr/x86_64-w64-mingw32/lib (or i686):
 *   clang --target=x86_64-pc-windows-msvc -fms-compatibility-version=19.20 -O1 -fexceptions -fcxx-exceptions -c sp-cxxerror.cpp -o sp-cxxerror.obj
 *   lld-link /subsystem:console /entry:mainCRTStartup /safeseh:no /out:sp-cxxerror.exe sp-cxxerror.obj <mingw>/libkernel32.a <mingw>/libmsvcrt.a
 */
#define IMPORT extern "C" __declspec(dllimport)
IMPORT int __cdecl printf( const char *, ... );
IMPORT int __cdecl strcmp( const char *, const char * );
IMPORT int __cdecl __getmainargs( int *, char ***, char ***, int, int * );
IMPORT void __cdecl exit( int );
IMPORT void *__stdcall GetProcessHeap();
IMPORT void *__stdcall HeapAlloc( void *, unsigned int, size_t );
IMPORT int __stdcall HeapValidate( void *, unsigned int, const void * );
IMPORT void *__stdcall LoadLibraryA( const char * );
IMPORT void *__stdcall GetProcAddress( void *, const char * );

/* the two functions that the compiler calls by itself */
extern "C" { void *real_handler, *real_throw; }
#ifdef _WIN64
#define PTR "PEA"
#define CPTR "PEB"
__asm__( ".globl __CxxFrameHandler3\n__CxxFrameHandler3: jmp *real_handler(%rip)\n"
         ".globl _CxxThrowException\n_CxxThrowException: jmp *real_throw(%rip)\n" );
#else
#define PTR "PA"
#define CPTR "PB"
__asm__( ".globl ___CxxFrameHandler3\n___CxxFrameHandler3: jmp *_real_handler\n"
         ".globl __CxxThrowException@8\n__CxxThrowException@8: jmp *_real_throw\n" );
#endif
extern "C" void __std_terminate() { printf( "WRONG std::terminate\n" ); exit( 1 ); }
extern "C" { extern const void *const type_info_table[2]; const void *const type_info_table[2] __asm__( "??_7type_info@@6B@" ) = { 0, 0 }; }
extern "C" int _fltused = 1;

static void (__cdecl *ptr_create)( void * );
static void (__cdecl *ptr_destroy)( void * );
static void (__cdecl *ptr_copy)( void *, const void * );
static void (__cdecl *ptr_assign)( void *, const void * );
static void (__cdecl *ptr_current)( void * );
static void (__cdecl *ptr_rethrow)( const void * );

struct exception_ptr
{
    void *data[2];
    exception_ptr() { ptr_create( this ); }
    exception_ptr( const exception_ptr &other ) { ptr_copy( this, &other ); }
    ~exception_ptr() { ptr_destroy( this ); }
    exception_ptr &operator=( const exception_ptr &other ) { ptr_assign( this, &other ); return *this; }
};
static void (__cdecl *future_rethrow)( exception_ptr );  /* only in msvcp140 */

static exception_ptr current()
{
    exception_ptr ret;
    ptr_current( &ret );
    return ret;
}

static int made, destroyed, twice, broken, wrong;

struct error
{
    enum { WHOLE = 0x600d };
    int *data;  /* never freed, so that a second time is seen */

    void make( int value ) { data = (int *)HeapAlloc( GetProcessHeap(), 0, 2 * sizeof(int) ); data[0] = value; data[1] = WHOLE; made++; }
    error( int value ) { make( value ); }
    error( const error &other ) { make( other.data[0] ); if (other.data[1] != WHOLE) broken++; }
    ~error() { if (data[1] == WHOLE) { data[1] = 0; destroyed++; } else twice++; }
    void check() const { if (data[0] != 7 || data[1] != WHOLE) broken++; }
};

static void begin() { made = destroyed = twice = broken = 0; }

static void end( const char *what )
{
    bool ok = made == destroyed && !twice && !broken;

    printf( "%s %s: %d made, %d destroyed, %d twice, %d broken\n", ok ? "ok   " : "WRONG", what, made, destroyed, twice, broken );
    if (!ok) wrong++;
}

static exception_ptr keep( int value )
{
    try { throw error( value ); }
    catch (...) { return current(); }
}

static void throw_again( int times )
{
    exception_ptr ptr = keep( 7 );

    for (int i = 0; i < times; i++)
    {
        try { ptr_rethrow( &ptr ); }
        catch (error &e) { e.check(); }
    }
}

static void assign()
{
    exception_ptr first = keep( 7 ), second = keep( 8 ), third = keep( 9 );
    exception_ptr &same = first;

    second = first;
    third = second;
    first = same;
    second = keep( 7 );
    try { ptr_rethrow( &first ); }
    catch (error &e) { e.check(); }
}

static void futures()
{
    exception_ptr ptr = keep( 7 );

    for (int i = 0; i < 3; i++)
    {
        try { future_rethrow( ptr ); }
        catch (error e) { e.check(); }
    }
}

static void nested()
{
    exception_ptr outer = keep( 7 );

    try { ptr_rethrow( &outer ); }
    catch (error &e)
    {
        exception_ptr again = current();
        try { ptr_rethrow( &again ); }
        catch (error &inner) { inner.check(); }
        e.check();
    }
}

static void simple()
{
    exception_ptr ptr;
    int bad = 0;

    try { throw 42; } catch (...) { ptr = current(); }
    try { ptr_rethrow( &ptr ); } catch (int i) { bad += i != 42; } catch (...) { bad++; }
    try { throw "text"; } catch (...) { ptr = current(); }
    try { ptr_rethrow( &ptr ); } catch (const char *text) { bad += !!strcmp( text, "text" ); } catch (...) { bad++; }
    printf( "%s int and text\n", bad ? "WRONG" : "ok   " );
    wrong += bad;
}

static void *get( void *module, const char *name )
{
    void *ret = GetProcAddress( module, name );
    if (!ret) printf( "no %s\n", name );
    return ret;
}

static bool load( const char *name )
{
    bool is_140 = !strcmp( name, "msvcp140" );
    void *functions = LoadLibraryA( name ), *runtime = is_140 ? LoadLibraryA( "vcruntime140" ) : functions;

    if (!functions || !runtime) return false;
    real_handler = get( runtime, "__CxxFrameHandler3" );
    real_throw = get( runtime, "_CxxThrowException" );
    *(void **)&ptr_create = get( functions, "?__ExceptionPtrCreate@@YAX" PTR "X@Z" );
    *(void **)&ptr_destroy = get( functions, "?__ExceptionPtrDestroy@@YAX" PTR "X@Z" );
    *(void **)&ptr_copy = get( functions, "?__ExceptionPtrCopy@@YAX" PTR "X" CPTR "X@Z" );
    *(void **)&ptr_assign = get( functions, "?__ExceptionPtrAssign@@YAX" PTR "X" CPTR "X@Z" );
    *(void **)&ptr_current = get( functions, "?__ExceptionPtrCurrentException@@YAX" PTR "X@Z" );
    *(void **)&ptr_rethrow = get( functions, "?__ExceptionPtrRethrow@@YAX" CPTR "X@Z" );
    *(void **)&future_rethrow = is_140 ? get( functions, "?_Rethrow_future_exception@std@@YAXVexception_ptr@1@@Z" ) : nullptr;
    return ptr_create && ptr_destroy && ptr_copy && ptr_assign && ptr_current && ptr_rethrow && real_handler && real_throw;
}

extern "C" int mainCRTStartup()
{
    static const char *all[] = { "sp-cxxerror", "msvcr100", "msvcr110", "msvcr120", "msvcp140" };
    int argc, mode = 0;
    char **argv, **env;

    __getmainargs( &argc, &argv, &env, 0, &mode );
    if (argc < 2) { argc = 5; argv = (char **)all; }
    for (int i = 1; i < argc; i++)
    {
        printf( "%s:\n", argv[i] );
        if (!load( argv[i] )) { wrong++; continue; }
        begin(); throw_again( 0 ); end( "kept" );
        begin(); throw_again( 1 ); end( "thrown again" );
        begin(); throw_again( 3 ); end( "thrown again 3 times" );
        begin(); assign(); end( "assigned" );
        begin(); nested(); end( "thrown again while it is caught" );
        if (future_rethrow) { begin(); futures(); end( "std::future" ); }
        simple();
    }
    if (!HeapValidate( GetProcessHeap(), 0, nullptr )) { printf( "WRONG the heap is broken\n" ); wrong++; }
    exit( wrong ? 1 : 0 );
    return 0;
}
