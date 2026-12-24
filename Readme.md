# Momentum

A native macOS free-flight viewer for the Momentum Mod TriggerTests map. The app builds for Intel and Apple Silicon and renders with Metal. It does not require the Source runtime, Wine or Rosetta.

## Build and launch

Install the Xcode Command Line Tools and supply the original [TriggerTests map](https://github.com/momentum-mod/game/blob/0.8.7-public-eval/mp/game/momentum/maps/triggertests.bsp). The map stays local.

```sh
bash Build.sh /absolute/path/to/triggertests.bsp
open ~/Applications/Momentum.app
```

With a sibling checkout named `game`, run `bash Build.sh` without arguments. The second optional argument sets the installation directory. The script runs the loader test, creates a Universal Binary, signs the bundle locally and verifies both architectures.

## Explore

Click inside the window to capture the mouse. Press Escape to release it.

| Input | Action |
| --- | --- |
| Mouse | Look around |
| W A S D | Fly and strafe |
| Q / E or Space | Descend / ascend |
| Shift | Fly faster |
| Tab / Shift + Tab | Next / previous destination |
| R | Return to spawn |
| Command + Q | Quit |

## Scope

The loader reads uncompressed VBSP 20 sections for static world geometry, displacement grids, brush models, light samples and camera locations. A procedural grid and material colors stand in for original textures. Dynamic props, collision, gameplay and automatic triggers are outside this prototype.

## Verify a frame

Run from a logged-in Mac with a Metal device. The viewer writes one frame and exits. Use location 0 for spawn or 1 through 16 for the other viewpoints.

```sh
MomentumCapture=/tmp/Frame.png MomentumLocation=1 ~/Applications/Momentum.app/Contents/MacOS/Momentum
```
