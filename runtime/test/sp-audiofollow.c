/* Does the sound of a running program follow the default output device? (the base's
 * audio-follow-default patch, silver_audio_device)
 *
 *   x86_64-w64-mingw32-gcc -O1 -Wall -static -o sp-audiofollow.exe sp-audiofollow.c -lole32 -luuid
 *   wine sp-audiofollow.exe [seconds [volume]]
 *
 * Plays silence on the default device like a game does (shared mode, event driven) and prints every half
 * second how much of it was played. The caller changes the devices meanwhile and looks at which one runs,
 * see ci-audiofollow.sh. Exit code 1: the sound stood still for 2 s or a call failed.
 * With a volume (0..1) the program also sets its own volume, which must not touch the device's.
 */
#define COBJMACROS
#define INITGUID
#include <windows.h>
#include <mmdeviceapi.h>
#include <audioclient.h>
#include <stdio.h>
#include <stdlib.h>

#define CHECK(call) do { HRESULT hr_ = (call); if (FAILED(hr_)) { printf("%s: %#lx\n", #call, hr_); return 1; } } while (0)

int main(int argc, char **argv)
{
    double seconds = argc > 1 ? atof(argv[1]) : 5;
    IMMDeviceEnumerator *devs;
    IMMDevice *dev;
    IAudioClient *client;
    IAudioRenderClient *render;
    IAudioClock *clock;
    ISimpleAudioVolume *volume;
    WAVEFORMATEX *fmt;
    HANDLE event = CreateEventW(NULL, FALSE, FALSE, NULL);
    REFERENCE_TIME latency;
    UINT32 size, pad;
    UINT64 freq, pos, last = 0;
    DWORD start, next, still = 0;
    BYTE *data;

    setvbuf(stdout, NULL, _IONBF, 0);
    CHECK(CoInitializeEx(NULL, COINIT_MULTITHREADED));
    CHECK(CoCreateInstance(&CLSID_MMDeviceEnumerator, NULL, CLSCTX_ALL, &IID_IMMDeviceEnumerator, (void **)&devs));
    CHECK(IMMDeviceEnumerator_GetDefaultAudioEndpoint(devs, eRender, eConsole, &dev));
    CHECK(IMMDevice_Activate(dev, &IID_IAudioClient, CLSCTX_ALL, NULL, (void **)&client));
    CHECK(IAudioClient_GetMixFormat(client, &fmt));
    CHECK(IAudioClient_Initialize(client, AUDCLNT_SHAREMODE_SHARED, AUDCLNT_STREAMFLAGS_EVENTCALLBACK, 0, 0, fmt, NULL));
    CHECK(IAudioClient_SetEventHandle(client, event));
    CHECK(IAudioClient_GetBufferSize(client, &size));
    CHECK(IAudioClient_GetService(client, &IID_IAudioRenderClient, (void **)&render));
    CHECK(IAudioClient_GetService(client, &IID_IAudioClock, (void **)&clock));
    CHECK(IAudioClient_GetService(client, &IID_ISimpleAudioVolume, (void **)&volume));
    if (argc > 2) CHECK(ISimpleAudioVolume_SetMasterVolume(volume, atof(argv[2]), NULL));
    CHECK(IAudioClock_GetFrequency(clock, &freq));
    printf("%lu Hz, %u ch, buffer %u frames\n", fmt->nSamplesPerSec, fmt->nChannels, size);
    CHECK(IAudioClient_Start(client));

    for (start = GetTickCount(), next = 500;;)
    {
        DWORD now;

        WaitForSingleObject(event, 100);
        CHECK(IAudioClient_GetCurrentPadding(client, &pad));
        if (size > pad)
        {
            CHECK(IAudioRenderClient_GetBuffer(render, size - pad, &data));
            CHECK(IAudioRenderClient_ReleaseBuffer(render, size - pad, AUDCLNT_BUFFERFLAGS_SILENT));
        }
        if ((now = GetTickCount() - start) < next) continue;
        CHECK(IAudioClock_GetPosition(clock, &pos, NULL));
        CHECK(IAudioClient_GetStreamLatency(client, &latency));
        printf("%4.1f s: played %4.0f ms, latency %.1f ms\n", next / 1000., (pos - last) * 1000. / freq, latency / 10000.);
        still = pos == last ? still + 1 : 0;
        if (still >= 4) return printf("no sound for 2 s\n"), 1;
        last = pos;
        next += 500;
        if (now >= seconds * 1000) break;
    }
    CHECK(IAudioClient_Stop(client));
    printf("ok\n");
    return 0;
}
