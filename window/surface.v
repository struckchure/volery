module window

// MetalSurface carries the window's `CAMetalLayer`.
pub struct MetalSurface {
pub:
	layer voidptr
}

// D3d11Surface carries the window's `HWND`.
pub struct D3d11Surface {
pub:
	hwnd voidptr
}

// GlSurface presents through the backend's GL context: the render side
// draws to framebuffer 0 and calls `swap`.
pub struct GlSurface {
pub:
	swap fn () @[required]
}

// SurfaceHandles is what the render side gets from the window backend
// (the role of Bevy's `RawHandleWrapper`, D2): plain native handles, no
// backend types. The backend inserts it on a window entity once the OS
// window exists.
pub type SurfaceHandles = D3d11Surface | GlSurface | MetalSurface

// WindowSurface is the component holding a window's `SurfaceHandles`.
pub struct WindowSurface {
pub:
	handles SurfaceHandles
}
