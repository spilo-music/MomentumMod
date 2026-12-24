# Native port status

The reference is the supplied Momentum Mod checkout under `mp/game/momentum` and `mp/src`. The app runs a separate C++ simulation and Metal renderer. The repository contains code only. Build from the local content tree to include maps and art.

## Playable features

- Load bundled and locally imported maps, fly freely, switch between bhop and surf, and practice water and ladder movement.
- Use TriggerTests teleports, filters, movement modifiers and local timing. Save practice positions and replay recent movement.
- Render BSP faces and displacements using available light samples, VMT base textures, DXT1, DXT5, RGB, BGR, RGBA, BGRA and intensity images, and planar overlays.
- Render the first body variation and highest detail mesh from matching MDL, VVD and DX90 VTX files. The loader applies skin selections and placement transforms.

## Native interface

- The [Panorama runtime](Panorama.md) consumes four XML panel trees and runs the transpiled loading screen handler through JavaScriptCore. AppKit draws the menus and editable HUD over the Metal view. The home screen uses a custom illustrated runner and a moving map preview. The profile and update text are local.
- The map selector searches installed levels. It supports favorites, two movement modes, track filtering and local times. No online map downloads or global rankings are connected.
- Finish summaries compare the total time with the previous best. The graph displays cumulative differences against the previous best when both runs have matching split counts. Otherwise it displays stage durations. Historical replays are unavailable.
- The optional nearby lobby exchanges messages and map names with other copies of this app. It has no Steam account, matchmaking or in-world ghost integration.

## Content verification

| Map | Local result | Limitations |
| --- | --- | --- |
| Local ZIP | 12 additional maps load with clear spawn hulls. Seven courses use zone destinations. | Six maps include renderable prop models. External assets, dedicated Defrag and Sticky Jump physics, and portal rendering remain incomplete. Missing base textures use a grid. |
| TriggerTests | 56 text overlays from the original atlas | Ten industrial number decals and several development materials are absent. Missing models include the wooden fence, hay target, pistol and grenade. |
| ShaderTest | 20 BSP material entries and 25 unique texture files with 27 material variants including props. 72 static placements and two dynamic placements. | Props use their initial pose and approximate directional shading. |
| CubemapTest | 11 BSP material entries resolve to three base textures | Six light fixtures depend on two absent models. Reflections remain unimplemented. |

## Remaining work

- Extend static prop collision to additional solid types. Add animation, entity visibility changes and moving brush simulation. Compare trigger event ordering and movement traces with the original runtime.
- Support more material parameters, normal maps, reflections, baked prop lighting, transparent surfaces and skyboxes.
- Implement remaining movement modes, weapons, projectiles, run zones, persistent ghosts and original replay interoperability.
- Extend settings, input binding, map management and online services. Local best times stay on the Mac.
