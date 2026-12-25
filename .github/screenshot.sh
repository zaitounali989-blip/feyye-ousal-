mkdir -p shots
adb install app.apk
adb logcat -c
adb shell monkey -p com.feyyeousal.feyye_ousal -c android.intent.category.LAUNCHER 1
for n in 1 2 3 4 5 6 7 8 9 10 11 12; do sleep 14; adb exec-out screencap -p > shots/d$(printf %02d $n).png; done
P=$(adb shell pidof com.feyyeousal.feyye_ousal); adb logcat -d --pid=$P | tail -400 > shots/log.txt
