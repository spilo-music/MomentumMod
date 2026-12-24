# Momentum

A native macOS movement prototype for Momentum Mod test maps and imported local courses. The app builds for Intel and Apple Silicon and renders with Metal. It does not require the Source runtime, Wine or Rosetta.

## Build and launch

Install Python 3 and the Xcode Command Line Tools and supply the original [TriggerTests map](https://github.com/momentum-mod/game/blob/0.8.7-public-eval/mp/game/momentum/maps/triggertests.bsp). Keep the original `maps`, `materials` and `models` directories together. The build packs available textures and meshes locally. See [Port status](PortStatus.md) for missing content.

```sh
bash Build.sh /absolute/path/to/triggertests.bsp
open ~/Applications/Momentum.app
```

With a sibling checkout named `game`, run `bash Build.sh` without arguments. The second optional argument sets the installation directory. The script runs the loader, collision, movement, traversal and trigger tests, creates a Universal Binary, signs the bundle locally and verifies both architectures.

## Interface

To enable the XML, Sass and TypeScript pipeline, follow the [Panorama build steps](Panorama.md) before running the build. The optional prepared package adds source-driven menu routes, loading screen behavior, settings navigation and replay actions.

The game opens on the main menu. See [Panorama compatibility](Panorama.md) for the upstream source revision and import process. Learn opens four TriggerTests practice starts. Choose Play, select an installed map and movement mode, then choose Play Map. Click the search field to type, use the stars to save favorites, and cycle tracks to filter local results. Sort by name, last play or local popularity. Local popularity counts map launches on this Mac. The track filter only changes the leaderboard. Enter a start zone in the map to start its timer.

Escape opens the pause menu. Tab toggles the local leaderboard. Each map, mode and track keeps up to 100 unassisted times on this Mac. The finish panel shows the previous best, stage durations and the most recent replay buffer of up to 90 seconds.

Settings includes mouse sensitivity, vertical inversion, frame cap, field of view, fullscreen and movement key assignments. Click a control and press an available key to reassign it. Assigning an occupied movement key swaps the bindings. The HUD editor is available from Settings and Tab. Drag an enabled component to reposition it. Size, typeface, accent color and positions persist locally. Cycle Layout 1–3 to switch presets. Position shows the camera coordinates.

Lobby uses Apple Multipeer Connectivity for optional nearby chat and map presence. Create a room on one Mac, choose Find rooms on another, then accept the invitation on the host. Grant local network access when prompted. Leave disconnects the session. Rooms do not synchronize player positions or connect to Steam.

In a logged-in desktop session the build captures map previews and runs the AppKit screen tests. Set `MomentumPreviews=0` for a headless build.

## Maps and practice

Press M to browse installed maps. Use Next and Prev or search by name. Selecting a Surf or Bhop course sets the corresponding movement profile.

### Import local courses

From the repository root, import a trusted ZIP containing `maps/*.bsp` and optional `maps/zones/online/*.json`. Restart Momentum to refresh the library.

```sh
Library="$HOME/Library/Application Support/Momentum/Maps"
python3 -B Tools/ImportMaps.py "$HOME/Downloads/maps.zip" "$Library"
```

The importer writes optimized local BSP copies and texture packs. It skips bundled names and replaces matching imports. Keep the original ZIP. The first main checkpoint can supply the spawn destination. Other online zones do not drive local timing. To create a preview, set `MomentumMap=SurfBoreas` and `MomentumCapture="$Library/SurfBoreas.png"` when running the executable as shown below.

The four training maps start at a lesson destination to bypass their scripted waiting rooms. Use N and Shift+N to cycle forward and backward through map destinations.

The importer looks for materials in the map first, then in the supplied content folder, then at matching paths in the same ZIP. It skips conflicting shared assets. Pass `--content /path/to/momentum` to use an unpacked installation containing `models` and `materials`. Reimport after adding files. The importer uses the first frame of animated textures.

To check texture conversion, model indices, geometry and player clearance, run the tests after importing.

```sh
python3 -B Tests/AssetTest.py
clang++ -O1 -std=c++20 Tests/MapTest.cpp Source/World/{Bsp,Assets}.cpp Source/Physics/{Collision,Movement,Traversal}.cpp Source/Gameplay/Triggers.cpp -o /tmp/MapTest
/tmp/MapTest "$Library"/*.bsp
```

### Practice controls

Press H to toggle the HUD. K saves a practice state for the current map, L restores it, and [ or ] cycles saved states. P plays back up to 90 seconds of movement. Space pauses playback and the arrow keys seek five seconds. During replay, click or drag the timeline to seek. Brackets step one recorded tick at a time. With the Panorama package, use the bottom bar to jump to the beginning, move between chapter markers or select a specific tick. Escape exits replay. The numbered practice shortcuts 1–5 apply to TriggerTests.

## Movement

Click to capture the mouse. Escape opens the pause menu and releases it. The title shows horizontal speed in map units per second and the current movement state.

| Input | Action |
| --- | --- |
| 0 | Return to the lobby and clear run state |
| 1 | Start bhop practice in the long corridor |
| 2 | Set up on the short right-hand surf ramp |
| 3 | Drop into the deep pool |
| 4 / 5 | Face the tall ladder / short ladder |
| W A S D | Move and strafe |
| Space | Hold for automatic hops |
| C / Shift | Crouch / walk |
| B | Switch between bhop and surf settings in place |
| R | Restart at the current practice point or destination |
| N / Shift + Tab | Next / previous map destination |
| V | Toggle free flight. Use Q and E for altitude and Shift for speed |
| Command + Q | Quit |

For bhop, build speed with W before holding Space. Release W in the air and alternate A and D while smoothly turning toward the pressed key. For surf practice, press 2 and hold D without turning. The first movement input launches you along the ramp at 400 u/s. This initial velocity applies only to the practice start. Press R to retry.

## Water and ladders

Press 3 to enter the deep pool. Hold Space to rise. Aim down and hold W to dive, or release movement controls to sink. Swim toward the low ledge at the surface to climb out. The four water brushes are sampled at the feet, waist and eyes. The title distinguishes wading, swimming and full immersion. With a level view, normal forward swimming tops out at 208 u/s.

Press 4 or 5 and hold W to approach a ladder. With the view level, W climbs and S descends. Looking steeply down reverses forward climbing. Release the controls to hang, hold C to slow down or press Space to push off. To descend from the platform, face away from the drop and back over the ladder with S. Press R to retry the selected practice point. B switches the physics profile without changing the practice point.

The tests exercise the real map at both time steps, including the water landmark portal, ledge exit, ladder approach, release, crouched climb, top exit and reattachment from above.

## Simulation

Bhop uses a 10 ms step, 1000 air acceleration and a 100000 per-axis velocity limit. Surf uses 15 ms, 150 and 3500 respectively. Both use 800 gravity, a 30 u/s air projection cap and a standing hull of 32 × 32 × 62. Physics runs independently of Metal frame presentation. The implementation targets the public Momentum movement settings. Full replay parity has not been verified.

## TriggerTests

Press 0 to face the five orange portal panels. From left to right they lead to the surf bonus, bhop bonus, skate area, shooting range and movement test room. Select the desired movement profile with B. Walk into a panel to travel. Trigger contact uses the player hull, including the path between physics ticks. Flight bypasses triggers and clears the run.

Direct teleports use the destination orientation. Landmark teleports preserve view and position relative to the source landmark. The corridor on key 1 loops through a landmark portal. To test it, hold W and watch your speed through several loops.

The title shows track, stage and elapsed simulation time. Start zones arm the timer. Jump or leave the zone to begin. Stage and progress zones update the return point and clear onehop history. A second landing on a onehop, or staying too long on a timed pad, returns you to the current checkpoint when one is available. The finish time stays visible until a new start or reset.

## Scope

The importer decompresses LZMA sections for VBSP 20, 21 and 25. Version 25 overlays and displacement surfaces are unsupported. Imported levels render embedded MDL, VVD and DX90 VTX meshes with Metal instancing. Repeated models share geometry. Props use their initial pose and approximate directional shading. Swept hull tests cover static solid brushes, player clips, displacement triangles and imported static props flagged for VPhysics with supported single-solid PHY data. Reimport older maps to generate the matching `.hulls` files. The SurfBoreas test checks the starting deck, first curved ramp, return teleport and a rotated player clip. Brush entities stay at their initial transforms. The procedural grid marks surfaces without a resolved base texture. The trigger system handles the map’s player-facing movement rules, including name filters, speed changes, movement restrictions and slide flags. It uses the public 0.8.7 teleport mode defaults. Weapon templates track spawn and removal events only. There is no playable weapon system, Source scripting engine or dynamic prop simulation. Timing is local, with no leaderboard submission.

## Verify a frame

Run from a logged-in Mac with a Metal device. The viewer writes one frame and exits. Set `MomentumMap=ShaderTest` to check props. On TriggerTests use location 0 for spawn or 1 through 16 for the other viewpoints.

```sh
MomentumCapture=/tmp/Frame.png MomentumLocation=1 ~/Applications/Momentum.app/Contents/MacOS/Momentum
```
