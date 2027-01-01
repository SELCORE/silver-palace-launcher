// gpu-ramp: does the graphics chip stay slow after a while at 30 frames a second? no window, no wine.
//   clang -O2 -fobjc-arc -framework Metal -framework Foundation -o gpu-ramp gpu-ramp.m
//   gpu-ramp <hidden fps> <hidden seconds> <kick>     kick: 0 nothing, 1 a second command buffer beside the frames for 1 s,
//                                                          2 the same for 0.2 s, 3 three frames in flight for 1 s
// 6 s at full speed, the hidden time at that many fps, 14 s at full speed. Prints the gpu time of a frame every half second.
#import <Metal/Metal.h>
#import <Foundation/Foundation.h>
static double now(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1e9; }
int main(int argc, char **argv) { @autoreleasepool {
    double fps = argc > 1 ? atof(argv[1]) : 30, hidden = argc > 2 ? atof(argv[2]) : 15; int kick = argc > 3 ? atoi(argv[3]) : 0;
    id<MTLDevice> dev = MTLCreateSystemDefaultDevice(); id<MTLCommandQueue> q = [dev newCommandQueue], q2 = [dev newCommandQueue];
    NSString *src = @"#include <metal_stdlib>\nusing namespace metal;\n"
        "kernel void f(device float *o [[buffer(0)]], constant uint &n [[buffer(1)]], uint i [[thread_position_in_grid]]) {"
        " float x = i * 1e-6f; for (uint k = 0; k < n; k++) x = fma(x, 1.0000001f, sin(x) * 1e-3f); o[i] = x; }";
    NSError *e = nil; id<MTLLibrary> lib = [dev newLibraryWithSource:src options:nil error:&e];
    if (!lib) { NSLog(@"%@", e); return 1; }
    id<MTLComputePipelineState> p = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"f"] error:&e];
    const NSUInteger w = 1 << 20; id<MTLBuffer> out = [dev newBufferWithLength:w * 4 options:MTLResourceStorageModePrivate];
    __block uint32_t loops = 200;
    id<MTLCommandBuffer> (^frame)(id<MTLCommandQueue>) = ^(id<MTLCommandQueue> queue) {
        id<MTLCommandBuffer> c = [queue commandBuffer]; id<MTLComputeCommandEncoder> enc = [c computeCommandEncoder];
        [enc setComputePipelineState:p]; [enc setBuffer:out offset:0 atIndex:0]; [enc setBytes:&loops length:4 atIndex:1];
        [enc dispatchThreads:MTLSizeMake(w, 1, 1) threadsPerThreadgroup:MTLSizeMake(p.maxTotalThreadsPerThreadgroup, 1, 1)];
        [enc endEncoding]; [c commit]; return c; };
    // warm up 3 s, then make a frame 13 ms at full speed
    for (double t = now(); now() - t < 3;) @autoreleasepool { id<MTLCommandBuffer> c = frame(q); [c waitUntilCompleted]; double g = c.GPUEndTime - c.GPUStartTime;
        loops = MAX(20, MIN(200000, (uint32_t)(loops * 0.013 / MAX(g, 1e-4)))); }
    printf("fps %.0f for %.0f s, kick %d, %u loops\n", fps, hidden, kick, loops);
    double start = now(), h0 = start + 6, h1 = h0 + hidden, end = h1 + 14, slot = start, sum = 0; int n = 0;
    while (now() < end) @autoreleasepool {
        double t = now(); BOOL low = t >= h0 && t < h1, kicking = kick && t >= h1 && t < h1 + (kick == 2 ? 0.2 : 1);
        id<MTLCommandBuffer> extra = kicking ? frame(kick == 3 ? q : q2) : nil; if (kicking && kick == 3) frame(q);
        id<MTLCommandBuffer> c = frame(q); [c waitUntilCompleted]; [extra waitUntilCompleted];
        sum += c.GPUEndTime - c.GPUStartTime; n++;
        if (low) { double left = 1 / fps - (now() - t); if (left > 0) usleep(left * 1e6); }
        if (now() - slot >= .5) { printf("%5.1f %s %5.1f ms %3.0f fps\n", slot - h1, low ? "hidden" : slot < h0 ? "before" : "after ", 1000 * sum / n, n / (now() - slot)); slot = now(); sum = n = 0; }
    }
    return 0; } }
