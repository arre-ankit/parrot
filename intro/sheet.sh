#!/bin/zsh
# Contact sheet of moments. Usage: intro/sheet.sh COLUMNS t1 t2 ...
set -e; cd "${0:A:h}/.."; c=$1; shift; D=build/intro/stills; rm -rf $D; mkdir -p $D
build/intro/film stills $D "$@"
i=0; for t in "$@"; do cp $D/$t.png $D/seq$(printf %02d $i).png; i=$((i+1)); done
ffmpeg -v error -y -i $D/seq%02d.png -vf "scale=${W:-600}:-1,tile=${c}x$(( ($# + c - 1) / c )):padding=6" -frames:v 1 build/intro/sheet.png
