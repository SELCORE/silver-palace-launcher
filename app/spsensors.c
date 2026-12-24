/* spsensors: CPU and GPU power and temperature while the game runs, with no admin password.
 * Every <seconds> (default 10) it prints one line until <count> lines (0 = until its parent quits):
 *   <unix time> <CPU W> <GPU W> <CPU °C> <GPU °C>
 * Power is the energy the chip's own counters report over that interval (IOReport "Energy Model", the source
 * powermetrics uses, which needs root; IOReport itself doesn't). Temperature is the hottest CPU and GPU sensor
 * the SMC reports right then (keys Tp/Te = CPU, Tg = GPU; M3 names both Tf, split by number). A value it can't
 * read is "-". The play watcher (silverctl play-watch) starts it and folds its lines into perf-series.
 *   clang -O2 -Wall -arch arm64 -mmacosx-version-min=14.0 -framework IOKit -framework CoreFoundation \
 *         -o spsensors app/spsensors.c */
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

/* ---- IOReport (private, /usr/lib/libIOReport.dylib), loaded at run time so a missing symbol only costs the power columns */
typedef CFDictionaryRef (*CopyChannelsInGroup_t)(CFStringRef, CFStringRef, uint64_t, uint64_t, uint64_t);
typedef void *(*CreateSubscription_t)(void *, CFMutableDictionaryRef, CFMutableDictionaryRef *, uint64_t, CFTypeRef);
typedef CFDictionaryRef (*CreateSamples_t)(void *, CFMutableDictionaryRef, CFTypeRef);
typedef CFDictionaryRef (*CreateSamplesDelta_t)(CFDictionaryRef, CFDictionaryRef, CFTypeRef);
typedef int64_t (*SimpleGetIntegerValue_t)(CFDictionaryRef, int32_t);
typedef CFStringRef (*ChannelGetString_t)(CFDictionaryRef);

static CreateSamples_t ior_samples;
static CreateSamplesDelta_t ior_delta;
static SimpleGetIntegerValue_t ior_value;
static ChannelGetString_t ior_group, ior_name, ior_unit;
static void *ior_sub;
static CFMutableDictionaryRef ior_subbed;

static int ior_open(void)
{
    void *h = dlopen("/usr/lib/libIOReport.dylib", RTLD_LAZY);
    CopyChannelsInGroup_t channels;
    CreateSubscription_t subscribe;
    CFDictionaryRef chan;
    CFMutableDictionaryRef want;

    if (!h) return 0;
    channels = (CopyChannelsInGroup_t)dlsym(h, "IOReportCopyChannelsInGroup");
    subscribe = (CreateSubscription_t)dlsym(h, "IOReportCreateSubscription");
    ior_samples = (CreateSamples_t)dlsym(h, "IOReportCreateSamples");
    ior_delta = (CreateSamplesDelta_t)dlsym(h, "IOReportCreateSamplesDelta");
    ior_value = (SimpleGetIntegerValue_t)dlsym(h, "IOReportSimpleGetIntegerValue");
    ior_group = (ChannelGetString_t)dlsym(h, "IOReportChannelGetGroup");
    ior_name = (ChannelGetString_t)dlsym(h, "IOReportChannelGetChannelName");
    ior_unit = (ChannelGetString_t)dlsym(h, "IOReportChannelGetUnitLabel");
    if (!channels || !subscribe || !ior_samples || !ior_delta || !ior_value || !ior_group || !ior_name || !ior_unit) return 0;
    if (!(chan = channels(CFSTR("Energy Model"), NULL, 0, 0, 0))) return 0;
    want = CFDictionaryCreateMutableCopy(kCFAllocatorDefault, CFDictionaryGetCount(chan), chan);
    CFRelease(chan);
    if (!want) return 0;
    ior_sub = subscribe(NULL, want, &ior_subbed, 0, NULL);
    return ior_sub && ior_subbed;
}

static double joules(int64_t v, CFStringRef unit)
{
    char u[16] = "";
    if (unit) CFStringGetCString(unit, u, sizeof(u), kCFStringEncodingUTF8);
    if (!strcmp(u, "mJ")) return v / 1e3;
    if (!strcmp(u, "uJ")) return v / 1e6;
    if (!strcmp(u, "nJ")) return v / 1e9;
    return -1;
}

/* Watts used between two samples: CPU = channels ending in "CPU Energy", GPU = "GPU Energy" */
static void power(CFDictionaryRef a, CFDictionaryRef b, double secs, double *cpu, double *gpu)
{
    CFDictionaryRef d;
    CFArrayRef list;
    CFIndex i, n;
    double c = 0, g = 0;
    int got_c = 0, got_g = 0;

    *cpu = *gpu = -1;
    if (!a || !b || secs <= 0 || !(d = ior_delta(a, b, NULL))) return;
    list = CFDictionaryGetValue(d, CFSTR("IOReportChannels"));
    n = list ? CFArrayGetCount(list) : 0;
    for (i = 0; i < n; i++)
    {
        CFDictionaryRef ch = CFArrayGetValueAtIndex(list, i);
        char group[64] = "", name[64] = "";
        double j;
        size_t l;
        CFStringRef s;

        if ((s = ior_group(ch))) CFStringGetCString(s, group, sizeof(group), kCFStringEncodingUTF8);
        if ((s = ior_name(ch))) CFStringGetCString(s, name, sizeof(name), kCFStringEncodingUTF8);
        if (strcmp(group, "Energy Model")) continue;
        if ((j = joules(ior_value(ch, 0), ior_unit(ch))) < 0) continue;
        l = strlen(name);
        if (l >= 10 && !strcmp(name + l - 10, "CPU Energy")) { c += j; got_c = 1; }
        else if (!strcmp(name, "GPU Energy")) { g += j; got_g = 1; }
    }
    CFRelease(d);
    /* an M5 Pro on macOS 27 reports every CPU energy channel as 0 even under load (GPU Energy works): a total of 0 means
     * "can't read", not 0 W */
    if (got_c && c > 0) *cpu = c / secs;
    if (got_g && g > 0) *gpu = g / secs;
}

/* ---- SMC (AppleSMC user client; reading needs no admin rights) */
typedef struct { char major, minor, build, reserved; uint16_t release; } smc_vers;
typedef struct { uint16_t version, length; uint32_t cpu, gpu, mem; } smc_plimit;
typedef struct { uint32_t size, type; uint8_t attributes; } smc_keyinfo;
typedef struct {
    uint32_t key; smc_vers vers; smc_plimit plimit; smc_keyinfo info;
    uint8_t result, status, cmd; uint32_t data32; uint8_t bytes[32];
} smc_data;
_Static_assert(sizeof(smc_data) == 80, "AppleSMC expects 80 bytes");
enum { SMC_READ = 5, SMC_INDEX = 8, SMC_INFO = 9, SMC_CALL = 2 };

static io_connect_t smc;
#define MAX_KEYS 64
static uint32_t cpu_keys[MAX_KEYS], gpu_keys[MAX_KEYS];
static int n_cpu, n_gpu;

static uint32_t fourcc(const char *s) { return (uint32_t)s[0] << 24 | (uint32_t)s[1] << 16 | (uint32_t)s[2] << 8 | (uint32_t)s[3]; }

static int smc_call(smc_data *in, smc_data *out)
{
    size_t size = sizeof(*out);
    memset(out, 0, sizeof(*out));
    return IOConnectCallStructMethod(smc, SMC_CALL, in, sizeof(*in), out, &size) == kIOReturnSuccess && !out->result;
}

static int smc_info(uint32_t key, smc_keyinfo *info)
{
    smc_data in = {0}, out;
    in.key = key; in.cmd = SMC_INFO;
    if (!smc_call(&in, &out)) return 0;
    *info = out.info;
    return 1;
}

static int smc_read(uint32_t key, const smc_keyinfo *info, uint8_t *bytes)
{
    smc_data in = {0}, out;
    in.key = key; in.info.size = info->size; in.cmd = SMC_READ;
    if (!smc_call(&in, &out)) return 0;
    memcpy(bytes, out.bytes, info->size < 32 ? info->size : 32);
    return 1;
}

/* A temperature key's value in °C, or -1 (only "flt " keys, the kind Apple silicon uses) */
static double smc_temp(uint32_t key)
{
    smc_keyinfo info;
    uint8_t b[32];
    float f;
    if (!smc_info(key, &info) || info.type != fourcc("flt ") || info.size != 4 || !smc_read(key, &info, b)) return -1;
    memcpy(&f, b, 4);
    return f > 5 && f < 150 ? f : -1;
}

static int smc_open(void)
{
    io_service_t s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    smc_keyinfo info;
    uint8_t b[32];
    uint32_t count, i;
    uint32_t tf_cpu[MAX_KEYS], tf_gpu[MAX_KEYS];
    int n_tf_cpu = 0, n_tf_gpu = 0;

    if (!s) return 0;
    if (IOServiceOpen(s, mach_task_self(), 0, &smc) != kIOReturnSuccess) { IOObjectRelease(s); return 0; }
    IOObjectRelease(s);
    if (!smc_info(fourcc("#KEY"), &info) || !smc_read(fourcc("#KEY"), &info, b)) return 0;
    count = (uint32_t)b[0] << 24 | (uint32_t)b[1] << 16 | (uint32_t)b[2] << 8 | b[3];
    for (i = 0; i < count && i < 10000; i++)
    {
        smc_data in = {0}, out;
        char k[5];
        in.cmd = SMC_INDEX; in.data32 = i;
        if (!smc_call(&in, &out)) continue;
        k[0] = out.key >> 24; k[1] = out.key >> 16; k[2] = out.key >> 8; k[3] = out.key; k[4] = 0;
        if (k[0] != 'T') continue;
        if (smc_temp(out.key) < 0) continue;   /* not a live temperature */
        if ((k[1] == 'p' || k[1] == 'e') && n_cpu < MAX_KEYS) cpu_keys[n_cpu++] = out.key;
        else if (k[1] == 'g' && n_gpu < MAX_KEYS) gpu_keys[n_gpu++] = out.key;
        /* M3: Tf0x/Tf4x are performance cores, Tf1x/Tf2x the GPU */
        else if (k[1] == 'f' && (k[2] == '0' || k[2] == '4') && n_tf_cpu < MAX_KEYS) tf_cpu[n_tf_cpu++] = out.key;
        else if (k[1] == 'f' && (k[2] == '1' || k[2] == '2') && n_tf_gpu < MAX_KEYS) tf_gpu[n_tf_gpu++] = out.key;
    }
    if (!n_gpu)   /* no Tg keys: an M3 */
    {
        for (i = 0; i < (uint32_t)n_tf_cpu && n_cpu < MAX_KEYS; i++) cpu_keys[n_cpu++] = tf_cpu[i];
        for (i = 0; i < (uint32_t)n_tf_gpu; i++) gpu_keys[n_gpu++] = tf_gpu[i];
    }
    return n_cpu || n_gpu;
}

static double hottest(const uint32_t *keys, int n)
{
    double m = -1, t;
    int i;
    for (i = 0; i < n; i++) if ((t = smc_temp(keys[i])) > m) m = t;
    return m;
}

static void put(double v) { if (v < 0) printf(" -"); else printf(" %.1f", v); }

int main(int argc, char **argv)
{
    int every = argc > 1 ? atoi(argv[1]) : 10, count = argc > 2 ? atoi(argv[2]) : 0, done = 0;
    int have_power = ior_open(), have_temp = smc_open();
    CFDictionaryRef prev = NULL, cur;
    struct timespec t0, t1;
    double cpu_w, gpu_w;

    if (every < 1) every = 1;
    if (!have_power && !have_temp) { fprintf(stderr, "spsensors: no IOReport energy channels and no SMC temperatures\n"); return 2; }
    if (have_power) prev = ior_samples(ior_sub, ior_subbed, NULL);
    clock_gettime(CLOCK_MONOTONIC, &t0);
    while (!count || done < count)
    {
        sleep(every);
        if (getppid() == 1) break;   /* the watcher is gone */
        clock_gettime(CLOCK_MONOTONIC, &t1);
        cpu_w = gpu_w = -1;
        if (have_power && (cur = ior_samples(ior_sub, ior_subbed, NULL)))
        {
            power(prev, cur, (t1.tv_sec - t0.tv_sec) + (t1.tv_nsec - t0.tv_nsec) / 1e9, &cpu_w, &gpu_w);
            if (prev) CFRelease(prev);
            prev = cur;
        }
        t0 = t1;
        printf("%ld", (long)time(NULL));
        put(cpu_w); put(gpu_w);
        put(have_temp ? hottest(cpu_keys, n_cpu) : -1); put(have_temp ? hottest(gpu_keys, n_gpu) : -1);
        printf("\n");
        fflush(stdout);
        done++;
    }
    return 0;
}
