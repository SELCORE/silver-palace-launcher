/* ci-inputsource.c: turns on one of the Mac's input methods and picks it. ci-inputsource list | <id>...
 * clang -o ci-inputsource ci-inputsource.c -framework Carbon */
#include <Carbon/Carbon.h>

static void show( TISInputSourceRef s, const char *what )
{
    char id[256] = "";
    CFStringGetCString( TISGetInputSourceProperty( s, kTISPropertyInputSourceID ), id, sizeof(id), kCFStringEncodingUTF8 );
    printf( "%s %s%s\n", what, id, CFBooleanGetValue( TISGetInputSourceProperty( s, kTISPropertyInputSourceIsEnabled ) ) ? " (on)" : "" );
}

int main( int argc, char **argv )
{
    int i, rc = 0;
    for (i = 1; i < argc; i++)
    {
        Boolean all = !strcmp( argv[i], "list" );
        CFStringRef id = CFStringCreateWithCString( NULL, argv[i], kCFStringEncodingUTF8 );
        CFDictionaryRef want = all ? NULL : CFDictionaryCreate( NULL, (const void **)&kTISPropertyInputSourceID, (const void **)&id, 1,
                                                                &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks );
        CFArrayRef list = TISCreateInputSourceList( want, true );
        CFIndex n, count = list ? CFArrayGetCount( list ) : 0;
        if (!count) { printf( "no input source %s\n", argv[i] ); rc = 1; }
        for (n = 0; n < count; n++)
        {
            TISInputSourceRef s = (TISInputSourceRef)CFArrayGetValueAtIndex( list, n );
            if (!all)
            {
                OSStatus on = TISEnableInputSource( s ), sel = 0;
                if (CFBooleanGetValue( TISGetInputSourceProperty( s, kTISPropertyInputSourceIsSelectCapable ) )) sel = TISSelectInputSource( s );
                printf( "turned on: %d, picked: %d, ", (int)on, (int)sel );
            }
            show( s, "source" );
        }
    }
    CFRunLoopRunInMode( kCFRunLoopDefaultMode, 1, false );
    show( TISCopyCurrentKeyboardInputSource(), "now:" );
    return rc;
}
