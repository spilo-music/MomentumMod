set -eu
Root=$(cd "$(dirname "$0")/.." && pwd)
Source=${1:?"Supply the path to the Panorama checkout"}
Cache="${PanoramaCache:-$HOME/Library/Caches/Momentum/Panorama}"
mkdir -p "$Cache"
python3 "$Root/Tools/ImportPanorama.py" "$Source" --check
npm install --prefix "$Cache" --no-audit --no-fund --ignore-scripts --save-exact sass@1.89.2 postcss@8.5.6 typescript@5.8.3
NODE_PATH="$Cache/node_modules" python3 "$Root/Tools/CompilePanels.py" "$Source" "$Cache"
