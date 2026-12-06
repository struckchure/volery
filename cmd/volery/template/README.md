# Your first Volery game

- `src/main.v` configures the app and registers its systems.
- `src/scene.v` spawns the ground, posts, player, sun, and camera.
- `src/player.v` reads input and moves the cube.
- `src/follow_camera.v` handles the third-person camera.

Use WASD or the arrow keys to move the cube, Shift to run, and Q/E or mouse
drag to orbit the camera. No game assets are needed.

## Run with the Volery CLI

Install the platform system tools and [vvm](https://github.com/struckchure/vvm)
as described in `volery/README.md`. Run either option below **from the game
project root**, not from inside `volery/`.

```sh
volery run
```

This builds and launches the game. The CLI prepares the pinned compiler,
native dependencies, and shader tables when needed. Use `volery build` to
build without launching, or `volery doctor` to check your system tools.

## Run directly with V

Enable vvm's shell integration so `v` uses the game's pinned compiler.
Run the setup commands once, then use `v run src` whenever you want to play.

```sh
git submodule update --init --recursive # for a submodule checkout
vvm install --strict
v run volery/tools/deps.vsh
v run volery/tools/shaders.vsh
v run src
```

Windows builds use GCC (set `VFLAGS='-cc gcc'` in Git Bash); put the vendored
`SDL3.dll` directory on PATH before running. The engine README has the
platform-specific prerequisites.

To make the same layout by hand, clone Volery into `volery/` or add it as
a git submodule, then copy `volery/cmd/volery/template/*.v` into `src/`. Copy its
`.v-version` to the project root, prefix the paths on any existing `patch`
lines with `volery/`, and append `patch volery/.v-patches/<file>` for each
vendored `.patch` file in name order. Do this again whenever you update the
engine. There is no need to copy the patches themselves or to install a
global Volery module.
