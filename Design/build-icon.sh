#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
dir=.build/FluentCursor.iconset
mkdir -p "$dir" Resources
echo '#hardware { display: none; }' > .build/small-icon.css
for size in 16 32 128 256 512; do
    for factor in 1 2; do
        suffix=""
        if [ "$factor" = 2 ]; then suffix="@2x"; fi
        options=(-w "$((size * factor))")
        if [ "$size" -le 32 ]; then options+=(-s .build/small-icon.css); fi
        rsvg-convert "${options[@]}" Design/FluentCursor.svg -o "$dir/icon_${size}x${size}${suffix}.png"
    done
done
iconutil -c icns "$dir" -o Resources/FluentCursor.icns
cp "$dir/icon_256x256.png" Design/FluentCursor.png
