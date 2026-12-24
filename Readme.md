# Momentum

A native macOS movement prototype for the Momentum Mod TriggerTests map. The app builds for Intel and Apple Silicon and renders with Metal. It does not require the Source runtime, Wine or Rosetta.

## Build and launch

Install the Xcode Command Line Tools and supply the original [TriggerTests map](https://github.com/momentum-mod/game/blob/0.8.7-public-eval/mp/game/momentum/maps/triggertests.bsp). The map stays local.

```sh
bash Build.sh /absolute/path/to/triggertests.bsp
open ~/Applications/Momentum.app
```

With a sibling checkout named `game`, run `bash Build.sh` without arguments. The second optional argument sets the installation directory. The script runs the loader, collision and movement tests, creates a Universal Binary, signs the bundle locally and verifies both architectures.

## Movement

Click to capture the mouse. Escape releases it. The title shows horizontal speed in map units per second and the current movement state.

| Input | Action |
| --- | --- |
| 1 | Start bhop practice in the long corridor |
| 2 | Set up on the short right-hand surf ramp |
| W A S D | Move and strafe |
| Space | Hold for automatic hops |
| C / Shift | Crouch / walk |
| B | Switch between bhop and surf settings in place |
| R | Restart at the current practice point or destination |
| Tab / Shift + Tab | Next / previous map destination |
| V | Toggle free flight. Use Q and E for altitude and Shift for speed |
| Command + Q | Quit |

For bhop, build speed with W before holding Space. Release W in the air and alternate A and D while smoothly turning toward the pressed key. For surf practice, press 2 and hold D without turning. The first movement input launches you along the ramp at 400 u/s. This initial velocity applies only to the practice start. Press R to retry.

## Simulation

Bhop uses a 10 ms step, 1000 air acceleration and a 100000 per-axis velocity limit. Surf uses 15 ms, 150 and 3500 respectively. Both use 800 gravity, a 30 u/s air projection cap and a standing hull of 32 × 32 × 62. Physics runs independently of Metal frame presentation. The implementation targets the public Momentum movement settings. Full replay parity has not been verified.

## Scope

The loader reads uncompressed VBSP 20 sections. Swept hull tests cover static solid brushes, player clips and displacement triangles. Brush entities stay at their initial transforms. The procedural grid substitutes for original textures. Automatic triggers, water movement, ladders, dynamic props and moving platforms are not simulated.

## Verify a frame

Run from a logged-in Mac with a Metal device. The viewer writes one frame and exits. Use location 0 for spawn or 1 through 16 for the other viewpoints.

```sh
MomentumCapture=/tmp/Frame.png MomentumLocation=1 ~/Applications/Momentum.app/Contents/MacOS/Momentum
```
