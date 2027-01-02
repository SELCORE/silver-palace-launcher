// spdiscord: lets Discord notice the game by itself. The launcher starts a copy named silverpalace.exe while the game runs.
//
// Discord's list of games knows Silver Palace by its Windows file names (silverpalace.exe is one of them). On a mac it
// compares them with the file names of running apps, but only of apps that are not inside an .app and that have a window
// (FineWine's docs describe that). Wine runs the game from an .app, so Discord never sees the real name.
// So this one is an app with no Dock icon and one clear point of window. It reads nothing and sends nothing.
//
//   silverpalace.exe <process id of the game>
//
// It ends with the game, or when its own file is removed or replaced: that is how the launcher turns it off.
#import <AppKit/AppKit.h>
#import <mach-o/dyld.h>
#import <sys/file.h>
#import <sys/stat.h>

// Ends this when `events` happen to `what`. That is only noticed from some moment after this call on, so once it is watched
// `gone` looks whether it happened before.
static dispatch_source_t end_on(dispatch_source_type_t type, uintptr_t what, unsigned long events, BOOL (^gone)(void)) {
    dispatch_source_t s = dispatch_source_create(type, what, events, dispatch_get_main_queue());
    dispatch_source_set_event_handler(s, ^{ exit(0); });
    dispatch_source_set_registration_handler(s, ^{ if (gone()) exit(0); });
    dispatch_resume(s);
    return s;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        char path[4096];
        uint32_t room = sizeof(path);
        pid_t game = argc == 2 ? (pid_t)strtol(argv[1], NULL, 10) : 0;
        if (game <= 1) { fprintf(stderr, "usage: silverpalace.exe <process id of the game>\n"); return 2; }
        int file = _NSGetExecutablePath(path, &room) == 0 ? open(path, O_RDONLY | O_CLOEXEC) : -1;
        if (file < 0) return 1;
        if (flock(file, LOCK_EX | LOCK_NB)) return 0;   // one is enough, however often it is started

        NSApplication *app = NSApplication.sharedApplication;
        app.activationPolicy = NSApplicationActivationPolicyAccessory;
        NSPanel *dot = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 1, 1)
                                                  styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
                                                    backing:NSBackingStoreBuffered defer:NO];
        dot.opaque = NO;
        dot.backgroundColor = NSColor.clearColor;
        dot.hasShadow = NO;
        dot.ignoresMouseEvents = YES;
        dot.hidesOnDeactivate = NO;
        // a full-screen game has a Space of its own, the dot has to be there too
        dot.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary
            | NSWindowCollectionBehaviorStationary | NSWindowCollectionBehaviorIgnoresCycle;
        [dot orderFrontRegardless];

        const char *at = path;
        NSArray *ends = @[
            end_on(DISPATCH_SOURCE_TYPE_PROC, (uintptr_t)game, DISPATCH_PROC_EXIT, ^BOOL { return kill(game, 0) != 0; }),
            end_on(DISPATCH_SOURCE_TYPE_VNODE, (uintptr_t)file, DISPATCH_VNODE_DELETE | DISPATCH_VNODE_RENAME, ^BOOL {
                struct stat mine, now;   // a new file under the same name isn't this one any more
                return fstat(file, &mine) || stat(at, &now) || mine.st_ino != now.st_ino || mine.st_dev != now.st_dev;
            }) ];
        [app run];
        (void)ends;
    }
    return 0;
}
