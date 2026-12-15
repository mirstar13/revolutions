#!/bin/sh
set -eu
out=frontends/godot/court
for pair in plaster:0+0 brick:627+0 cement:0+627 wood:627+627; do
    convert asset_sources/court/materials.png -crop "627x627+${pair#*:}" +repage -shave 5x5 -resize 192x192 "$out/${pair%:*}.png"
done
blender -b -t 2 -P asset_sources/court/vent.py
