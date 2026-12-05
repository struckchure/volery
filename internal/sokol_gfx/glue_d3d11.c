// D3D11 side of the window/render split (spec §3.8), following sokol_app's
// D3D11 code: a device (hardware, falling back to WARP when there is none,
// as on CI), a flip-model DXGI swapchain on the window's HWND, the back
// buffer's render-target view and a depth-stencil texture. Presents with
// IDXGISwapChain::Present. Included after volery_sokol.c, so sokol has
// pulled in d3d11.h and dxgi.h. One device; one surface (swapchain, views,
// depth) per window HWND, as for Metal.
// Plain C: COM calls go through lpVtbl.

static const IID volery_IID_ID3D11Texture2D = { 0x6f15aaf2,0xd208,0x4e89, {0x9a,0xb4,0x48,0x95,0x35,0xd3,0x4f,0x9c} };
static const IID volery_IID_IDXGIDevice1 = { 0x77db970f,0x6276,0x48ba, {0xba,0x28,0x07,0x01,0x43,0xb4,0x39,0x2c} };
static const IID volery_IID_IDXGIFactory = { 0x7b7166ec,0x21c7,0x44ae, {0xb2,0x1a,0xc9,0xae,0x32,0x1a,0xe3,0x69} };

static ID3D11Device* volery_d3d11_device_;
static ID3D11DeviceContext* volery_d3d11_context_;
static bool volery_d3d11_warp_;

// A window's swapchain and the views sokol renders into.
typedef struct volery_d3d11_surface {
    IDXGISwapChain* swapchain;
    ID3D11Texture2D* rt;
    ID3D11RenderTargetView* rtv;
    ID3D11Texture2D* ds;
    ID3D11DepthStencilView* dsv;
} volery_d3d11_surface;

#define VOLERY_RELEASE(p) do { if (p) { (p)->lpVtbl->Release(p); (p) = 0; } } while (0)

static HRESULT volery_d3d11_create_device(D3D_DRIVER_TYPE type) {
    const D3D_FEATURE_LEVEL levels[] = { D3D_FEATURE_LEVEL_11_1, D3D_FEATURE_LEVEL_11_0 };
    D3D_FEATURE_LEVEL got;
    return D3D11CreateDevice(NULL, type, NULL,
        D3D11_CREATE_DEVICE_SINGLETHREADED | D3D11_CREATE_DEVICE_BGRA_SUPPORT,
        levels, 2, D3D11_SDK_VERSION, &volery_d3d11_device_, &got, &volery_d3d11_context_);
}

static bool volery_d3d11_create_targets(volery_d3d11_surface* s, int width, int height) {
    HRESULT hr = s->swapchain->lpVtbl->GetBuffer(s->swapchain, 0,
        &volery_IID_ID3D11Texture2D, (void**)&s->rt);
    if (FAILED(hr)) { return false; }
    hr = volery_d3d11_device_->lpVtbl->CreateRenderTargetView(volery_d3d11_device_,
        (ID3D11Resource*)s->rt, NULL, &s->rtv);
    if (FAILED(hr)) { return false; }
    D3D11_TEXTURE2D_DESC td;
    memset(&td, 0, sizeof(td));
    td.Width = (UINT)width;
    td.Height = (UINT)height;
    td.MipLevels = 1;
    td.ArraySize = 1;
    td.Format = DXGI_FORMAT_D24_UNORM_S8_UINT; // sokol's SG_PIXELFORMAT_DEPTH_STENCIL
    td.SampleDesc.Count = 1;
    td.Usage = D3D11_USAGE_DEFAULT;
    td.BindFlags = D3D11_BIND_DEPTH_STENCIL;
    hr = volery_d3d11_device_->lpVtbl->CreateTexture2D(volery_d3d11_device_, &td, NULL, &s->ds);
    if (FAILED(hr)) { return false; }
    hr = volery_d3d11_device_->lpVtbl->CreateDepthStencilView(volery_d3d11_device_,
        (ID3D11Resource*)s->ds, NULL, &s->dsv);
    return SUCCEEDED(hr);
}

static void volery_d3d11_release_targets(volery_d3d11_surface* s) {
    VOLERY_RELEASE(s->dsv);
    VOLERY_RELEASE(s->ds);
    VOLERY_RELEASE(s->rtv);
    VOLERY_RELEASE(s->rt);
}

// volery_d3d11_device_create builds the device (hardware, else WARP) once.
// Returns false on failure. `volery_d3d11_used_warp` reports the fallback.
bool volery_d3d11_device_create(void) {
    if (volery_d3d11_device_) { return true; }
    HRESULT hr = volery_d3d11_create_device(D3D_DRIVER_TYPE_HARDWARE);
    volery_d3d11_warp_ = false;
    if (FAILED(hr)) {
        hr = volery_d3d11_create_device(D3D_DRIVER_TYPE_WARP);
        volery_d3d11_warp_ = true;
    }
    return SUCCEEDED(hr);
}

// volery_d3d11_surface_create builds a flip-model swapchain on `hwnd` with
// its views; NULL on failure. The device must exist.
void* volery_d3d11_surface_create(void* hwnd, int width, int height) {
    if (!volery_d3d11_device_) { return NULL; }
    if (width < 1) { width = 1; }
    if (height < 1) { height = 1; }
    volery_d3d11_surface* s = (volery_d3d11_surface*)calloc(1, sizeof(volery_d3d11_surface));
    if (!s) { return NULL; }
    IDXGIDevice1* dxgi_device = 0;
    IDXGIAdapter* adapter = 0;
    IDXGIFactory* factory = 0;
    HRESULT hr = volery_d3d11_device_->lpVtbl->QueryInterface(volery_d3d11_device_, &volery_IID_IDXGIDevice1, (void**)&dxgi_device);
    if (SUCCEEDED(hr)) { hr = dxgi_device->lpVtbl->GetAdapter(dxgi_device, &adapter); }
    if (SUCCEEDED(hr)) { hr = adapter->lpVtbl->GetParent(adapter, &volery_IID_IDXGIFactory, (void**)&factory); }
    if (SUCCEEDED(hr)) {
        DXGI_SWAP_CHAIN_DESC sd;
        memset(&sd, 0, sizeof(sd));
        sd.BufferDesc.Width = (UINT)width;
        sd.BufferDesc.Height = (UINT)height;
        sd.BufferDesc.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
        sd.BufferDesc.RefreshRate.Numerator = 60;
        sd.BufferDesc.RefreshRate.Denominator = 1;
        sd.SampleDesc.Count = 1;
        sd.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
        sd.BufferCount = 2;
        sd.OutputWindow = (HWND)hwnd;
        sd.Windowed = TRUE;
        sd.SwapEffect = DXGI_SWAP_EFFECT_FLIP_DISCARD;
        hr = factory->lpVtbl->CreateSwapChain(factory, (IUnknown*)volery_d3d11_device_, &sd, &s->swapchain);
        if (SUCCEEDED(hr)) {
            // Stop DXGI's Alt-Enter fullscreen switch; the window side owns that.
            factory->lpVtbl->MakeWindowAssociation(factory, (HWND)hwnd, DXGI_MWA_NO_ALT_ENTER);
        }
    }
    VOLERY_RELEASE(factory);
    VOLERY_RELEASE(adapter);
    VOLERY_RELEASE(dxgi_device);
    if (FAILED(hr) || !volery_d3d11_create_targets(s, width, height)) {
        volery_d3d11_release_targets(s);
        VOLERY_RELEASE(s->swapchain);
        free(s);
        return NULL;
    }
    return s;
}

bool volery_d3d11_used_warp(void) { return volery_d3d11_warp_; }
const void* volery_d3d11_device(void) { return volery_d3d11_device_; }
const void* volery_d3d11_device_context(void) { return volery_d3d11_context_; }
const void* volery_d3d11_surface_render_view(void* s) { return ((volery_d3d11_surface*)s)->rtv; }
const void* volery_d3d11_surface_depth_stencil_view(void* s) { return ((volery_d3d11_surface*)s)->dsv; }

// volery_d3d11_surface_resize resizes the swapchain buffers and recreates
// the views.
bool volery_d3d11_surface_resize(void* handle, int width, int height) {
    volery_d3d11_surface* s = (volery_d3d11_surface*)handle;
    if (width < 1) { width = 1; }
    if (height < 1) { height = 1; }
    volery_d3d11_release_targets(s);
    HRESULT hr = s->swapchain->lpVtbl->ResizeBuffers(s->swapchain, 2,
        (UINT)width, (UINT)height, DXGI_FORMAT_B8G8R8A8_UNORM, 0);
    return SUCCEEDED(hr) && volery_d3d11_create_targets(s, width, height);
}

// volery_d3d11_surface_present shows the window's frame; `interval` 1 waits
// for vsync, 0 does not. The flip model rotates buffers; D3D11 keeps
// buffer 0's view valid across presents.
bool volery_d3d11_surface_present(void* handle, int interval) {
    volery_d3d11_surface* s = (volery_d3d11_surface*)handle;
    HRESULT hr = s->swapchain->lpVtbl->Present(s->swapchain, (UINT)interval, 0);
    return SUCCEEDED(hr);
}

void volery_d3d11_surface_destroy(void* handle) {
    if (!handle) { return; }
    volery_d3d11_surface* s = (volery_d3d11_surface*)handle;
    volery_d3d11_release_targets(s);
    VOLERY_RELEASE(s->swapchain);
    free(s);
}

// volery_d3d11_shutdown releases the device; destroy every surface first.
void volery_d3d11_shutdown(void) {
    VOLERY_RELEASE(volery_d3d11_context_);
    VOLERY_RELEASE(volery_d3d11_device_);
}
