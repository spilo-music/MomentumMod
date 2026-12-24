# Panorama runtime

The reference is [Momentum Panorama at 84d4558](https://github.com/momentum-mod/panorama/tree/84d45580ad698c4f38c1c4591a7ae98e809eee91). The native app uses AppKit and JavaScriptCore over the Metal game view. The [software notice](Notices/Panorama.md) ships in the application bundle.

## Build with the source layouts

Use a trusted checkout. The loading screen script is compiled locally and executes in JavaScriptCore. Preparing the package requires Python 3, Node.js and npm. The following commands fetch the software directories at the tested revision.

```sh
git clone --filter=blob:none --no-checkout https://github.com/momentum-mod/panorama ../Panorama
git -C ../Panorama sparse-checkout set layout styles scripts
git -C ../Panorama checkout --detach 84d45580ad698c4f38c1c4591a7ae98e809eee91
bash Tools/PreparePanorama.sh ../Panorama
bash Build.sh
```

Preparation checks upstream identifiers and color values, installs the build tools in a local cache, and writes `Panels.json` under `~/Library/Caches/Momentum/Panorama`. Set `PanoramaCache` for both commands to override this path. The app embeds its own copy and needs no Node installation at runtime. Without a prepared package, the build uses the native fallback and `Source/Interface/Panorama.plist`.

For an upstream update, review the new source first. Run `python3 Tools/ImportPanorama.py ../Panorama` and inspect the property list diff before repeating preparation. New control types and events require separate bindings.

## Implemented pipeline

- `Tools/CompilePanels.js` compiles the main Sass entry point and transpiles the loading screen TypeScript module. PostCSS collects simple type, ID and class selectors.
- `Tools/CompilePanels.py` reads XML recursively, resolves supported declarations by specificity and source order, applies inline styles and packages the panel trees. The reference revision produces 134 layout trees and 1,761 simple selector entries.
- `Source/Panorama/Runtime.mm` loads four layout trees into a JavaScriptCore context. `Runtime.js` handles panel lookup, event registration, visibility, dialog variables and a subset of Panorama sizing, alignment and flow.
- `Tests/InterfaceTest.mm` checks the navigation, loading events, geometry, visibility and supported action lists when the package is present. The screen tests also run with the fallback.

## Coverage

| Upstream layout | Active native behavior |
| --- | --- |
| [Main menu](https://github.com/momentum-mod/panorama/blob/84d4558/layout/pages/main-menu/main-menu.xml) | Top and drawer radio button order, sizing, padding and recognized activation routes. Native imagery and home content. |
| [Loading screen](https://github.com/momentum-mod/panorama/blob/84d4558/layout/pages/loading-screen.xml) | Upstream TypeScript handler receives map-load and reset events through a local bridge. XML layout and Sass size the labels and progress bar. Local previews and two loading phases supply the content. |
| [Settings](https://github.com/momentum-mod/panorama/blob/84d4558/layout/pages/settings/settings.xml) | Five supported XML routes select native mouse, keyboard, video, network and HUD controls. |
| [Replay controls](https://github.com/momentum-mod/panorama/blob/84d4558/layout/hud/replay-controls.xml) | Seven recognized XML actions control the local recording. Chapters mark stage changes and the finish. Tick numbers start at one inside the retained buffer. |

## Remaining work

Compiled trees are not automatically playable screens. Other views, including map selection, run comparisons, lobby and the HUD editor, still use the native implementation. The full cascade, state selectors, localization, animations, specialized panels and the remaining TypeScript modules need additional work. The upstream [game architecture](https://github.com/momentum-mod/panorama/blob/84d4558/README.md) relies on C++ services unavailable here. The runtime has no Steam account, global times, online downloads or original artwork package.
