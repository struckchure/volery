// GPU timer on D3D11 (T14b): D3D11_QUERY_TIMESTAMP per mark, one
// TIMESTAMP_DISJOINT query per frame for the tick frequency. Marks can go
// anywhere, so spans inside passes work. Untested on this project's macOS
// machines (tasks/30-11-26-non-macos-verification-todo.md).
#include <stdlib.h>

#define VOLERY_TIMER_FRAMES 16

typedef struct volery_d3d11_timer {
    int slots;
    ID3D11Query** queries;
    unsigned char* marked;
    ID3D11Query* disjoint[VOLERY_TIMER_FRAMES];
} volery_d3d11_timer;

static ID3D11Query* volery_d3d11_query(D3D11_QUERY kind) {
    ID3D11Device* dev = (ID3D11Device*)sg_d3d11_device();
    D3D11_QUERY_DESC d = {kind, 0};
    ID3D11Query* q = NULL;
    if (dev == NULL || FAILED(dev->lpVtbl->CreateQuery(dev, &d, &q))) { return NULL; }
    return q;
}

void volery_timer_destroy(void* timer);

void* volery_timer_create(int slots) {
    volery_d3d11_timer* t = (volery_d3d11_timer*)calloc(1, sizeof(volery_d3d11_timer));
    t->slots = slots;
    t->queries = (ID3D11Query**)calloc((size_t)slots, sizeof(ID3D11Query*));
    t->marked = (unsigned char*)calloc((size_t)slots, 1);
    for (int i = 0; i < slots; i++) {
        t->queries[i] = volery_d3d11_query(D3D11_QUERY_TIMESTAMP);
        if (t->queries[i] == NULL) { volery_timer_destroy(t); return NULL; }
    }
    for (int i = 0; i < VOLERY_TIMER_FRAMES; i++) {
        t->disjoint[i] = volery_d3d11_query(D3D11_QUERY_TIMESTAMP_DISJOINT);
        if (t->disjoint[i] == NULL) { volery_timer_destroy(t); return NULL; }
    }
    return t;
}

void volery_timer_destroy(void* timer) {
    volery_d3d11_timer* t = (volery_d3d11_timer*)timer;
    if (t == NULL) { return; }
    for (int i = 0; i < t->slots; i++) {
        if (t->queries[i]) { t->queries[i]->lpVtbl->Release(t->queries[i]); }
    }
    for (int i = 0; i < VOLERY_TIMER_FRAMES; i++) {
        if (t->disjoint[i]) { t->disjoint[i]->lpVtbl->Release(t->disjoint[i]); }
    }
    free(t->queries);
    free(t->marked);
    free(t);
}

int volery_timer_spans(void) { return 1; }
void volery_timer_flush_held(void) {}
// No clock to read outside queries: Tracy gets no GPU context.
uint64_t volery_timer_now(void* timer) { (void)timer; return 0; }

void volery_timer_frame_begin(void* timer, int frame) {
    volery_d3d11_timer* t = (volery_d3d11_timer*)timer;
    ID3D11DeviceContext* ctx = (ID3D11DeviceContext*)sg_d3d11_device_context();
    ctx->lpVtbl->Begin(ctx, (ID3D11Asynchronous*)t->disjoint[frame % VOLERY_TIMER_FRAMES]);
}

void volery_timer_frame_end(void* timer, int frame) {
    volery_d3d11_timer* t = (volery_d3d11_timer*)timer;
    ID3D11DeviceContext* ctx = (ID3D11DeviceContext*)sg_d3d11_device_context();
    ctx->lpVtbl->End(ctx, (ID3D11Asynchronous*)t->disjoint[frame % VOLERY_TIMER_FRAMES]);
}

bool volery_timer_mark(void* timer, int slot, const void* after, bool hold) {
    (void)after; (void)hold;
    volery_d3d11_timer* t = (volery_d3d11_timer*)timer;
    if (slot < 0 || slot >= t->slots) { return false; }
    ID3D11DeviceContext* ctx = (ID3D11DeviceContext*)sg_d3d11_device_context();
    ctx->lpVtbl->End(ctx, (ID3D11Asynchronous*)t->queries[slot]);
    t->marked[slot] = 1;
    return true;
}

int volery_timer_read(void* timer, int slot, int frame, uint64_t* ns) {
    volery_d3d11_timer* t = (volery_d3d11_timer*)timer;
    if (slot < 0 || slot >= t->slots || !t->marked[slot]) { return -1; }
    ID3D11DeviceContext* ctx = (ID3D11DeviceContext*)sg_d3d11_device_context();
    D3D11_QUERY_DATA_TIMESTAMP_DISJOINT dj;
    HRESULT hr = ctx->lpVtbl->GetData(ctx, (ID3D11Asynchronous*)t->disjoint[frame % VOLERY_TIMER_FRAMES],
        &dj, sizeof(dj), D3D11_ASYNC_GETDATA_DONOTFLUSH);
    if (hr == S_FALSE) { return 0; }
    if (FAILED(hr) || dj.Disjoint || dj.Frequency == 0) { return -1; }
    UINT64 ticks = 0;
    hr = ctx->lpVtbl->GetData(ctx, (ID3D11Asynchronous*)t->queries[slot], &ticks, sizeof(ticks),
        D3D11_ASYNC_GETDATA_DONOTFLUSH);
    if (hr == S_FALSE) { return 0; }
    if (FAILED(hr)) { return -1; }
    *ns = (uint64_t)((double)ticks * 1e9 / (double)dj.Frequency);
    return 1;
}
