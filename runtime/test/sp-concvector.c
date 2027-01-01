/* sp-concvector: Concurrency::concurrent_vector of concrt140.dll (games bring programs that use it) grown, copied, assigned
 * and resized for eight element sizes. Nobody may touch anything outside the memory that the allocator gave out, and every
 * element has to be where it belongs. 64-bit only. Exit code 0 = fine.
 * Build: x86_64-w64-mingw32-gcc -O2 -Wall -static -o sp-concvector.exe sp-concvector.c
 */
#include <windows.h>
#include <stdio.h>

enum { FENCE = 0x20000 };

typedef struct vec
{
    void *(__cdecl *allocator)( struct vec *, size_t );
    void *storage[3];
    size_t first_block, size;
    void **segment;
} vec;
typedef void (__cdecl *clear_func)( void *, size_t );
typedef void (__cdecl *copy_func)( void *, const void *, size_t );

static struct { BYTE *p; size_t size; } blocks[200];
static size_t element;  /* its size */
static int nblocks, outside, wrong;

static void *__cdecl allocate( vec *v, size_t count )
{
    BYTE *p = VirtualAlloc( NULL, count * element + FENCE, MEM_COMMIT, PAGE_READWRITE );

    memset( p + count * element, 0xee, FENCE );
    blocks[nblocks].p = p;
    blocks[nblocks++].size = count * element;
    return p;
}

static BOOL ours( const void *p, size_t count )
{
    for (int i = 0; i < nblocks; i++)
        if ((const BYTE *)p >= blocks[i].p && (const BYTE *)p + count * element <= blocks[i].p + blocks[i].size) return TRUE;
    return FALSE;
}

static void __cdecl clear( void *p, size_t count )
{
    if (ours( p, count )) memset( p, 0, count * element );
    else outside++;
}

static void __cdecl copy( void *to, const void *from, size_t count )
{
    if (ours( to, count ) && ours( from, count )) memcpy( to, from, count * element );
    else outside++;
}

static void __cdecl fill( void *to, const void *value, size_t count )
{
    if (!ours( to, count )) outside++;
    else for (size_t i = 0; i < count; i++) memcpy( (BYTE *)to + i * element, value, element );
}

static void check_fences( void )
{
    for (int i = 0; i < nblocks; i++)
        for (size_t k = 0; k < FENCE; k++)
            if (blocks[i].p[blocks[i].size + k] != 0xee)
            {
                printf( "WRONG element size %u: written %u bytes behind a block of %u\n", (UINT)element, (UINT)k, (UINT)blocks[i].size );
                wrong++;
                break;
            }
    for (int i = 0; i < nblocks; i++) VirtualFree( blocks[i].p, 0, MEM_RELEASE );
    nblocks = 0;
}

static void check_elements( const vec *v )
{
    for (size_t i = 0; i < v->size; i++)
    {
        DWORD segment;
        BYTE *p;

        BitScanReverse64( &segment, i | 1 );
        p = (BYTE *)v->segment[segment] + element * (i - ((1u << segment) & ~1u));
        if (ours( p, 1 ) && p[0] == 0x5a && p[element - 1] == 0x5a) continue;
        printf( "WRONG element size %u: element %u of %u is not there\n", (UINT)element, (UINT)i, (UINT)v->size );
        wrong++;
        break;
    }
}

int main( void )
{
    static const char prefix[] = "@_Concurrent_vector_base_v4@details@Concurrency@@";
    size_t (*grow_by)( vec *, size_t, size_t, copy_func, const void * );
    void (*resize)( vec *, size_t, size_t, size_t, clear_func, copy_func, const void * );
    void (*assign)( vec *, const vec *, size_t, clear_func, copy_func, copy_func );
    void (*copy_new)( vec *, const vec *, size_t, copy_func );
    HMODULE module = LoadLibraryA( "concrt140.dll" );
    char name[200];

#define GET( func, before, after ) \
    if (sprintf( name, "%s%s%s", before, prefix, after ), !(func = (void *)GetProcAddress( module, name ))) \
        return printf( "WRONG: no %s\n", name ), 2
    GET( grow_by, "?_Internal_grow_by", "IEAA_K_K0P6AXPEAXPEBX0@Z2@Z" );
    GET( resize, "?_Internal_resize", "IEAAX_K00P6AXPEAX0@ZP6AX1PEBX0@Z3@Z" );
    GET( assign, "?_Internal_assign", "IEAAXAEBV123@_KP6AXPEAX1@ZP6AX2PEBX1@Z5@Z" );
    GET( copy_new, "?_Internal_copy", "IEAAXAEBV123@_KP6AXPEAXPEBX1@Z@Z" );

    for (element = 1; element <= 64; element *= 2)
    {
        BYTE value[64];
        vec v = { allocate }, w = { allocate };

        memset( value, 0x5a, sizeof(value) );
        v.segment = v.storage;
        w.segment = w.storage;
        for (int i = 0; i < 7; i++) grow_by( &v, 3 + i * 5, element, fill, value );
        copy_new( &w, &v, element, copy );
        grow_by( &w, 9, element, fill, value );
        assign( &v, &w, element, clear, copy, copy );
        resize( &v, 21, element, 1000, clear, fill, value );
        resize( &v, 70, element, 1000, clear, fill, value );
        assign( &w, &v, element, clear, copy, copy );
        if (w.size != 70) printf( "WRONG element size %u: %u elements, not 70\n", (UINT)element, (UINT)w.size ), wrong++;
        if (outside) printf( "WRONG element size %u: %d calls outside of the memory\n", (UINT)element, outside ), wrong++;
        outside = 0;
        check_elements( &w );
        check_fences();
    }
    printf( wrong ? "WRONG\n" : "ok\n" );
    return wrong != 0;
}
