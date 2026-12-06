# Serve web builds with Veb: tasks

Plan: [06-12-26-volery-veb-preview-plan.md](06-12-26-volery-veb-preview-plan.md).

- [x] **CLI20:** Replace the HTTP loop with Veb and make browser opening
  opt-in. Verified GET/HEAD, WASM MIME type, artifact filtering, timeout
  shutdown, and that the default run does not invoke a browser opener.
- [x] **CLI21:** Build and launch a fresh project's starter on desktop and
  web. The pinned snapshot was cloned from GitHub; pinned vendor sources
  were fetched from local mirrors for the smoke test. A cold web build
  initialized SDL and compiled the missing libraries automatically.
  Installed `~/local-exec/volery` served that build with Veb, captured a
  WebGL2 frame in headless Chrome, and closed its listener on Ctrl-C.
