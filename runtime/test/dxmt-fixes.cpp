/* Small Direct3D 11 programs, one for each DXMT fix in runtime/patches/dxmt-v0.81/01*.patch that a program can see.
 * No window. Each test runs in a process of its own, so that a crash or a hang is the result of one test.
 *
 *   dxmt-fixes.exe             all tests, one line each, exit code = number of failures
 *   dxmt-fixes.exe <test> [n]  one test in this process, n times
 *
 * dxmt-fixes.sh builds and runs it.
 * The shaders are in dxmt-fixes.hlsl, compiled in dxmt-fixes-shaders.h. */
#include <windows.h>
#include <d3d11_4.h>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>
#include "dxmt-fixes-shaders.h"

enum { OK, FAIL, SKIP };

#define CHECK(cond, ...)                                                                                               \
  do {                                                                                                                 \
    if (!(cond)) {                                                                                                     \
      printf("  line %d: ", __LINE__);                                                                                 \
      printf(__VA_ARGS__);                                                                                             \
      printf("\n");                                                                                                    \
      return FAIL;                                                                                                     \
    }                                                                                                                  \
  } while (0)
#define HR(expr)                                                                                                       \
  do {                                                                                                                 \
    HRESULT hr_ = (expr);                                                                                              \
    CHECK(SUCCEEDED(hr_), "%s: %08lx", #expr, hr_);                                                                    \
  } while (0)

template <typename T> struct Ref {
  T *p = nullptr;
  Ref() = default;
  Ref(const Ref &) = delete;
  Ref &operator=(const Ref &) = delete;
  ~Ref() { reset(); }
  void reset() {
    if (p)
      p->Release();
    p = nullptr;
  }
  T **operator&() {
    reset();
    return &p;
  }
  T *operator->() const { return p; }
  operator T *() const { return p; }
};

struct Gpu {
  Ref<ID3D11Device> dev;
  Ref<ID3D11DeviceContext> ctx;

  HRESULT open() {
    D3D_FEATURE_LEVEL level = D3D_FEATURE_LEVEL_11_0;
    return D3D11CreateDevice(nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr, 0, &level, 1, D3D11_SDK_VERSION, &dev, nullptr, &ctx);
  }

  HRESULT buffer(ID3D11Buffer **out, UINT size, UINT bind, UINT misc = 0, UINT stride = 0, const void *data = nullptr) {
    D3D11_BUFFER_DESC desc = {size, D3D11_USAGE_DEFAULT, bind, 0, misc, stride};
    D3D11_SUBRESOURCE_DATA init = {data, 0, 0};
    return dev->CreateBuffer(&desc, data ? &init : nullptr, out);
  }

  // a structured buffer of uints with a view of the elements first..first + count
  HRESULT uints(ID3D11Buffer **buf, ID3D11UnorderedAccessView **uav, UINT total, UINT first, UINT count) {
    std::vector<uint32_t> zero(total);
    HRESULT hr = buffer(buf, total * 4, D3D11_BIND_UNORDERED_ACCESS, D3D11_RESOURCE_MISC_BUFFER_STRUCTURED, 4, zero.data());
    if (FAILED(hr))
      return hr;
    D3D11_UNORDERED_ACCESS_VIEW_DESC desc = {};
    desc.ViewDimension = D3D11_UAV_DIMENSION_BUFFER;
    desc.Buffer = {first, count, 0};
    return dev->CreateUnorderedAccessView(*buf, &desc, uav);
  }

  HRESULT texture(ID3D11Texture2D **out, UINT w, UINT h, UINT mips, DXGI_FORMAT format, UINT bind,
                  D3D11_USAGE usage = D3D11_USAGE_DEFAULT, const D3D11_SUBRESOURCE_DATA *init = nullptr, UINT misc = 0) {
    D3D11_TEXTURE2D_DESC desc = {w, h, mips, 1, format, {1, 0}, usage, bind, 0, misc};
    if (usage == D3D11_USAGE_STAGING)
      desc.CPUAccessFlags = D3D11_CPU_ACCESS_READ | D3D11_CPU_ACCESS_WRITE;
    return dev->CreateTexture2D(&desc, init, out);
  }

  void params(UINT x, UINT y = 0, UINT z = 0, UINT w = 0) {
    UINT data[4] = {x, y, z, w};
    Ref<ID3D11Buffer> cb;
    buffer(&cb, 16, D3D11_BIND_CONSTANT_BUFFER, 0, 0, data);
    ID3D11Buffer *raw = cb;
    ctx->CSSetConstantBuffers(0, 1, &raw);
    ctx->VSSetConstantBuffers(0, 1, &raw);
  }

  template <size_t N> HRESULT cs(const BYTE (&code)[N]) {
    Ref<ID3D11ComputeShader> shader;
    HRESULT hr = dev->CreateComputeShader(code, N, nullptr, &shader);
    ctx->CSSetShader(shader, nullptr, 0);
    return hr;
  }

  void uav(UINT slot, ID3D11UnorderedAccessView *view, UINT count = ~0u) { ctx->CSSetUnorderedAccessViews(slot, 1, &view, &count); }

  std::vector<uint32_t> read(ID3D11Buffer *buf) {
    D3D11_BUFFER_DESC desc;
    buf->GetDesc(&desc);
    D3D11_BUFFER_DESC copy = {desc.ByteWidth, D3D11_USAGE_STAGING, 0, D3D11_CPU_ACCESS_READ, 0, 0};
    std::vector<uint32_t> out(desc.ByteWidth / 4, 0xeeeeeeee);
    Ref<ID3D11Buffer> staging;
    D3D11_MAPPED_SUBRESOURCE map;
    if (FAILED(dev->CreateBuffer(&copy, nullptr, &staging)))
      return out;
    ctx->CopyResource(staging, buf);
    if (SUCCEEDED(ctx->Map(staging, 0, D3D11_MAP_READ, 0, &map))) {
      memcpy(out.data(), map.pData, desc.ByteWidth);
      ctx->Unmap(staging, 0);
    }
    return out;
  }

  // the rows of one mip, `row` bytes each
  std::vector<uint8_t> read(ID3D11Texture2D *tex, UINT mip, UINT row, UINT rows) {
    D3D11_TEXTURE2D_DESC desc;
    tex->GetDesc(&desc);
    std::vector<uint8_t> out(row * rows, 0xee);
    Ref<ID3D11Texture2D> staging;
    D3D11_MAPPED_SUBRESOURCE map;
    if (FAILED(texture(&staging, desc.Width, desc.Height, desc.MipLevels, desc.Format, 0, D3D11_USAGE_STAGING)))
      return out;
    ctx->CopyResource(staging, tex);
    if (SUCCEEDED(ctx->Map(staging, mip, D3D11_MAP_READ, 0, &map))) {
      for (UINT y = 0; y < rows; y++)
        memcpy(&out[y * row], (char *)map.pData + y * map.RowPitch, row);
      ctx->Unmap(staging, mip);
    }
    return out;
  }
};

// a target with a depth buffer, and the triangle that covers it
struct Scene {
  Ref<ID3D11Texture2D> color, depth;
  Ref<ID3D11RenderTargetView> rtv;
  Ref<ID3D11DepthStencilView> dsv;
  Ref<ID3D11VertexShader> vs;
  Ref<ID3D11DepthStencilState> off, on;
  Ref<ID3D11RasterizerState> raster;

  int open(Gpu &g, UINT size = 16) {
    HR(g.texture(&color, size, size, 1, DXGI_FORMAT_R8G8B8A8_UNORM, D3D11_BIND_RENDER_TARGET));
    HR(g.texture(&depth, size, size, 1, DXGI_FORMAT_D32_FLOAT, D3D11_BIND_DEPTH_STENCIL));
    HR(g.dev->CreateRenderTargetView(color, nullptr, &rtv));
    HR(g.dev->CreateDepthStencilView(depth, nullptr, &dsv));
    HR(g.dev->CreateVertexShader(vs_full, sizeof vs_full, nullptr, &vs));
    D3D11_DEPTH_STENCIL_DESC desc = {};
    desc.DepthFunc = D3D11_COMPARISON_LESS;
    desc.DepthWriteMask = D3D11_DEPTH_WRITE_MASK_ALL;
    HR(g.dev->CreateDepthStencilState(&desc, &off));
    desc.DepthEnable = TRUE;
    HR(g.dev->CreateDepthStencilState(&desc, &on));
    D3D11_RASTERIZER_DESC both_sides = {D3D11_FILL_SOLID, D3D11_CULL_NONE};
    both_sides.DepthClipEnable = TRUE;
    HR(g.dev->CreateRasterizerState(&both_sides, &raster)); // the triangle is a back face
    g.ctx->RSSetState(raster);
    D3D11_VIEWPORT view = {0, 0, float(size), float(size), 0, 1};
    g.ctx->RSSetViewports(1, &view);
    g.ctx->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    g.ctx->VSSetShader(vs, nullptr, 0);
    const float black[4] = {};
    g.ctx->ClearRenderTargetView(rtv, black);
    ID3D11RenderTargetView *target = rtv;
    g.ctx->OMSetRenderTargets(1, &target, dsv);
    return OK;
  }
};
#define SCENE(name, ...)                                                                                               \
  Scene name;                                                                                                          \
  if (int r_ = name.open(__VA_ARGS__))                                                                                 \
  return r_

// a virtual Mac's GPU can do copies and clears, but a dispatch or a draw is a GPU hang there
static bool shaders_run(Gpu &g) {
  Ref<ID3D11Buffer> buf;
  Ref<ID3D11UnorderedAccessView> uav;
  if (FAILED(g.uints(&buf, &uav, 4, 0, 4)) || FAILED(g.cs(cs_write_bound)))
    return false;
  g.uav(4, uav);
  g.ctx->Dispatch(1, 1, 1);
  return g.read(buf)[1] == 2;
}

static bool wait_query(ID3D11DeviceContext *ctx, ID3D11Asynchronous *query, void *data, UINT size, DWORD ms) {
  ctx->Flush();
  for (DWORD start = GetTickCount(); GetTickCount() - start < ms; Sleep(1))
    if (ctx->GetData(query, data, size, 0) == S_OK)
      return true;
  return false;
}

/* ---- queries, command lists, lifetimes ---- */

// the draws are in one command buffer, the end of the query in the next
static int t_query_end_after_flush(Gpu &g) {
  SCENE(s, g);
  D3D11_QUERY_DESC desc = {D3D11_QUERY_OCCLUSION, 0};
  Ref<ID3D11Query> query;
  Ref<ID3D11PixelShader> ps;
  HR(g.dev->CreateQuery(&desc, &query));
  HR(g.dev->CreatePixelShader(ps_white, sizeof ps_white, nullptr, &ps));
  g.ctx->PSSetShader(ps, nullptr, 0);
  g.ctx->OMSetDepthStencilState(s.off, 0);
  g.ctx->Begin(query);
  g.ctx->Draw(3, 0);
  g.ctx->Flush();
  g.ctx->End(query);
  UINT64 count = 0;
  CHECK(wait_query(g.ctx, query, &count, sizeof count, 3000), "the query has no result after 3 s");
  if (count != 256) {
    Gpu fresh;
    HR(fresh.open());
    CHECK(!shaders_run(fresh), "%llu samples, not 256", count);
  }
  return OK;
}

// FinishCommandList ends the queries that are still open
static int t_cmdlist_open_queries(Gpu &g) {
  D3D11_QUERY_DESC desc = {D3D11_QUERY_OCCLUSION, 0};
  for (int round = 0; round < 50; round++) {
    Ref<ID3D11DeviceContext> deferred;
    Ref<ID3D11CommandList> list;
    Ref<ID3D11Query> query[16];
    HR(g.dev->CreateDeferredContext(0, &deferred));
    for (auto &q : query) {
      HR(g.dev->CreateQuery(&desc, &q));
      deferred->Begin(q);
    }
    HR(deferred->FinishCommandList(FALSE, &list));
    g.ctx->ExecuteCommandList(list, FALSE);
    UINT64 count;
    for (auto &q : query)
      CHECK(wait_query(g.ctx, q, &count, sizeof count, 3000), "round %d: no result", round);
  }
  return OK;
}

// a device that goes right after its creation, and right after a draw
static int t_device_release(Gpu &) {
  for (int round = 0; round < 60; round++) {
    Gpu g;
    HR(g.open());
    if (round & 1) {
      SCENE(s, g);
      Ref<ID3D11PixelShader> ps;
      HR(g.dev->CreatePixelShader(ps_white, sizeof ps_white, nullptr, &ps));
      g.ctx->PSSetShader(ps, nullptr, 0);
      g.ctx->Draw(3, 0);
      g.ctx->Flush();
    }
  }
  return OK;
}

static int t_shared_texture_freed(Gpu &g) {
  Ref<ID3D11Texture2D> tex;
  if (FAILED(g.texture(&tex, 16, 16, 1, DXGI_FORMAT_R8G8B8A8_UNORM, D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE,
                       D3D11_USAGE_DEFAULT, nullptr, D3D11_RESOURCE_MISC_SHARED)))
    return SKIP;
  Ref<IDXGIResource> res;
  HR(tex->QueryInterface(__uuidof(IDXGIResource), (void **)&res));
  HANDLE handle;
  HR(res->GetSharedHandle(&handle));
  ID3D11Texture2D *opened;
  HR(g.dev->OpenSharedResource(handle, __uuidof(ID3D11Texture2D), (void **)&opened));
  ULONG left = opened->Release();
  CHECK(left == 0, "%lu references left after the only Release()", left);
  return OK;
}

static int t_fence_event(Gpu &g) {
  Ref<ID3D11Device5> dev;
  Ref<ID3D11DeviceContext4> ctx;
  Ref<ID3D11Fence> fence;
  if (FAILED(g.dev->QueryInterface(__uuidof(ID3D11Device5), (void **)&dev)) ||
      FAILED(g.ctx->QueryInterface(__uuidof(ID3D11DeviceContext4), (void **)&ctx)) ||
      FAILED(dev->CreateFence(0, D3D11_FENCE_FLAG_NONE, __uuidof(ID3D11Fence), (void **)&fence)))
    return SKIP;
  HR(ctx->Signal(fence, 1));
  ctx->Flush();
  for (int i = 0; i < 3000 && fence->GetCompletedValue() < 1; i++)
    Sleep(1);
  CHECK(fence->GetCompletedValue() == 1, "the fence did not get its value");
  int late = 0;
  for (int i = 0; i < 200; i++) {
    HANDLE event = CreateEventW(nullptr, FALSE, FALSE, nullptr);
    HR(fence->SetEventOnCompletion(1, event));
    if (WaitForSingleObject(event, 0) != WAIT_OBJECT_0) {
      late++;
      WaitForSingleObject(event, 1000);
    }
    CloseHandle(event);
  }
  CHECK(!late, "%d of 200 events of a value that was reached were not set by the call", late);
  return OK;
}

/* ---- bindings ---- */

static int t_srv_to_target(Gpu &g) {
  Ref<ID3D11Texture2D> plain, target;
  Ref<ID3D11ShaderResourceView> plain_view, target_view;
  Ref<ID3D11RenderTargetView> rtv;
  HR(g.texture(&plain, 16, 16, 1, DXGI_FORMAT_R8G8B8A8_UNORM, D3D11_BIND_SHADER_RESOURCE));
  HR(g.texture(&target, 16, 16, 1, DXGI_FORMAT_R8G8B8A8_UNORM, D3D11_BIND_SHADER_RESOURCE | D3D11_BIND_RENDER_TARGET));
  HR(g.dev->CreateShaderResourceView(plain, nullptr, &plain_view));
  HR(g.dev->CreateShaderResourceView(target, nullptr, &target_view));
  HR(g.dev->CreateRenderTargetView(target, nullptr, &rtv));
  ID3D11ShaderResourceView *view = plain_view;
  g.ctx->PSSetShaderResources(0, 1, &view);
  view = target_view;
  g.ctx->PSSetShaderResources(0, 1, &view); // over the other one
  ID3D11RenderTargetView *raw = rtv;
  g.ctx->OMSetRenderTargets(1, &raw, nullptr);
  Ref<ID3D11ShaderResourceView> now;
  g.ctx->PSGetShaderResources(0, 1, &now);
  CHECK(!now, "a render target is still bound as a shader resource");
  return OK;
}

static int t_uav_to_target(Gpu &g) {
  Ref<ID3D11Texture2D> tex;
  Ref<ID3D11UnorderedAccessView> uav, now;
  Ref<ID3D11RenderTargetView> rtv;
  HR(g.texture(&tex, 16, 16, 1, DXGI_FORMAT_R8G8B8A8_UNORM, D3D11_BIND_UNORDERED_ACCESS | D3D11_BIND_RENDER_TARGET));
  HR(g.dev->CreateUnorderedAccessView(tex, nullptr, &uav));
  HR(g.dev->CreateRenderTargetView(tex, nullptr, &rtv));
  ID3D11UnorderedAccessView *raw = uav;
  g.ctx->OMSetRenderTargetsAndUnorderedAccessViews(0, nullptr, nullptr, 1, 1, &raw, nullptr);
  ID3D11RenderTargetView *target = rtv;
  g.ctx->OMSetRenderTargetsAndUnorderedAccessViews(1, &target, nullptr, 0, D3D11_KEEP_UNORDERED_ACCESS_VIEWS, nullptr, nullptr);
  g.ctx->OMGetRenderTargetsAndUnorderedAccessViews(0, nullptr, nullptr, 1, 1, &now);
  CHECK(!now, "a render target is still bound for unordered access");
  return OK;
}

// a write without a view lands nowhere, not in the buffer that was bound before
static int t_unbound_uav(Gpu &g) {
  Ref<ID3D11Buffer> buf;
  Ref<ID3D11UnorderedAccessView> uav;
  HR(g.uints(&buf, &uav, 64, 0, 64));
  HR(g.cs(cs_write_bound));
  g.uav(4, uav);
  g.ctx->Dispatch(1, 1, 1);
  g.uav(4, nullptr);
  HR(g.cs(cs_write_unbound));
  g.ctx->Dispatch(1, 1, 1);
  auto data = g.read(buf);
  CHECK(data[0] == 1 && data[1] == 2, "%x %x, not 1 2", data[0], data[1]);
  return OK;
}

/* ---- draws ---- */

// without a pixel shader, after a draw with the tests off
static int t_depth_only(Gpu &g) {
  SCENE(s, g);
  g.params(64);
  g.ctx->ClearDepthStencilView(s.dsv, D3D11_CLEAR_DEPTH, 1, 0);
  g.ctx->PSSetShader(nullptr, nullptr, 0);
  g.ctx->OMSetDepthStencilState(s.off, 0);
  g.ctx->Draw(3, 0);
  g.ctx->OMSetDepthStencilState(s.on, 0);
  g.ctx->Draw(3, 0);
  auto data = g.read(s.depth, 0, 64, 16);
  float depth;
  memcpy(&depth, &data[64 * 8 + 32], 4);
  CHECK(depth == 0.25f, "depth %g, not 0.25: the draw was lost", depth);
  return OK;
}

// [earlydepthstencil] ignores the depth that the shader writes
static int t_early_depth(Gpu &g) {
  SCENE(s, g);
  g.params(64);
  Ref<ID3D11PixelShader> ps;
  HR(g.dev->CreatePixelShader(ps_early_depth, sizeof ps_early_depth, nullptr, &ps));
  g.ctx->ClearDepthStencilView(s.dsv, D3D11_CLEAR_DEPTH, 0.5f, 0);
  g.ctx->PSSetShader(ps, nullptr, 0);
  g.ctx->OMSetDepthStencilState(s.on, 0);
  g.ctx->Draw(3, 0);
  auto color = g.read(s.color, 0, 64, 16), data = g.read(s.depth, 0, 64, 16);
  float depth;
  memcpy(&depth, &data[64 * 8 + 32], 4);
  CHECK(depth == 0.25f && color[64 * 8 + 32] == 255, "depth %g, color %d, not 0.25 and 255", depth, color[64 * 8 + 32]);
  return OK;
}

// a geometry shader's draw without indices behind one with indices
static int t_gs_index_switch(Gpu &g) {
  SCENE(s, g);
  Ref<ID3D11GeometryShader> gs;
  Ref<ID3D11PixelShader> ps;
  if (FAILED(g.dev->CreateGeometryShader(gs_shift, sizeof gs_shift, nullptr, &gs)))
    return SKIP;
  HR(g.dev->CreatePixelShader(ps_white, sizeof ps_white, nullptr, &ps));
  uint16_t none[6] = {0, 0, 0, 0, 0, 0}, all[6] = {0, 1, 2, 0, 1, 2};
  Ref<ID3D11Buffer> degenerate, full;
  HR(g.buffer(&degenerate, sizeof none, D3D11_BIND_INDEX_BUFFER, 0, 0, none));
  HR(g.buffer(&full, sizeof all, D3D11_BIND_INDEX_BUFFER, 0, 0, all));
  g.ctx->GSSetShader(gs, nullptr, 0);
  g.ctx->PSSetShader(ps, nullptr, 0);
  g.ctx->OMSetDepthStencilState(s.off, 0);
  g.ctx->IASetIndexBuffer(full, DXGI_FORMAT_R16_UINT, 0);
  g.ctx->DrawIndexed(3, 0, 0);
  if (g.read(s.color, 0, 64, 16)[64 * 8 + 32] != 255)
    return SKIP; // no mesh shaders on this GPU
  const float black[4] = {};
  g.ctx->ClearRenderTargetView(s.rtv, black);
  g.ctx->IASetIndexBuffer(degenerate, DXGI_FORMAT_R16_UINT, 0);
  g.ctx->DrawIndexed(3, 0, 0); // draws nothing
  g.ctx->Draw(3, 0);           // covers the target
  CHECK(g.read(s.color, 0, 64, 16)[64 * 8 + 32] == 255, "the draw without indices used the index buffer");
  return OK;
}

/* ---- samplers, copies, initial data ---- */

static int sample(Gpu &g, UINT mip, UINT *value) {
  uint32_t top[16], low[4], last = 0xffffffff;
  memset(top, 0, sizeof top);
  for (auto &v : low)
    v = 0x80808080;
  D3D11_SUBRESOURCE_DATA init[3] = {{top, 16, 0}, {low, 8, 0}, {&last, 4, 0}};
  Ref<ID3D11Texture2D> tex;
  Ref<ID3D11ShaderResourceView> view;
  Ref<ID3D11Buffer> buf;
  Ref<ID3D11UnorderedAccessView> uav;
  HR(g.texture(&tex, 4, 4, 3, DXGI_FORMAT_R8G8B8A8_UNORM, D3D11_BIND_SHADER_RESOURCE, D3D11_USAGE_DEFAULT, init));
  HR(g.dev->CreateShaderResourceView(tex, nullptr, &view));
  HR(g.uints(&buf, &uav, 4, 0, 4));
  HR(g.cs(cs_sample));
  ID3D11ShaderResourceView *raw = view;
  g.ctx->CSSetShaderResources(0, 1, &raw);
  g.uav(0, uav);
  g.params(mip);
  g.ctx->Dispatch(1, 1, 1);
  *value = g.read(buf)[0];
  return OK;
}

static int t_no_sampler(Gpu &g) {
  UINT value;
  if (int r = sample(g, 2, &value))
    return r;
  CHECK(value == 255, "mip 2 without a sampler gave %u, not 255", value);
  return OK;
}

static int t_min_over_max_lod(Gpu &g) {
  D3D11_SAMPLER_DESC desc = {};
  desc.Filter = D3D11_FILTER_MIN_MAG_MIP_POINT;
  desc.AddressU = desc.AddressV = desc.AddressW = D3D11_TEXTURE_ADDRESS_CLAMP;
  desc.ComparisonFunc = D3D11_COMPARISON_NEVER;
  desc.MaxAnisotropy = 1;
  desc.MinLOD = 2;
  desc.MaxLOD = 0;
  Ref<ID3D11SamplerState> smp;
  HR(g.dev->CreateSamplerState(&desc, &smp));
  ID3D11SamplerState *raw = smp;
  g.ctx->CSSetSamplers(0, 1, &raw);
  UINT value;
  if (int r = sample(g, 0, &value))
    return r;
  CHECK(value == 255, "MinLOD 2, MaxLOD 0 gave %u, not the 255 of mip 2", value);
  return OK;
}

// one BC1 block into a mip of 2x2 texels
static int t_block_to_small_mip(Gpu &g) {
  const uint64_t block = 0x1122334455667788;
  std::vector<uint64_t> src_data(4, block), zero(4, 0);
  D3D11_SUBRESOURCE_DATA src_init = {src_data.data(), 16, 0};
  D3D11_SUBRESOURCE_DATA dst_init[3] = {{zero.data(), 16, 0}, {zero.data(), 8, 0}, {zero.data(), 8, 0}};
  Ref<ID3D11Texture2D> src, dst;
  HR(g.texture(&src, 8, 8, 1, DXGI_FORMAT_BC1_UNORM, D3D11_BIND_SHADER_RESOURCE, D3D11_USAGE_DEFAULT, &src_init));
  HR(g.texture(&dst, 8, 8, 3, DXGI_FORMAT_BC1_UNORM, D3D11_BIND_SHADER_RESOURCE, D3D11_USAGE_DEFAULT, dst_init));
  D3D11_BOX box = {0, 0, 0, 4, 4, 1};
  g.ctx->CopySubresourceRegion(dst, 2, 0, 0, 0, src, 0, &box);
  uint64_t got;
  memcpy(&got, g.read(dst, 2, 8, 1).data(), 8);
  CHECK(got == block, "the block for the 2x2 mip is %llx, not %llx", got, block);
  return OK;
}

// uint texels (a block each) into a BC staging texture, and between two of these
static int t_block_staging(Gpu &g) {
  std::vector<uint64_t> data = {0x1111111111111111, 0x2222222222222222, 0x3333333333333333, 0x4444444444444444};
  D3D11_SUBRESOURCE_DATA init = {data.data(), 16, 0};
  Ref<ID3D11Texture2D> src, first, second;
  HR(g.texture(&src, 2, 2, 1, DXGI_FORMAT_R32G32_UINT, D3D11_BIND_SHADER_RESOURCE, D3D11_USAGE_DEFAULT, &init));
  HR(g.texture(&first, 8, 8, 1, DXGI_FORMAT_BC1_UNORM, 0, D3D11_USAGE_STAGING));
  HR(g.texture(&second, 8, 8, 1, DXGI_FORMAT_BC1_UNORM, 0, D3D11_USAGE_STAGING));
  g.ctx->CopySubresourceRegion(first, 0, 0, 0, 0, src, 0, nullptr);
  g.ctx->CopyResource(second, first);
  D3D11_MAPPED_SUBRESOURCE map;
  HR(g.ctx->Map(second, 0, D3D11_MAP_READ, 0, &map));
  bool same = !memcmp(map.pData, &data[0], 16) && !memcmp((char *)map.pData + map.RowPitch, &data[2], 16);
  g.ctx->Unmap(second, 0);
  CHECK(same, "the blocks did not arrive");
  return OK;
}

// formats of two families: Windows copies nothing
static int t_copy_other_format(Gpu &g) {
  uint32_t red = 0xff0000ff, zero = 0;
  D3D11_SUBRESOURCE_DATA a = {&red, 4, 0}, b = {&zero, 4, 0};
  Ref<ID3D11Texture2D> src, dst;
  HR(g.texture(&src, 1, 1, 1, DXGI_FORMAT_R8G8B8A8_UNORM, D3D11_BIND_SHADER_RESOURCE, D3D11_USAGE_DEFAULT, &a));
  HR(g.texture(&dst, 1, 1, 1, DXGI_FORMAT_R16G16_UNORM, D3D11_BIND_SHADER_RESOURCE, D3D11_USAGE_DEFAULT, &b));
  g.ctx->CopyResource(dst, src);
  uint32_t got;
  memcpy(&got, g.read(dst, 0, 4, 1).data(), 4);
  CHECK(!got, "R8G8B8A8 was copied to R16G16: %08x", got);
  return OK;
}

// a 1D texture's initial data has no use for a pitch
static int t_init_1d_no_pitch(Gpu &g) {
  uint32_t texels[4] = {0xff000040, 0xff000050, 0xff000060, 0xff000070};
  D3D11_SUBRESOURCE_DATA init = {texels, 0, 0};
  D3D11_TEXTURE1D_DESC desc = {4, 1, 1, DXGI_FORMAT_R8G8B8A8_UNORM, D3D11_USAGE_DEFAULT, D3D11_BIND_SHADER_RESOURCE, 0, 0};
  Ref<ID3D11Texture1D> tex;
  Ref<ID3D11ShaderResourceView> view;
  Ref<ID3D11Buffer> buf;
  Ref<ID3D11UnorderedAccessView> uav;
  HR(g.dev->CreateTexture1D(&desc, &init, &tex));
  HR(g.dev->CreateShaderResourceView(tex, nullptr, &view));
  HR(g.uints(&buf, &uav, 4, 0, 4));
  HR(g.cs(cs_load1d));
  ID3D11ShaderResourceView *raw = view;
  g.ctx->CSSetShaderResources(1, 1, &raw);
  g.uav(0, uav);
  g.ctx->Dispatch(1, 1, 1);
  auto got = g.read(buf);
  for (int i = 0; i < 4; i++)
    CHECK(got[i] == (texels[i] & 0xff), "texel %d is %x, not %x", i, got[i], texels[i] & 0xff);
  return OK;
}

/* ---- unordered access in shaders ---- */

// atomics behind the end of a view must not change the rest of the buffer
static int t_atomic_outside(Gpu &g) {
  Ref<ID3D11Buffer> buf, raw_buf;
  Ref<ID3D11UnorderedAccessView> uav, raw;
  HR(g.uints(&buf, &uav, 1024, 0, 512));
  std::vector<uint32_t> zero(1024);
  HR(g.buffer(&raw_buf, 4096, D3D11_BIND_UNORDERED_ACCESS, D3D11_RESOURCE_MISC_BUFFER_ALLOW_RAW_VIEWS, 0, zero.data()));
  D3D11_UNORDERED_ACCESS_VIEW_DESC desc = {DXGI_FORMAT_R32_TYPELESS, D3D11_UAV_DIMENSION_BUFFER, {}};
  desc.Buffer = {0, 512, D3D11_BUFFER_UAV_FLAG_RAW};
  HR(g.dev->CreateUnorderedAccessView(raw_buf, &desc, &raw));
  HR(g.cs(cs_oob_atomic));
  g.uav(0, uav);
  g.uav(1, raw);
  g.params(600, 600 * 4);
  g.ctx->Dispatch(1, 1, 1);
  g.params(10, 10 * 4); // inside, so that the test shows that these work
  g.ctx->Dispatch(1, 1, 1);
  auto a = g.read(buf), b = g.read(raw_buf);
  CHECK(a[10] == 1 && a[11] == 7 && b[10] == 1, "atomics inside the view: %u %u %u, not 1 7 1", a[10], a[11], b[10]);
  CHECK(!a[600] && !a[601] && !b[600], "atomics outside the view wrote %u %u %u", a[600], a[601], b[600]);
  return OK;
}

// a store behind the end of a view must not come back from a later load there
static int t_store_outside(Gpu &g) {
  Ref<ID3D11Buffer> buf, out;
  Ref<ID3D11UnorderedAccessView> uav, raw;
  HR(g.uints(&buf, &uav, 1024, 0, 512));
  std::vector<uint32_t> ones(64, 0xffffffff);
  HR(g.buffer(&out, 256, D3D11_BIND_UNORDERED_ACCESS, D3D11_RESOURCE_MISC_BUFFER_ALLOW_RAW_VIEWS, 0, ones.data()));
  D3D11_UNORDERED_ACCESS_VIEW_DESC desc = {DXGI_FORMAT_R32_TYPELESS, D3D11_UAV_DIMENSION_BUFFER, {}};
  desc.Buffer = {0, 64, D3D11_BUFFER_UAV_FLAG_RAW};
  HR(g.dev->CreateUnorderedAccessView(out, &desc, &raw));
  g.uav(0, uav);
  g.uav(1, raw);
  g.params(600);
  HR(g.cs(cs_oob_store));
  g.ctx->Dispatch(1, 1, 1);
  HR(g.cs(cs_oob_load));
  g.ctx->Dispatch(1, 1, 1);
  auto got = g.read(out), rest = g.read(buf);
  for (int i = 0; i < 64; i++) {
    CHECK(!rest[600 + i], "a store outside the view wrote %x", rest[600 + i]);
    CHECK(!got[i], "a load outside the view gave %x, not 0", got[i]);
  }
  return OK;
}

static int counted(Gpu &g, ID3D11Buffer **buf, ID3D11UnorderedAccessView **uav, UINT total) {
  HR(g.buffer(buf, total * 8, D3D11_BIND_UNORDERED_ACCESS, D3D11_RESOURCE_MISC_BUFFER_STRUCTURED, 8));
  D3D11_UNORDERED_ACCESS_VIEW_DESC desc = {};
  desc.ViewDimension = D3D11_UAV_DIMENSION_BUFFER;
  desc.Buffer = {0, total, D3D11_BUFFER_UAV_FLAG_COUNTER};
  HR(g.dev->CreateUnorderedAccessView(*buf, &desc, uav));
  return OK;
}

// a shader that uses nothing of a buffer but its counter
static int t_counter_alone(Gpu &g) {
  Ref<ID3D11Buffer> buf, count;
  Ref<ID3D11UnorderedAccessView> uav;
  if (int r = counted(g, &buf, &uav, 64))
    return r;
  uint32_t zero[4] = {};
  HR(g.buffer(&count, 16, D3D11_BIND_VERTEX_BUFFER, 0, 0, zero));
  HR(g.cs(cs_count_only));
  g.uav(2, uav, 0);
  g.ctx->Dispatch(4, 1, 1);
  g.ctx->CopyStructureCount(count, 0, uav);
  auto got = g.read(count);
  CHECK(got[0] == 256, "the counter is %u, not 256", got[0]);
  return OK;
}

// the first dispatch takes its numbers from the counter before the second one
static int t_counter_order(Gpu &g) {
  const UINT groups = 64, n = groups * 64;
  Ref<ID3D11Buffer> buf, out[2];
  Ref<ID3D11UnorderedAccessView> uav, out_uav[2];
  if (int r = counted(g, &buf, &uav, 64))
    return r;
  for (int i = 0; i < 2; i++)
    HR(g.uints(&out[i], &out_uav[i], 2 * n, 0, 2 * n));
  HR(g.cs(cs_count_take));
  g.uav(2, uav, 0);
  for (UINT i = 0; i < 2; i++) { // no other resource in common, so the counter alone orders them
    g.params(i ? 0 : 20000, i + 1);
    g.uav(0, out_uav[i]);
    g.ctx->Dispatch(groups, 1, 1);
  }
  auto first = g.read(out[0]);
  UINT wrong = 0;
  for (UINT i = 0; i < n; i++)
    wrong += first[i] == 0;
  CHECK(!wrong, "%u of the first %u numbers went to the second dispatch", wrong, n);
  return OK;
}

static int texel(Gpu &g, const BYTE *code, size_t size, UINT start, UINT want, UINT want_old, bool has_old) {
  const UINT dim = 512;
  Ref<ID3D11ComputeShader> shader;
  Ref<ID3D11Texture2D> tex;
  Ref<ID3D11UnorderedAccessView> tex_uav, old_uav;
  Ref<ID3D11Buffer> old;
  HR(g.dev->CreateComputeShader(code, size, nullptr, &shader));
  HR(g.texture(&tex, dim, dim, 1, DXGI_FORMAT_R32_UINT, D3D11_BIND_UNORDERED_ACCESS));
  HR(g.dev->CreateUnorderedAccessView(tex, nullptr, &tex_uav));
  HR(g.uints(&old, &old_uav, dim * dim, 0, dim * dim));
  g.params(0, 0, dim - 1, dim);
  UINT wrong = 0, wrong_old = 0;
  for (int round = 0; round < 20; round++) {
    const UINT clear[4] = {start, start, start, start};
    g.uav(3, nullptr);
    g.ctx->ClearUnorderedAccessViewUint(tex_uav, clear);
    g.ctx->CSSetShader(shader, nullptr, 0);
    g.uav(0, old_uav);
    g.uav(3, tex_uav);
    g.ctx->Dispatch(dim / 8, dim / 8, 1);
    auto got = g.read(tex, 0, dim * 4, dim);
    auto *v = (const uint32_t *)got.data();
    for (UINT i = 0; i < dim * dim; i++)
      wrong += v[i] != want;
    if (has_old)
      for (uint32_t o : g.read(old))
        wrong_old += o != want_old;
  }
  CHECK(!wrong && !wrong_old, "of %u texels %u have a wrong value, %u gave a wrong old value", 20 * dim * dim, wrong, wrong_old);
  return OK;
}
static int t_texel_store_store(Gpu &g) { return texel(g, cs_texel_store2, sizeof cs_texel_store2, 9, 2, 0, false); }
static int t_texel_load_store(Gpu &g) { return texel(g, cs_texel_swap, sizeof cs_texel_swap, 9, 0, 9, true); }
static int t_texel_atomic_store(Gpu &g) { return texel(g, cs_texel_atomic, sizeof cs_texel_atomic, 9, 3, 9, true); }

/* ---- */

#define ANY_GPU(name) {#name, t_##name, false}
#define SHADERS(name) {#name, t_##name, true}
static const struct {
  const char *name;
  int (*run)(Gpu &);
  bool shaders; // skipped where shaders do not run
} tests[] = {
    ANY_GPU(query_end_after_flush), ANY_GPU(cmdlist_open_queries), ANY_GPU(device_release),
    ANY_GPU(shared_texture_freed), ANY_GPU(fence_event), ANY_GPU(srv_to_target), ANY_GPU(uav_to_target),
    ANY_GPU(block_to_small_mip), ANY_GPU(block_staging), ANY_GPU(copy_other_format),
    SHADERS(unbound_uav), SHADERS(depth_only), SHADERS(early_depth), SHADERS(gs_index_switch), SHADERS(no_sampler),
    SHADERS(min_over_max_lod), SHADERS(init_1d_no_pitch), SHADERS(atomic_outside), SHADERS(store_outside),
    SHADERS(counter_alone), SHADERS(counter_order), SHADERS(texel_store_store), SHADERS(texel_load_store),
    SHADERS(texel_atomic_store),
};

static int run_child(const char *name) {
  char exe[MAX_PATH], line[MAX_PATH + 100];
  GetModuleFileNameA(nullptr, exe, sizeof exe);
  snprintf(line, sizeof line, "\"%s\" %s", exe, name);
  STARTUPINFOA start = {sizeof start};
  PROCESS_INFORMATION proc;
  if (!CreateProcessA(exe, line, nullptr, nullptr, TRUE, 0, nullptr, nullptr, &start, &proc))
    return -1;
  DWORD code = 0;
  if (WaitForSingleObject(proc.hProcess, 90000) != WAIT_OBJECT_0) {
    TerminateProcess(proc.hProcess, 99);
    code = 0xdead;
  } else {
    GetExitCodeProcess(proc.hProcess, &code);
  }
  CloseHandle(proc.hThread);
  CloseHandle(proc.hProcess);
  return int(code);
}

int main(int argc, char **argv) {
  setvbuf(stdout, nullptr, _IONBF, 0);
  if (argc > 1) {
    bool probed = false;
    for (auto &t : tests) {
      if (strcmp(t.name, argv[1]))
        continue;
      for (int i = argc > 2 ? atoi(argv[2]) : 1; i > 0; i--) {
        Gpu g;
        HRESULT hr = g.open();
        if (FAILED(hr)) {
          printf("  no device: %08lx\n", hr);
          return 98;
        }
        if (t.shaders && !probed) {
          Gpu probe;
          if (FAILED(probe.open()) || !shaders_run(probe)) {
            printf("  shaders do not run on this GPU\n");
            return SKIP;
          }
          probed = true;
        }
        if (int r = t.run(g))
          return r;
      }
      return OK;
    }
    printf("no test %s\n", argv[1]);
    return 97;
  }
  int bad = 0, skipped = 0;
  for (auto &t : tests) {
    int r = run_child(t.name);
    const char *word = r == OK ? "ok" : r == SKIP ? "skipped" : r == FAIL ? "FAIL" : r == 0xdead ? "HANG" : "CRASH";
    printf("%-24s %s", t.name, word);
    if (r != OK && r != FAIL && r != SKIP && r != 0xdead)
      printf(" (exit code %x)", r);
    printf("\n");
    bad += r != OK && r != SKIP;
    skipped += r == SKIP;
  }
  printf("%d of %d failed, %d skipped\n", bad, int(sizeof tests / sizeof *tests), skipped);
  return bad;
}
