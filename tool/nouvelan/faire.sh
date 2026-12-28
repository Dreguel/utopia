#!/bin/sh
# Refabrique l'intro du Nouvel An. Pour l'année suivante : changer AN dans decor.py (et l'année dans app_state.dart).
#   pip install cairocffi numpy scipy ; police Inter installée ; ffmpeg ; gcc
set -e; ici=$(cd "$(dirname "$0")" && pwd); t=${1:-/tmp/nouvelan}; mkdir -p $t/large $t/debout; cd $t
gcc -O3 -march=native -ffast-math -fopenmp $ici/feu.c -lm -o feu
for f in large debout; do python3 $ici/decor.py $f $f; done
./feu large large 0 0 1 liste > tirs.txt; python3 $ici/son.py tirs.txt son.wav
for f in large debout; do [ $f = large ] && { s=1920x1080; n=intro_nouvelan; d=7M; } || { s=900x1950; n=intro_nouvelan_debout; d=6M; }
  ./feu $f $f 0 342 1 | ffmpeg -v error -y -f rawvideo -pix_fmt rgb24 -s $s -r 30 -i - -i son.wav -vf "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p" -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv -c:v libx264 -profile:v high -preset slow -crf 20 -maxrate ${d} -bufsize 10M -bf 2 -g 60 -c:a aac -b:a 192k -movflags +faststart -shortest $n.tmp.mp4 && mv $n.tmp.mp4 $n.mp4
done
