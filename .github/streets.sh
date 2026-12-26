mkdir -p shots; P=com.feyyeousal.feyye_ousal; s() { adb exec-out screencap -p > "shots/$1.png"; }
adb shell settings put global hide_error_dialogs 1; adb install app-release.apk; adb logcat -G 8M; adb logcat -c
adb shell monkey -p $P -c android.intent.category.LAUNCHER 1 >/dev/null; sleep 35
tap() { adb shell uiautomator dump /sdcard/u.xml >/dev/null; adb pull /sdcard/u.xml u.xml >/dev/null
  xy=$(python3 -c "
import re,sys
for n in re.findall(r'<node [^>]*>',open('u.xml',encoding='utf8').read()):
    if sys.argv[1] in n:
        a,b,c,d=map(int,re.search(r'bounds=\"\[(\d+),(\d+)\]\[(\d+),(\d+)\]\"',n).groups()); print((a+c)//2,(b+d)//2); break" "$1"); echo "tap $1 -> $xy"; [ -n "$xy" ] && adb shell input tap $xy; sleep 3; }
tap 'التالي'; tap 'ليس الآن'; s 0; tap 'تخطّ'; tap 'لاحق'; sleep 20; s 1-start
adb shell input tap 700 220; sleep 5; adb shell input tap 540 210; sleep 3; adb shell input text Hamra; sleep 8; s 2-search
adb shell input tap 540 340; sleep 25; s 3-found
adb shell input swipe 300 700 900 900 400; sleep 12; s 4-moved
adb shell input tap 540 210; sleep 2; adb shell input tap 95 220; sleep 2; adb shell input text iisesolutions; sleep 7; adb shell input tap 540 340; sleep 25; s 5-company
adb logcat -d | grep -iE 'mbgl|maplibre' | cut -c1-600 > shots/mbgl.txt
adb shell settings get global animator_duration_scale; adb logcat -d | grep -v "CompositionEngine" | grep -iE "mbgl|maplibre|flutter|FATAL|AndroidRuntime" | cut -c1-400 | tail -150 > shots/log.txt
exit 0
