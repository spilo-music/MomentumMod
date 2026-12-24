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
cp "$Map" "$App/Contents/Resources/TriggerTests.bsp"
Maps=("$Map")
for Name in CubemapTest ShaderTest; do
    File="$(dirname "$Map")/$(echo "$Name" | tr '[:upper:]' '[:lower:]').bsp"
    if [ -f "$File" ]; then
        cp "$File" "$App/Contents/Resources/$Name.bsp"
        Maps+=("$File")
    fi
done
Flags=(-std=c++20 -O2 -arch x86_64 -arch arm64)
clang++ "${Flags[@]}" -c Source/World/Bsp.cpp -o "$Work/Bsp.o" &
Loader=$!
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
clang++ "${Flags[@]}" -fobjc-arc -c Source/Platform/Application.mm -o "$Work/Application.o"
wait "$Loader"
wait "$Collision"
wait "$Movement"
wait "$Traversal"
wait "$Triggers"
wait "$Graphics"
wait "$Overlay"
clang++ -std=c++20 Tests/WorldTest.cpp "$Work/Bsp.o" "$Work/Collision.o" "$Work/Movement.o" "$Work/Traversal.o" "$Work/Triggers.o" -o "$Work/WorldTest"
"$Work/WorldTest" "${Maps[@]}"
clang++ "${Flags[@]}" "$Work"/*.o -framework Cocoa -framework Metal -framework MetalKit -framework QuartzCore -framework CoreGraphics -o "$App/Contents/MacOS/Momentum"
codesign --force --sign - "$App"
codesign --verify --all-architectures "$App"
lipo -archs "$App/Contents/MacOS/Momentum"
ditto "$App" "$Output/Momentum.app"
echo "$Output/Momentum.app"
