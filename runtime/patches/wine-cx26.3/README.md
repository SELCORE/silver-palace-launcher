wine speed-ups taken from endfield finewine (github.com/stoicswe/Endfield_FineWine, patches/runtime at 1731f43, gpl-3).
they're made on wine 12.0-rc1. 0033, 0075, 0159 go onto our crossover 26.3 tree as is (0033 with a line of fuzz),
0062 and 0076 are ported (hunk offsets/context only, same code). build-wine.sh applies them in file name order after its own edits.

- 0033 winemac: switching back to the game re-reads the displays only when they changed (was a ~2 s stall each time). FINEWINE_DISPLAY_RESYNC=always = old way
- 0062 ntdll: timer due time overflow fixed, iosb stored right, FlushFileBuffers' thread walk no longer hangs. ported: crossover's virtual.c has the tgrpvs pthread_once check first, the lock is taken after it
- 0075 wininet/iphlpapi: InternetGetConnectedState keeps its answer for a moment instead of walking every network adapter per call
- 0076 winemac: a full-screen game comes back after Command-Tab instead of staying behind. needs 0033 first (sorts after it, keep it that way). ported: cocoa_app.h context
- 0159 msync: setting an event / releasing a semaphore or mutex nobody waits on skips the wake syscall. changes the shared memory layout, so the server and every process must be the same build (stop the prefix before switching builds)
- 0161 ntdll/server: sync waits take a shorter path (single non-alertable waits go straight to msync, a multi-wait registration retires on its first wake). ported by hand: NtWaitForSingleObject keeps azur's semaphore check first, the finewine_wait_handle bookkeeping is left out (this tree has no join-deadlock check), ReadAcquire8/16 defined locally, upstream's spread of nearby handles over the fd cache left out (it made a 64-handle WaitForMultipleObjects 40-60% slower), the rest is context. needs 0159 first, same shared memory rule as 0159. mutex/semaphore/event pairs 12-16% faster, an unsignaled poll 24%, nearby slots no longer share a cache line in msync's shared memory

1101 to 1116 are small fixes from wine 11.21 (lgpl) that 11.0 doesn't have, sp-appstorm's "edges", "settings" and "lowfont", sp-memstorm's "notempty" and sp-netstorm's "refused" try them, sp-padback 1115, sp-concvector 1116 (not 1111 and 1112, those only build on a mac):

- 1101 kernelbase: GetModuleFileName ends the string when the path doesn't fit
- 1102 kernelbase: a folder can be deleted while somebody lists it
- 1103 msvcrt: _aligned_malloc of a huge size fails instead of giving out a few bytes
- 1104 ws2_32: WSAAddressToString had no room for a long ipv6 scope
- 1105 server: asked twice to delete a folder that isn't empty it said yes, UnlockFile of a range that isn't locked gives the right error
- 1106 user32: a window class name of more than 255 letters was read past its end
- 1107 win32u: WM_INPUTLANGCHANGE told the wrong charset, it looked in the wrong row of the table (korean, japanese, chinese...)
- 1108 win32u: a letter whose bottom is above the font's top had a height of 4294967287
- 1109 win32u/wow64win: SPI_GETDEFAULTINPUTLANG wrote nothing, asking for the dpi of the own process by a real handle gave the wrong answer
- 1110 user32: what a dialog gives EndDialog was cut to 32 bits
- 1111 winemac: html, rtf, png... on the clipboard had the number of some other format, things dragged onto a window were never freed
- 1112 winemac: the frame of a window depended on what was in memory before
- 1113 ws2_32: a socket from another program or a copied handle could not be closed, select on something that isn't a socket gives the right error, SIO_UDP_NETRESET is accepted
- 1114 server: the same socket asked again and refused again was never told so
- 1115 winmm: joyGetPosEx never found a pad again that was unplugged and came back
- 1116 concrt140: concurrent_vector put its elements at wrong places and wrote past its memory

not taken: 0070 (raw mouse, needs a hand port),
0038 (crossover already answers that query for d3dmetal), 0126 (force-ends threads, too risky with ace),
0072 (doesn't apply to crossover), 0041 and 0069 (need real ports; 0041 also has to reset silver_audio_cushion's state; later).

late/ goes on top of all the edits of build-wine.sh (silver_late_patches), and has to fit exactly:

- 1201 ntdll: a memory call with a result pointer that can't be written stopped every other thread, mapping a section without malloc
- 1202 server: a program that ended itself through its job crashed the server, a call into a program that crashed waited forever
- 1203 ntdll: ten thread pool faults, threads waited for each other forever or the program ended (ours: no cancel callback without a cancel)
- 1204 ntdll: crashes of a program that ends itself while its threads work, threads killed in their first moments (ours)
- 1205 ntdll, wow64, win32u: a program that ends while its threads are busy: early end, hang, broken heap, assert without a gpu (ours)
- 1206 ntdll, wineserver: threads ended from outside: locks left behind, threads and pipes left behind, failed CreateThread, 32-bit crash (ours)
- 1207 ntdll: killed threads leave the line for the loader lock, FLS lock covered (ours)
- 1208 ntdll: a thread killed inside of stdio, opendir, localtime and so on ends when the call is over, programs that read the process list while they end crashed or hung (ours)
- 1209 ntdll, wow64: the wait for the 64-bit heap when a 32-bit program ends has a limit (ours)
- 1210 ntdll, wow64: threads killed while they ask the system for something: time zone lock, pthread_once, 64-bit heap of 32-bit programs (ours)
- 1211 ntdll: a file read into a mapping of itself stands in the macOS kernel for ever, images with overlapping sections did that (ours)
- 1212 winhttp: a request without a connection crashed the program when it was asked for a websocket or got data (ours)
- 1213 ntdll: the thread pool had one thread too few when a work object was submitted more than once, callbacks that wait for each other never ran (ours)
- 1214 winhttp: a connection that was cut off left 4 GB of garbage to read, then a crash (ours)
- 1215 ntdll: a higher thread limit of a thread pool counts for what is queued already (ours)
- 1216 ntdll: a thread pool wait that was given up could swallow the next signal with msync, for good (ours)
- 1217 imm32, rtworkq, dwrite, xaudio2, faudio: small leaks, one font for every text box among them (ours)
