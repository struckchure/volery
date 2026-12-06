# Your first Volery game

`src/main.v` is the whole game. Use WASD or the arrow keys to move the cube,
Shift to run, and Q/E or mouse drag to orbit the camera. No game assets are
needed.

## Set up without the CLI

Install the platform system tools and [vvm](https://github.com/struckchure/vvm)
as described in `volery/README.md`. Run the commands below **from the game
project root**, not from inside `volery/`, so vvm selects the game's compiler.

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

To make the same layout by hand, put this `main.v` in `src/` and clone the
Volery repository into `volery/` or add it as a git submodule. Copy its
`.v-version` to the project root, prefix the paths on any existing `patch`
lines with `volery/`, and append `patch volery/.v-patches/<file>` for each
vendored `.patch` file in name order. Do this again whenever you update the
engine. There is no need to copy the patches themselves or to install a
global Volery module.
