/* Sound devices for the CI test of silver_audio_follow. It changes the Mac's default output device, so it
 * only runs on a GitHub runner.
 *
 *   clang -O1 -Wall -o ci-audiodev ci-audiodev.c -framework CoreAudio -framework AudioToolbox -framework CoreFoundation
 *
 *   ci-audiodev list                    every device: uid, running, volume controls
 *   ci-audiodev running                 uids of the devices that play right now
 *   ci-audiodev default [uid]           show or set the default output
 *   ci-audiodev volume uid [0..1]       show or set the output volume
 *   ci-audiodev make uid subuid         new device (aggregate of one), like headphones that connect
 *   ci-audiodev remove uid              and gone again
 *   ci-audiodev play hal|def seconds    a plain output unit: does it follow the default device?
 */
#include <AudioToolbox/AudioToolbox.h>
#include <CoreAudio/CoreAudio.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define MAX_DEV 64
static AudioObjectPropertyAddress addr(AudioObjectPropertySelector sel, AudioObjectPropertyScope scope, UInt32 element)
{
    return (AudioObjectPropertyAddress){sel, scope, element};
}

static AudioObjectPropertyAddress global(AudioObjectPropertySelector sel)
{
    return addr(sel, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain);
}

static UInt32 devices(AudioDeviceID *ids)
{
    AudioObjectPropertyAddress a = global(kAudioHardwarePropertyDevices);
    UInt32 size = MAX_DEV * sizeof(*ids);

    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &a, 0, NULL, &size, ids)) return 0;
    return size / sizeof(*ids);
}

static const char *uid_of(AudioDeviceID id)
{
    static char buf[4][256];
    static int n;
    char *out = buf[n++ % 4];
    AudioObjectPropertyAddress a = global(kAudioDevicePropertyDeviceUID);
    CFStringRef s = NULL;
    UInt32 size = sizeof(s);

    snprintf(out, sizeof(buf[0]), "#%u", (unsigned)id);
    if (!AudioObjectGetPropertyData(id, &a, 0, NULL, &size, &s) && s)
    {
        CFStringGetCString(s, out, sizeof(buf[0]), kCFStringEncodingUTF8);
        CFRelease(s);
    }
    return out;
}

static AudioDeviceID find(const char *uid)
{
    AudioDeviceID ids[MAX_DEV];
    UInt32 i, n = devices(ids);

    for (i = 0; i < n; i++) if (!strcmp(uid_of(ids[i]), uid)) return ids[i];
    fprintf(stderr, "no device %s\n", uid);
    exit(1);
}

static UInt32 get32(AudioObjectID id, AudioObjectPropertyAddress a)
{
    UInt32 v = 0, size = sizeof(v);

    AudioObjectGetPropertyData(id, &a, 0, NULL, &size, &v);
    return v;
}

static AudioDeviceID get_default(void)
{
    return get32(kAudioObjectSystemObject, global(kAudioHardwarePropertyDefaultOutputDevice));
}

static void print_running(void)
{
    AudioDeviceID ids[MAX_DEV];
    UInt32 i, n = devices(ids);

    for (i = 0; i < n; i++)
        if (get32(ids[i], global(kAudioDevicePropertyDeviceIsRunningSomewhere))) printf(" %s", uid_of(ids[i]));
}

static void print_volume(AudioDeviceID id)
{
    static const struct { AudioObjectPropertyScope scope; const char *name; } scopes[] =
        {{kAudioObjectPropertyScopeGlobal, "global"}, {kAudioObjectPropertyScopeOutput, "output"}};
    unsigned s, e;

    for (s = 0; s < 2; s++) for (e = 0; e < 3; e++)
    {
        AudioObjectPropertyAddress a = addr(kAudioDevicePropertyVolumeScalar, scopes[s].scope, e);
        Float32 v = -1;
        UInt32 size = sizeof(v);
        Boolean set = 0;

        if (!AudioObjectHasProperty(id, &a)) continue;
        AudioObjectIsPropertySettable(id, &a, &set);
        AudioObjectGetPropertyData(id, &a, 0, NULL, &size, &v);
        printf("  volume %s/%u = %.2f%s", scopes[s].name, e, v, set ? "" : " (read only)");
    }
}

static _Atomic unsigned frames;
static OSStatus render(void *user, AudioUnitRenderActionFlags *flags, const AudioTimeStamp *ts, UInt32 bus, UInt32 n, AudioBufferList *data)
{
    UInt32 i;

    (void)user; (void)flags; (void)ts; (void)bus;
    for (i = 0; i < data->mNumberBuffers; i++) memset(data->mBuffers[i].mData, 0, data->mBuffers[i].mDataByteSize);
    atomic_fetch_add(&frames, n);
    return noErr;
}

static int play(int follow, double seconds)
{
    AudioComponentDescription desc = {kAudioUnitType_Output, follow ? kAudioUnitSubType_DefaultOutput : kAudioUnitSubType_HALOutput,
                                      kAudioUnitManufacturer_Apple, 0, 0};
    AURenderCallbackStruct cb = {render, NULL};
    AudioDeviceID dev = get_default();
    AudioComponentInstance unit;
    int i, sc;

    if ((sc = AudioComponentInstanceNew(AudioComponentFindNext(NULL, &desc), &unit))) return printf("new %d\n", sc), 1;
    if (!follow && (sc = AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &dev, sizeof(dev))))
        return printf("device %d\n", sc), 1;
    AudioUnitSetProperty(unit, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &cb, sizeof(cb));
    if ((sc = AudioUnitInitialize(unit)) || (sc = AudioOutputUnitStart(unit))) return printf("start %d\n", sc), 1;
    for (i = 0; i < seconds * 2; i++)
    {
        UInt32 size = sizeof(dev);

        usleep(500000);
        dev = 0;
        AudioUnitGetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &dev, &size);
        printf("%4.1f s: %6u frames, unit on %s, running:", (i + 1) / 2., atomic_exchange(&frames, 0), uid_of(dev));
        print_running();
        printf("\n");
        fflush(stdout);
    }
    AudioOutputUnitStop(unit);
    AudioComponentInstanceDispose(unit);
    return 0;
}

int main(int argc, char **argv)
{
    const char *cmd = argc > 1 ? argv[1] : "";
    const char *ci = getenv("GITHUB_ACTIONS");
    int sc = 0;

    if (!ci || strcmp(ci, "true")) return fprintf(stderr, "ci-audiodev changes the sound devices, GitHub runners only\n"), 2;
    if (!strcmp(cmd, "list"))
    {
        AudioDeviceID ids[MAX_DEV];
        UInt32 i, n = devices(ids);

        for (i = 0; i < n; i++)
        {
            printf("%s%s%s", uid_of(ids[i]), ids[i] == get_default() ? "  (default)" : "",
                   get32(ids[i], global(kAudioDevicePropertyDeviceIsRunningSomewhere)) ? "  (running)" : "");
            print_volume(ids[i]);
            printf("\n");
        }
    }
    else if (!strcmp(cmd, "running")) print_running(), printf("\n");
    else if (!strcmp(cmd, "default"))
    {
        AudioObjectPropertyAddress a = global(kAudioHardwarePropertyDefaultOutputDevice);
        AudioDeviceID id = argc > 2 ? find(argv[2]) : 0;

        if (id) sc = AudioObjectSetPropertyData(kAudioObjectSystemObject, &a, 0, NULL, sizeof(id), &id);
        else printf("%s\n", uid_of(get_default()));
    }
    else if (!strcmp(cmd, "volume") && argc > 2)
    {
        AudioObjectPropertyAddress a = addr(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeOutput, 0);
        Float32 v = argc > 3 ? strtof(argv[3], NULL) : -1;
        UInt32 size = sizeof(v);

        if (argc > 3) sc = AudioObjectSetPropertyData(find(argv[2]), &a, 0, NULL, size, &v);
        else if (!(sc = AudioObjectGetPropertyData(find(argv[2]), &a, 0, NULL, &size, &v))) printf("%.2f\n", v);
    }
    else if (!strcmp(cmd, "make") && argc > 3)
    {
        CFStringRef uid = CFStringCreateWithCString(NULL, argv[2], kCFStringEncodingUTF8);
        CFStringRef sub = CFStringCreateWithCString(NULL, argv[3], kCFStringEncodingUTF8);
        const void *sk[] = {CFSTR(kAudioSubDeviceUIDKey)}, *sv[] = {sub};
        const void *list[] = {CFDictionaryCreate(NULL, sk, sv, 1, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks)};
        const void *k[] = {CFSTR(kAudioAggregateDeviceNameKey), CFSTR(kAudioAggregateDeviceUIDKey), CFSTR(kAudioAggregateDeviceSubDeviceListKey)};
        const void *v[] = {uid, uid, CFArrayCreate(NULL, list, 1, &kCFTypeArrayCallBacks)};
        AudioDeviceID id = 0;

        sc = AudioHardwareCreateAggregateDevice(CFDictionaryCreate(NULL, k, v, 3, &kCFTypeDictionaryKeyCallBacks,
                                                                   &kCFTypeDictionaryValueCallBacks), &id);
    }
    else if (!strcmp(cmd, "remove") && argc > 2) sc = AudioHardwareDestroyAggregateDevice(find(argv[2]));
    else if (!strcmp(cmd, "play") && argc > 3) sc = play(!strcmp(argv[2], "def"), atof(argv[3]));
    else return fprintf(stderr, "see the comment at the top of ci-audiodev.c\n"), 2;
    if (sc) fprintf(stderr, "%s: error %d\n", cmd, sc);
    return sc != 0;
}
