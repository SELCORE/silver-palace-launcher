/* Silver Wine test helper (macOS): shows the main display's mode, switches its refresh rate for a
 * while and back, and prints where the mouse pointer is.
 *   cc -O1 -Wall -o sp-display sp-display.c -framework CoreGraphics -framework CoreFoundation
 *   sp-display modes                               the current mode and the modes of the same size
 *   sp-display cursor                              where the pointer is (points, from the top left)
 *   sp-display watch <seconds>                     the pointer twice a second
 *   sp-display toggle <hz> <before> <hold> <after> wait <before> s, switch to the same mode at <hz>,
 *                                                  hold it <hold> s, switch back, wait <after> s
 * A mode set with CGDisplaySetDisplayMode lasts only as long as this program: if it dies, macOS goes
 * back to the mode chosen in System Settings. */
#include <CoreGraphics/CoreGraphics.h>
#include <CoreFoundation/CoreFoundation.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

static double now_s(void)
{
    struct timeval tv;
    gettimeofday(&tv, NULL);
    return tv.tv_sec + tv.tv_usec / 1e6;
}

static void stamp(void)
{
    struct timeval tv; struct tm tm; time_t t;
    gettimeofday(&tv, NULL);
    t = tv.tv_sec;
    localtime_r(&t, &tm);
    printf("%02d:%02d:%02d.%03d  ", tm.tm_hour, tm.tm_min, tm.tm_sec, (int)(tv.tv_usec / 1000));
}

static void print_mode(const char *label, CGDisplayModeRef m)
{
    printf("%s %zu x %zu points, %zu x %zu pixels, %.2f Hz, ioflags 0x%x\n", label,
           CGDisplayModeGetWidth(m), CGDisplayModeGetHeight(m),
           CGDisplayModeGetPixelWidth(m), CGDisplayModeGetPixelHeight(m),
           CGDisplayModeGetRefreshRate(m), (unsigned)CGDisplayModeGetIOFlags(m));
}

static CFArrayRef all_modes(CGDirectDisplayID d)
{
    const void *keys[] = { kCGDisplayShowDuplicateLowResolutionModes };
    const void *vals[] = { kCFBooleanTrue };
    CFDictionaryRef opts = CFDictionaryCreate(NULL, keys, vals, 1, &kCFTypeDictionaryKeyCallBacks,
                                              &kCFTypeDictionaryValueCallBacks);
    CFArrayRef modes = CGDisplayCopyAllDisplayModes(d, opts);
    CFRelease(opts);
    return modes;
}

static int same_size(CGDisplayModeRef a, CGDisplayModeRef b)
{
    return CGDisplayModeGetWidth(a) == CGDisplayModeGetWidth(b) &&
           CGDisplayModeGetHeight(a) == CGDisplayModeGetHeight(b) &&
           CGDisplayModeGetPixelWidth(a) == CGDisplayModeGetPixelWidth(b) &&
           CGDisplayModeGetPixelHeight(a) == CGDisplayModeGetPixelHeight(b);
}

static void cursor(void)
{
    CGEventRef e = CGEventCreate(NULL);
    CGPoint p = CGEventGetLocation(e);
    CFRelease(e);
    stamp();
    printf("pointer %.1f,%.1f\n", p.x, p.y);
}

static void watch(double seconds)
{
    double end = now_s() + seconds;
    while (now_s() < end) { cursor(); usleep(500000); }
}

int main(int argc, char **argv)
{
    CGDirectDisplayID d = CGMainDisplayID();
    CGDisplayModeRef cur = CGDisplayCopyDisplayMode(d);
    CFArrayRef modes;
    CFIndex i, n;

    setvbuf(stdout, NULL, _IOLBF, 0);
    if (!cur) { fprintf(stderr, "sp-display: no current display mode\n"); return 1; }
    if (argc > 1 && !strcmp(argv[1], "modes"))
    {
        modes = all_modes(d);
        n = modes ? CFArrayGetCount(modes) : 0;
        print_mode("current:", cur);
        for (i = 0; i < n; i++)
        {
            CGDisplayModeRef m = (CGDisplayModeRef)CFArrayGetValueAtIndex(modes, i);
            if (same_size(m, cur)) print_mode("same size:", m);
        }
        return 0;
    }
    if (argc > 1 && !strcmp(argv[1], "cursor")) { cursor(); return 0; }
    if (argc > 2 && !strcmp(argv[1], "watch")) { watch(atof(argv[2])); return 0; }
    if (argc > 5 && !strcmp(argv[1], "toggle"))
    {
        double hz = atof(argv[2]);
        CGDisplayModeRef target = NULL, fin;
        CGError err;

        modes = all_modes(d);
        n = modes ? CFArrayGetCount(modes) : 0;
        for (i = 0; i < n; i++)   /* the same size at the other rate, with the same flags if there is one */
        {
            CGDisplayModeRef m = (CGDisplayModeRef)CFArrayGetValueAtIndex(modes, i);
            if (!same_size(m, cur) || fabs(CGDisplayModeGetRefreshRate(m) - hz) > 0.5) continue;
            if (!target) target = m;
            if (CGDisplayModeGetIOFlags(m) == CGDisplayModeGetIOFlags(cur)) { target = m; break; }
        }
        if (!target) { fprintf(stderr, "sp-display: no mode of the same size at %.0f Hz\n", hz); return 1; }
        stamp(); print_mode("start:", cur);
        watch(atof(argv[3]));
        err = CGDisplaySetDisplayMode(d, target, NULL);
        stamp(); printf("switched to %.2f Hz, error %d\n", CGDisplayModeGetRefreshRate(target), (int)err);
        if (err) return 1;
        watch(atof(argv[4]));
        err = CGDisplaySetDisplayMode(d, cur, NULL);
        stamp(); printf("switched back, error %d\n", (int)err);
        watch(atof(argv[5]));
        fin = CGDisplayCopyDisplayMode(d);
        stamp(); print_mode("end:", fin);
        return err ? 1 : 0;
    }
    fprintf(stderr, "usage: sp-display modes | cursor | watch <seconds> | toggle <hz> <before> <hold> <after>\n");
    return 2;
}
