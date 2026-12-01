#!/usr/bin/env bash
# Generate raster resources from the white-backed, full-colour Monex artwork.
# Usage: tool/generate_monex_android_icon.sh path/to/original.png
set -euo pipefail
original=$(realpath -- "${1:?supply the original PNG or JPEG}")
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
app=android/app/src/main/res
service=android/service/src/main/res
src=assets_source/images/icon
mkdir -p "$work/$app/drawable-nodpi" "$work/$service/drawable-nodpi" "$work/$src" "$work/assets/images"
read -r width height < <(magick identify -ping -format '%w %h\n' "$original")
(( width == height && width >= 256 && width <= 4096 )) || { echo 'Expected square source artwork (256–4096 px).' >&2; exit 1; }

# Neutral white and black are outside the coloured artwork. Keep original RGB.
magick "$original" -auto-orient -colorspace sRGB -background white -alpha remove -alpha off "$work/input.png"
magick "$work/input.png" -fx 'min(1,max(0,(max(r,max(g,b))-min(r,min(g,b))-0.035)/0.065))' -colorspace gray "$work/mask.png"
# Limit the alpha mask to the emblem. Tiny colour noise in the neutral
# outer corners should not affect centring or the safe-zone measurement.
bounds=$(magick "$work/mask.png" -threshold 15% -format '%@' info:)
read -r crop x y < <(python3 - "$bounds" "$width" "$height" <<'PYTHON'
import re, sys
w, h, x, y = map(int, re.fullmatch(r"(\d+)x(\d+)\+(\d+)\+(\d+)", sys.argv[1]).groups())
left, top = max(x-2, 0), max(y-2, 0)
right, bottom = min(x+w+2, int(sys.argv[2])), min(y+h+2, int(sys.argv[3]))
print(f"{right-left}x{bottom-top}+{left}+{top}", left, top)
PYTHON
)
magick "$work/input.png" "$work/mask.png" -compose CopyOpacity -composite -crop "$crop" +repage "$work/$src/monex_flow_foreground.png"
art="$work/$src/monex_flow_foreground.png"
read -r aw ah < <(magick identify -format '%w %h\n' "$art")
(( aw >= width / 3 && ah >= height / 3 && aw < width && ah < height )) || { echo 'Could not isolate the coloured emblem from its background.' >&2; exit 1; }

# Measure the outermost opaque pixel from the emblem centre. The guaranteed
# safe circle is 66 dp in a 108 dp canvas (264 px in the 432 px resource).
size=$(magick "$art" -alpha extract -threshold 1% -depth 8 gray:- | python3 -c '
import math, sys
w,h = map(int,sys.argv[1:])
mask = sys.stdin.buffer.read()
assert len(mask)==w*h
radius = max(math.hypot(i%w+.5-w/2,i//w+.5-h/2) for i,a in enumerate(mask) if a)
print(max(1, int(max(w,h)*130/radius)))
' "$aw" "$ah")
drawable="$work/$app/drawable-nodpi"
magick "$art" -resize "${size}x${size}" -gravity center -background none -extent 432x432 "$drawable/monex_flow_foreground.png"
white_shape() { magick "$1" -channel RGB -fill white -colorize 100 +channel "$2"; }
white_shape "$drawable/monex_flow_foreground.png" "$drawable/monex_flow_themed.png"
magick "$art" -resize 84x84 -gravity center -background none -extent 96x96 "$work/small.png"
white_shape "$work/small.png" "$drawable/monex_flow_monochrome.png"
cp "$drawable/monex_flow_monochrome.png" "$work/$service/drawable-nodpi/"

# Restore the placement in the supplied image while removing outer black corners.
magick -size "${width}x${height}" xc:white "$art" -geometry "+${x}+${y}" -compose Over -composite -alpha off -resize 1024x1024 "$work/assets/images/icon.png"
brand="$work/assets/images/icon.png"
magick "$brand" -resize 256x256 "ICO:$work/assets/images/icon.ico"
magick "$brand" -resize 512x512 "$work/android/app/src/main/ic_launcher-playstore.png"
for item in mdpi:48:80 hdpi:72:120 xhdpi:96:160 xxhdpi:144:240 xxxhdpi:192:320; do
  IFS=: read -r density phone tv <<< "$item"
  p="$work/$app/mipmap-$density"
  t="$work/$app/mipmap-television-$density"
  mkdir -p "$p" "$t"
  magick "$brand" -resize "${phone}x${phone}" -define webp:lossless=true "$p/ic_launcher.webp"
  magick "$brand" -resize "${phone}x${phone}" \( +clone -alpha transparent -fill white -draw "circle $((phone/2)),$((phone/2)) $((phone/2)),0" \) -compose DstIn -composite -define webp:lossless=true "$p/ic_launcher_round.webp"
  magick "$brand" -resize "${tv}x${tv}" -define webp:lossless=true "$t/ic_launcher.webp"
done
magick "$brand" -resize 180x180 -gravity center -background white -extent 320x180 "$work/$app/mipmap-xhdpi/ic_banner.png"
cp -R "$work/android" "$work/assets" "$work/assets_source" .
