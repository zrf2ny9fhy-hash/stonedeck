#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build --product stonedeck
bin=$(swift build --show-bin-path)
objects=()
for obj in "$bin"/{stonedeck,StoneDeckCore}.build/*.swift.o; do
    [[ ${obj##*/} == Entry.swift.o ]] || objects+=("$obj")
done
swiftc -parse-as-library -I "$bin/Modules" Tests/PanelInteraction/Probe.swift "${objects[@]}" -o "$bin/PanelInteractionProbe"
"$bin/PanelInteractionProbe"
