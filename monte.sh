# images, son, sortie : fondu final calé sur la fin du son
ffmpeg -v error -y -framerate 30 -i $1_%04d.png -i $2 -filter_complex "[0:v]fade=t=in:st=0:d=0.2,fade=t=out:st=3.05:d=0.42,tpad=stop_mode=add:color=black:stop_duration=0.9,format=yuv420p[v]" -map "[v]" -map 1:a -c:v libx264 -preset slow -crf 17 -c:a copy -t 4.4 -movflags +faststart $3
