// Shaders of dxmt-fixes.cpp. dxmt-fixes-shaders.h holds them compiled with Microsoft's d3dcompiler_47.dll
// (D3DCompile, no flags): change both together.
// entry points: <profile>_<name>

struct Rec { uint a, b; };
RWStructuredBuffer<uint> OutBuf : register(u0);
RWByteAddressBuffer OutRaw : register(u1);
AppendStructuredBuffer<Rec> Appended : register(u2);
RWStructuredBuffer<Rec> Counted : register(u2);
RWTexture2D<uint> OutTex : register(u3);
RWStructuredBuffer<uint> Unbound : register(u4);
Texture2D<float4> Tex : register(t0);
Texture1D<float4> Tex1 : register(t1);
SamplerState Smp : register(s0);
cbuffer Params : register(b0) { uint4 P; };

// a write and an atomic outside of the view
[numthreads(1, 1, 1)] void cs_oob_atomic(uint3 id : SV_DispatchThreadID) {
  uint old;
  InterlockedAdd(OutBuf[P.x], 1, old);
  InterlockedCompareExchange(OutBuf[P.x + 1], 0, 7, old);
  OutRaw.InterlockedAdd(P.y, 1, old);
}
[numthreads(64, 1, 1)] void cs_oob_store(uint3 id : SV_DispatchThreadID) { OutBuf[P.x + id.x] = 0xabcd0000 + id.x; }
[numthreads(64, 1, 1)] void cs_oob_load(uint3 id : SV_DispatchThreadID) { OutRaw.Store(id.x * 4, OutBuf[P.x + id.x]); }

[numthreads(64, 1, 1)] void cs_count_only(uint3 id : SV_DispatchThreadID) { Counted.IncrementCounter(); }
// takes numbers from the counter, slowly the first time (P.x), and stores which dispatch (P.y) got each
[numthreads(64, 1, 1)] void cs_count_take(uint3 id : SV_DispatchThreadID) {
  uint x = id.x;
  for (uint i = 0; i < P.x; i++) x = x * 1664525 + 1013904223;
  uint n = Counted.IncrementCounter();
  OutBuf[n] = P.y + (x == 0x12345678 ? 0x10000 : 0);
}

[numthreads(1, 1, 1)] void cs_write_unbound(uint3 id : SV_DispatchThreadID) { Unbound[0] = 0xdead; Unbound[1] = 0xdead; }
[numthreads(1, 1, 1)] void cs_write_bound(uint3 id : SV_DispatchThreadID) { Unbound[0] = 1; Unbound[1] = 2; }

[numthreads(1, 1, 1)] void cs_sample(uint3 id : SV_DispatchThreadID) { OutBuf[0] = uint(Tex.SampleLevel(Smp, float2(0.5, 0.5), P.x).x * 255 + 0.5); }
[numthreads(1, 1, 1)] void cs_load1d(uint3 id : SV_DispatchThreadID) { for (uint i = 0; i < 4; i++) OutBuf[i] = uint(Tex1.Load(int2(i, 0)).x * 255 + 0.5); }

// one thread's accesses to one texel, in order
[numthreads(8, 8, 1)] void cs_texel_store2(uint3 id : SV_DispatchThreadID) { OutTex[id.xy] = 1; OutTex[(id.xy + P.xy) & P.zz] = 2; }
[numthreads(8, 8, 1)] void cs_texel_swap(uint3 id : SV_DispatchThreadID) {
  uint old = OutTex[id.xy];
  OutTex[id.xy] = 0;
  OutBuf[id.y * P.w + id.x] = old;
}
[numthreads(8, 8, 1)] void cs_texel_atomic(uint3 id : SV_DispatchThreadID) {
  uint old;
  InterlockedAdd(OutTex[id.xy], 5, old);
  OutTex[id.xy] = 3;
  OutBuf[id.y * P.w + id.x] = old;
}

struct V { float4 pos : SV_Position; };
// a triangle that covers the target, at depth P.x / 256
V vs_full(uint id : SV_VertexID) { V v; v.pos = float4(id == 1 ? 3 : -1, id == 2 ? 3 : -1, P.x / 256.0, 1); return v; }
float4 ps_white() : SV_Target { return 1; }
struct CD { float4 c : SV_Target; float d : SV_Depth; };
[earlydepthstencil] CD ps_early_depth() { CD o; o.c = 1; o.d = 0.9; return o; }

[maxvertexcount(3)] void gs_shift(triangle V v[3], inout TriangleStream<V> s) {
  for (uint i = 0; i < 3; i++) { V o = v[i]; o.pos.x += 0.0001; s.Append(o); }
}
