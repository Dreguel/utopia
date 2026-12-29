#!/bin/bash
# Lancé DANS le simulateur Android de GitHub (voir .github/workflows/outils.yml) : $1 = tv, tel ou son
S=/tmp/essais; mkdir -p $S; P=com.dreguel.onde
if [ "$1" = son ]; then
  D=/tmp/son; mkdir -p $D; python3 outils/extrait_son.py $D/x.wav && cd $D
  ffmpeg -v error -y -i x.wav -ac 2 -c:a aac -b:a 192k -movflags +faststart film.m4a
  ffmpeg -v error -y -i x.wav -filter_complex "[0]pan=5.1|FL=0.3*c0|FR=0.3*c0|FC=c0|LFE=0*c0|BL=0*c0|BR=0*c0" -c:a eac3 -b:a 448k -movflags +faststart film51.mp4
  (python3 -m RangeHTTPServer 8098 >/dev/null 2>&1 &); cd - >/dev/null
  adb install -r -g build/app/outputs/flutter-apk/app-debug.apk >/dev/null; adb logcat -c
  for i in $(seq 1 25); do adb shell input keyevent 24; done
  adb shell am start -W -n $P/.MainActivity >/dev/null
  for i in $(seq 1 90); do sleep 4; adb logcat -d | grep -q "BANC FIN" && break; done
  adb logcat -d > $S/logcat.txt; grep -aoE "BANC .*" $S/logcat.txt | tee $S/rapport.md; grep -q "BANC FIN" $S/rapport.md; exit
fi
(python3 outils/serveur.py > $S/serveur.txt 2>&1 &)
for i in $(seq 1 100); do curl -s "http://127.0.0.1:8099/essai" | grep -q '"pret": true' && break; sleep 3; done; cat $S/serveur.txt
adb shell settings put global window_animation_scale 0
adb install -r build/app/outputs/flutter-apk/app-debug.apk >/dev/null
python3 outils/robot.py $1 --sortie $S --touches ${TOUCHES:-250} --graine ${GRAINE:-1} --seul "$SEUL" --part "${PART:-1}/${PARTS:-1}"
