mkdir -p /tmp/o /tmp/w; cd /tmp/w
N="anoisesrc=r=48000:d=30:c=pink:a=0.9"
SEQ="volume='if(lt(mod(t,8),4),1,0)':eval=frame"; SEQ2="volume='if(lt(mod(t,8),4),0,1)':eval=frame"
ffmpeg -v error -y -f lavfi -i "$N,highpass=300,lowpass=3000" -f lavfi -i "anoisesrc=r=48000:d=30:c=brown:a=0.9,lowpass=900" -filter_complex "[0]loudnorm=I=-32:TP=-10,aresample=48000,$SEQ[a];[1]loudnorm=I=-9:TP=-1,aresample=48000,$SEQ2[b]" -map "[a]" -t 24 v.wav -map "[b]" -t 24 b.wav
ffmpeg -v error -y -i v.wav -i b.wav -filter_complex "amix=normalize=0,aformat=channel_layouts=stereo" -c:a aac -b:a 192k stereo.m4a
for c in "ac3 dolby" "eac3 dolbyplus"; do set -- $c; ffmpeg -v error -y -i v.wav -i b.wav -filter_complex "[0]aformat=channel_layouts=mono[c];[1]aformat=channel_layouts=mono,volume=0.6,asplit=5[x][y][z][u][w];[x][y][c][z][u][w]join=inputs=6:channel_layout=5.1:map=0.0-FL|1.0-FR|2.0-FC|3.0-LFE|4.0-BL|5.0-BR" -c:a $1 -b:a 448k $2.mp4; done
ls -l /tmp/w | sed 's/^/PERF /'
python3 -m http.server 8123 >/dev/null 2>&1 &
cd - >/dev/null
adb install -r -g build/app/outputs/flutter-apk/app-debug.apk >/dev/null; adb logcat -c
adb shell am start -W -n com.dreguel.onde/.MainActivity >/dev/null
for i in $(seq 1 60); do sleep 4; [ $i = 14 ] && adb shell dumpsys media.audio_flinger | grep -iE "effect chain|Session|Dynamics|Loudness" | head -12 | sed 's/^/PERF AF /'; adb logcat -d | grep -q "PERF FIN" && break; done
adb logcat -d > /tmp/o/log.txt; grep -aoE "PERF .*" /tmp/o/log.txt; grep -aE "FATAL|AndroidRuntime|flutter.*(xception|rror)" /tmp/o/log.txt | head -20 | cut -c30-250 | sed 's/^/PERF /'
