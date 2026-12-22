mkdir -p /tmp/o
adb install -r build/app/outputs/flutter-apk/app-debug.apk >/dev/null
P=com.dreguel.onde
alive() { echo "PERF $1 : $(adb shell pidof $P | tr -d '\r' | sed 's/^$/ARRETEE/') $(adb shell dumpsys activity activities | grep -m1 mResumedActivity | tr -d '\r' | cut -c1-90)"; }
adb shell am start -W -n $P/.MainActivity >/dev/null; sleep 30; alive "1er lancement"; adb shell am force-stop $P; sleep 3; adb logcat -c
adb shell "screenrecord --time-limit 25 --bit-rate 12000000 /sdcard/v.mp4" & sleep 1
adb shell am start -W -n $P/.MainActivity >/dev/null; wait; alive "apres l'intro"; adb pull /sdcard/v.mp4 /tmp/o/v.mp4 >/dev/null
adb exec-out screencap -p > /tmp/o/fin.png
adb shell am force-stop $P; sleep 1; adb shell am start -n $P/.MainActivity >/dev/null; for i in 1 2 3 4 5 6 7 8 9 10; do sleep 0.7; adb shell input keyevent 21; done; sleep 3; alive "intro passee"; adb exec-out screencap -p > /tmp/o/passe.png
# quitter pendant l'intro puis revenir
adb shell am force-stop $P; sleep 1; adb shell am start -n $P/.MainActivity >/dev/null; sleep 5; adb shell input keyevent 3; sleep 3; adb shell am start -n $P/.MainActivity >/dev/null; sleep 6; alive "quittee puis rouverte"; adb exec-out screencap -p > /tmp/o/retour.png
adb logcat -d > /tmp/o/log.txt; grep -aE "FATAL EXC|E AndroidRuntime|E flutter|I flutter.*(xception|rror)" /tmp/o/log.txt | cut -c30-230 | head -30 | sed 's/^/PERF /'
ffmpeg -v error -y -i /tmp/o/v.mp4 -vf "fps=2,scale=480:-2,tile=6x9" -frames:v 1 /tmp/o/planche.png
