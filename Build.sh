set -eu
Root=$(cd "$(dirname "$0")" && pwd)
Map=${1:-"$Root/../game/mp/game/momentum/maps/triggertests.bsp"}
Output=${2:-"$HOME/Applications"}
cd "$Root"
if [ ! -f "$Map" ]; then
    echo "Provide the absolute path to triggertests.bsp" >&2
    exit 1
fi
Work=$(mktemp -d)
trap 'rm -rf "$Work"' EXIT
App="$Work/Momentum.app"
mkdir -p "$App/Contents/MacOS" "$App/Contents/Resources" "$Output"
cp Source/Platform/Info.plist "$App/Contents/"
cp Source/Graphics/World.metal "$App/Contents/Resources/"
cp Source/Interface/Panorama.plist Source/Panorama/Runtime.js "$App/Contents/Resources/"
Cache="${PanoramaCache:-$HOME/Library/Caches/Momentum/Panorama}"
if [ -f "$Cache/Panels.json" ]; then
    cp "$Cache/Panels.json" "$App/Contents/Resources/"
fi
cp Notices/Panorama.md "$App/Contents/Resources/"
cp "$Map" "$App/Contents/Resources/TriggerTests.bsp"
Maps=("$App/Contents/Resources/TriggerTests.bsp")
for Name in CubemapTest ShaderTest; do
    File="$(dirname "$Map")/$(echo "$Name" | tr '[:upper:]' '[:lower:]').bsp"
    if [ -f "$File" ]; then
        cp "$File" "$App/Contents/Resources/$Name.bsp"
        Maps+=("$App/Contents/Resources/$Name.bsp")
    fi
done
Content="$(dirname "$Map")/.."
if [ -f "$Content/materials/triggertest_atlas.vtf" ]; then export TestTriggerAssets=1; fi
if [ -f "$Content/models/shadertest/shaderball_pbr.mdl" ]; then export TestShaderAssets=1; fi
python3 -B Tools/PackAssets.py "$Content" "$App/Contents/Resources"
Flags=(-ISource/Platform -std=c++20 -O2 -arch x86_64 -arch arm64)
clang++ "${Flags[@]}" -c Source/World/Bsp.cpp -o "$Work/Bsp.o" &
Loader=$!
clang++ "${Flags[@]}" -c Source/World/Assets.cpp -o "$Work/Assets.o" &
Assets=$!
clang++ "${Flags[@]}" -c Source/Physics/Collision.cpp -o "$Work/Collision.o" &
Collision=$!
clang++ "${Flags[@]}" -c Source/Physics/Movement.cpp -o "$Work/Movement.o" &
Movement=$!
clang++ "${Flags[@]}" -c Source/Physics/Traversal.cpp -o "$Work/Traversal.o" &
Traversal=$!
clang++ "${Flags[@]}" -c Source/Gameplay/Triggers.cpp -o "$Work/Triggers.o" &
Triggers=$!
clang++ "${Flags[@]}" -fobjc-arc -c Source/Graphics/Renderer.mm -o "$Work/Renderer.o" &
Graphics=$!
clang++ "${Flags[@]}" -fobjc-arc -c Source/Platform/Overlay.mm -o "$Work/Overlay.o" &
Overlay=$!
clang++ "${Flags[@]}" -fobjc-arc -c Source/Interface/Dashboard.mm -o "$Work/Dashboard.o" &
Dashboard=$!
clang++ "${Flags[@]}" -fobjc-arc -c Source/Panorama/Runtime.mm -o "$Work/Runtime.o" &
Runtime=$!
clang++ "${Flags[@]}" -fobjc-arc -c Source/Interface/Lobby.mm -o "$Work/Lobby.o" &
Lobby=$!
clang++ "${Flags[@]}" -fobjc-arc -c Source/Platform/Application.mm -o "$Work/Application.o"
wait "$Loader"
wait "$Assets"
wait "$Collision"
wait "$Movement"
wait "$Traversal"
wait "$Triggers"
wait "$Graphics"
wait "$Overlay"
wait "$Dashboard"
wait "$Runtime"
wait "$Lobby"
clang++ -std=c++20 Tests/WorldTest.cpp "$Work/Assets.o" "$Work/Bsp.o" "$Work/Collision.o" "$Work/Movement.o" "$Work/Traversal.o" "$Work/Triggers.o" -o "$Work/WorldTest"
"$Work/WorldTest" "${Maps[@]}"
clang++ "${Flags[@]}" "$Work"/*.o -framework JavaScriptCore -framework MultipeerConnectivity -framework Cocoa -framework Metal -framework MetalKit -framework QuartzCore -framework CoreGraphics -o "$App/Contents/MacOS/Momentum"
if [ "${MomentumPreviews:-1}" = 1 ] && [ "$(stat -f %Su /dev/console)" = "$(id -un)" ]; then
    for File in "${Maps[@]}"; do
        Name=$(basename "$File" .bsp)
        MomentumMap="$Name" MomentumCapture="${File%.bsp}.png" "$App/Contents/MacOS/Momentum"
    done
    Screens="$Work/InterfaceTest.app/Contents"
    mkdir -p "$Screens/MacOS" "$Screens/Resources"
    cp Source/Interface/Panorama.plist Source/Panorama/Runtime.js "$Screens/Resources/"
    if [ -f "$App/Contents/Resources/Panels.json" ]; then
        cp "$App/Contents/Resources/Panels.json" "$Screens/Resources/"
    fi
    cp "$App/Contents/Resources/"*.png "$Screens/Resources/"
    clang++ -std=c++20 -fobjc-arc Tests/InterfaceTest.mm "$Work/Runtime.o" "$Work/Dashboard.o" "$Work/Lobby.o" "$Work/Overlay.o" \
        -framework Cocoa -framework QuartzCore -framework JavaScriptCore -framework MultipeerConnectivity -o "$Screens/MacOS/InterfaceTest"
    "$Screens/MacOS/InterfaceTest"
fi
codesign --force --sign - "$App"
codesign --verify --all-architectures "$App"
lipo -archs "$App/Contents/MacOS/Momentum"
ditto "$App" "$Output/Momentum.app"
echo "$Output/Momentum.app"
