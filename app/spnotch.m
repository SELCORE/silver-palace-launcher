// spnotch: keeps the game below the notch (camera housing) of a MacBook while it runs (setting notch_fit, silverctl/notch.sh).
//
// A game that fills the screen also fills the strips beside the notch, so the notch covers the middle of its top edge. macOS
// has a second mode for these screens: same width, sharpness and refresh rate, but only the height below the notch. The strip
// stays black. This switches to that mode and stays running, because the change is made "for this app only": macOS puts the
// old mode back by itself when this process ends, also when it is killed or crashes.
//
//   spnotch info          "notch=1 now=1800x1169 below=1800x1125", or "notch=0" when there is nothing to do: no notch on the
//                         main screen (the game opens there), mirrored, or already below it
//   spnotch hold <file>   switches, says "ok 1800x1125" and stays as long as <file> has its process id in it. "no" if it can't
#import <AppKit/AppKit.h>

static CGDisplayModeRef now, below;   // points; both kept until the end

static BOOL find_modes(CGDirectDisplayID screen) {
    CGFloat strip = 0;
    if (!CGDisplayIsBuiltin(screen) || CGDisplayIsInMirrorSet(screen)) return NO;
    for (NSScreen *s in NSScreen.screens)
        if ([s.deviceDescription[@"NSScreenNumber"] unsignedIntValue] == screen) strip = s.safeAreaInsets.top;
    if (strip <= 0 || !(now = CGDisplayCopyDisplayMode(screen))) return NO;

    double want = (double)CGDisplayModeGetHeight(now) - strip, best = strip / 2;   // further off than half the strip is another shape
    double hz = CGDisplayModeGetRefreshRate(now);
    NSDictionary *all = @{ (__bridge NSString *)kCGDisplayShowDuplicateLowResolutionModes : @YES };   // without it the sharp (Retina) ones are missing
    NSArray *modes = CFBridgingRelease(CGDisplayCopyAllDisplayModes(screen, (__bridge CFDictionaryRef)all));
    for (id m in modes) {
        CGDisplayModeRef mode = (__bridge CGDisplayModeRef)m;
        double off = fabs((double)CGDisplayModeGetHeight(mode) - want);
        if (CGDisplayModeGetWidth(mode) != CGDisplayModeGetWidth(now) || CGDisplayModeGetPixelWidth(mode) != CGDisplayModeGetPixelWidth(now)) continue;
        if (CGDisplayModeGetHeight(mode) >= CGDisplayModeGetHeight(now) || !CGDisplayModeIsUsableForDesktopGUI(mode)) continue;
        if (fabs(CGDisplayModeGetRefreshRate(mode) - hz) >= 0.5 || off > best || (below && off == best)) continue;
        CGDisplayModeRelease(below);
        below = CGDisplayModeRetain(mode);
        best = off;
    }
    return below != NULL;
}

static BOOL is_mine(const char *file) {
    FILE *f = fopen(file, "r");
    int pid = 0;
    if (!f) return NO;
    if (fscanf(f, "%d", &pid) != 1) pid = 0;
    fclose(f);
    return pid == getpid();
}

int main(int argc, char **argv) {
    @autoreleasepool {
        BOOL hold = argc == 3 && !strcmp(argv[1], "hold");
        if (!hold && !(argc == 2 && !strcmp(argv[1], "info"))) { fprintf(stderr, "usage: spnotch info | hold <file>\n"); return 2; }
        CGDirectDisplayID screen = CGMainDisplayID();
        if (!find_modes(screen)) { puts(hold ? "no" : "notch=0"); return 0; }
        if (!hold) {
            printf("notch=1 now=%zux%zu below=%zux%zu\n", CGDisplayModeGetWidth(now), CGDisplayModeGetHeight(now),
                   CGDisplayModeGetWidth(below), CGDisplayModeGetHeight(below));
            return 0;
        }
        CGDisplayConfigRef change = NULL;
        if (CGBeginDisplayConfiguration(&change) != kCGErrorSuccess) { puts("no"); return 1; }
        if (CGConfigureDisplayWithDisplayMode(change, screen, below, NULL) != kCGErrorSuccess) {
            CGCancelDisplayConfiguration(change);
            puts("no");
            return 1;
        }
        if (CGCompleteDisplayConfiguration(change, kCGConfigureForAppOnly) != kCGErrorSuccess) { puts("no"); return 1; }
        printf("ok %zux%zu\n", CGDisplayModeGetWidth(below), CGDisplayModeGetHeight(below));
        fflush(stdout);
        do sleep(2); while (is_mine(argv[2]));
    }
    return 0;
}
