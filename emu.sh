mkdir -p /tmp/o /tmp/w; cd /tmp/w
cp $GITHUB_WORKSPACE/film.wav x.wav
ffmpeg -v error -y -i x.wav -ac 2 -c:a aac -b:a 192k -movflags +faststart film.m4a
ffmpeg -v error -y -i x.wav -filter_complex "[0]pan=5.1|FL=0.3*c0|FR=0.3*c0|FC=c0|LFE=0*c0|BL=0*c0|BR=0*c0" -c:a eac3 -b:a 448k -movflags +faststart film51.mp4
ls -l /tmp/w | sed 's/^/PERF /'
pip install -q rangehttpserver --break-system-packages 2>&1 | tail -1; python3 -m RangeHTTPServer 8123 >/tmp/srv.log 2>&1 & sleep 2; curl -s -r 10-19 -o /dev/null -w "PERF serveur %{http_code}\n" http://127.0.0.1:8123/film.m4a
cd - >/dev/null
adb install -r -g build/app/outputs/flutter-apk/app-debug.apk >/dev/null; adb logcat -c; for i in $(seq 1 25); do adb shell input keyevent 24; done
adb shell am start -W -n com.dreguel.onde/.MainActivity >/dev/null
for i in $(seq 1 90); do sleep 4; [ $i = 14 ] && adb shell dumpsys media.audio_flinger | grep -iE "effect chain|Session|Dynamics|Loudness" | head -12 | sed 's/^/PERF AF /'; adb logcat -d | grep -q "PERF FIN" && break; done
adb logcat -d > /tmp/o/log.txt; grep -aoE "PERF .*" /tmp/o/log.txt; grep -aE "FATAL|AndroidRuntime|flutter.*(xception|rror)" /tmp/o/log.txt | head -20 | cut -c30-250 | sed 's/^/PERF /'
