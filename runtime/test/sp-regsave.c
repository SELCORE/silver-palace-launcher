/* does the registry come back the way it was written, after the server saved it and started again?
 *
 * sp-regsave.exe write    values of every length from 0 to 420 in seven types, some big ones
 * (wineserver -k, or -w)
 * sp-regsave.exe check    reads them back, says how many are wrong, deletes them
 *
 * x86_64-w64-mingw32-gcc -O2 -static -o sp-regsave.exe sp-regsave.c -ladvapi32 */
#include <windows.h>
#include <stdio.h>

static BYTE data[70000], back[70000];
static const DWORD types[] = { REG_BINARY, REG_NONE, REG_QWORD, REG_RESOURCE_LIST, 0x12345678, REG_SZ, REG_DWORD };

int main( int argc, char **argv )
{
    BOOL check = argc > 1 && !strcmp( argv[1], "check" );
    int i, wrong = 0, count = 0;
    HKEY key;

    for (i = 0; i < sizeof(data); i++) data[i] = i * 167 + (i >> 8) * 31;
    if (RegCreateKeyA( HKEY_LOCAL_MACHINE, "Software\\sp-regsave", &key )) return 2;
    for (i = 0; i <= 620; i++, count++)
    {
        DWORD len = i <= 420 ? i : i < 620 ? 1000 + i : sizeof(data), type = types[i % 7], got = sizeof(back), what = 0;
        char name[120];

        /* the name's length moves the place where the lines break */
        memset( name, 'n', i % 90 );
        sprintf( name + i % 90, "%d", i );
        if (!check)
        {
            if (RegSetValueExA( key, name, 0, type, data + i % 50, min( len, sizeof(data) - 50 ) )) wrong++;
            continue;
        }
        len = min( len, sizeof(data) - 50 );
        /* RegQueryValueExW: the A one would translate the strings */
        {
            WCHAR nameW[120];
            MultiByteToWideChar( CP_ACP, 0, name, -1, nameW, 120 );
            if (RegQueryValueExW( key, nameW, NULL, &what, back, &got )) { wrong++; continue; }
        }
        if (type == REG_SZ) continue;  /* written through the A function, so not the same bytes */
        if (what != type || got != len || memcmp( back, data + i % 50, len )) wrong++;
    }
    printf( "%s: %d values, %d wrong\n", check ? "check" : "write", count, wrong );
    RegCloseKey( key );
    if (check) RegDeleteKeyA( HKEY_LOCAL_MACHINE, "Software\\sp-regsave" );
    return wrong != 0;
}
