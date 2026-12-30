#!/bin/zsh
# Renders build/intro/parrot-intro.mp4. Usage: intro/make.sh
set -euo pipefail; cd "${0:A:h}/.."; mkdir -p build/intro; W=2400; H=1680
python3 intro/sound.py build/intro/sound.wav &
swiftc -O -parse-as-library Sources/Parrot/ParrotArt.swift intro/render.swift -o build/intro/film
wait
build/intro/film film $W $H | ffmpeg -v error -y -f rawvideo -pix_fmt bgra -s ${W}x$H -r 60 -i - -i build/intro/sound.wav \
  -vf "scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int,format=yuv420p" -c:v libx264 -preset medium -crf 13 \
  -color_primaries bt709 -color_trc iec61966-2-1 -colorspace bt709 -color_range tv -c:a aac -b:a 256k -frames:v 120 -movflags +faststart build/intro/parrot-intro.mp4
