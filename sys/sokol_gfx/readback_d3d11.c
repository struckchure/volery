// D3D11 readback (spec §3.9): copy the texture into a staging texture on
// sokol's device context, map it, and copy rows (row pitch may exceed
// width * 4). D3D11 stores the top row first. Synchronous.
bool volery_d3d11_read_image(const void* texture, int width, int height, unsigned char* out) {
    ID3D11Texture2D* tex = (ID3D11Texture2D*)texture;
    ID3D11Device* dev = (ID3D11Device*)sg_d3d11_device();
    ID3D11DeviceContext* ctx = (ID3D11DeviceContext*)sg_d3d11_device_context();
    if (!tex || !dev || !ctx) { return false; }
    D3D11_TEXTURE2D_DESC td;
    tex->lpVtbl->GetDesc(tex, &td);
    if (td.Format != DXGI_FORMAT_R8G8B8A8_UNORM) { return false; }
    td.Usage = D3D11_USAGE_STAGING;
    td.BindFlags = 0;
    td.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
    td.MiscFlags = 0;
    ID3D11Texture2D* staging = 0;
    if (FAILED(dev->lpVtbl->CreateTexture2D(dev, &td, NULL, &staging))) { return false; }
    ctx->lpVtbl->CopyResource(ctx, (ID3D11Resource*)staging, (ID3D11Resource*)tex);
    D3D11_MAPPED_SUBRESOURCE m;
    HRESULT hr = ctx->lpVtbl->Map(ctx, (ID3D11Resource*)staging, 0, D3D11_MAP_READ, 0, &m);
    if (SUCCEEDED(hr)) {
        size_t row = (size_t)width * 4;
        for (int y = 0; y < height; y++) {
            memcpy(out + (size_t)y * row, (const unsigned char*)m.pData + (size_t)y * m.RowPitch, row);
        }
        ctx->lpVtbl->Unmap(ctx, (ID3D11Resource*)staging, 0);
    }
    staging->lpVtbl->Release(staging);
    return SUCCEEDED(hr);
}
