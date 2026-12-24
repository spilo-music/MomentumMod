# Panorama compatibility

The reference is [Momentum Panorama at 84d4558](https://github.com/momentum-mod/panorama/tree/84d45580ad698c4f38c1c4591a7ae98e809eee91). The native port uses a narrow configuration import and implements its own AppKit views. The [software notice](Notices/Panorama.md) ships in the application bundle.

## Refreshing the configuration

Point the importer at a local Panorama checkout containing layout, styles and scripts. It reads text files without executing scripts or retrieving artwork. A normal build uses the checked-in property list and needs no network access.

```sh
python3 Tools/ImportPanorama.py /path/to/panorama --check
python3 Tools/ImportPanorama.py /path/to/panorama
git diff -- Source/Interface/Panorama.plist
bash Build.sh
```

The check compares extracted configuration values. It cannot certify visual parity. New panel identifiers still need native actions and tests. The importer skips commented XML nodes and reports missing required controls.

| Reference | Native implementation |
| --- | --- |
| [Main menu](https://github.com/momentum-mod/panorama/blob/84d4558/layout/pages/main-menu/main-menu.xml) | Active top and drawer radio button IDs in document order, mapped to native commands. The local profile remains available in the header. |
| [Menu sizing](https://github.com/momentum-mod/panorama/blob/84d4558/styles/pages/main-menu.scss) | Top navigation height, right rail width and drawer width scaled from 1080 to 720 layout units. |
| [Theme](https://github.com/momentum-mod/panorama/blob/84d4558/styles/config.scss) | Six literal color values imported. Navigation, map selection, loading and comparison visuals use a subset. Text uses native fonts. |
| Map selector and leaderboards | Installed maps, local launch history, favorites, track selection, gallery, times and pagination. |
| Settings and HUD | Searchable sections, controls, draggable components, three preset slots, position readout and replay timeline. |
| Finish screen | Per-stage durations, previous best and cumulative differences when comparable splits exist. |
| Community | Nearby rooms and local profile. No Steam authentication, global times, rank points or online map downloads. |

## Runtime boundary

The [upstream architecture](https://github.com/momentum-mod/panorama/blob/84d4558/README.md) relies on a game-specific layout engine, native panels, a TypeScript and V8 runtime, and C++ event bindings. The importer does not implement these runtimes. Upstream fonts, video backgrounds, logos and player artwork are outside this import.

At the reference revision a static scan found 134 XML files, 127 distinct capitalized panel tags and 23 API namespaces referenced in TypeScript calls. These counts describe the source tree, not the number of completed screens. Game-specific weapon HUDs, zoning tools, spectating and other unsupported gameplay systems remain outside this build.
