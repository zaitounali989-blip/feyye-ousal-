mkdir -p shots
adb install app.apk
adb logcat -c
adb shell monkey -p com.feyyeousal.feyye_ousal -c android.intent.category.LAUNCHER 1
s() { adb exec-out screencap -p > "shots/$1.png"; }
sleep 40; s 1-start
adb shell uiautomator dump /sdcard/u.xml; adb pull /sdcard/u.xml shots/ui.xml
tap() { # bi lae2e l zerr men esmo
  adb shell uiautomator dump /sdcard/u.xml >/dev/null; adb pull /sdcard/u.xml u.xml >/dev/null
  python3 - "$1" <<'P' > xy
import re,sys
for n in re.findall(r'<node [^>]*>',open('u.xml',encoding='utf8').read()):
    if sys.argv[1] in n:
        a,b,c,d=map(int,re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n).groups()); print((a+c)//2,(b+d)//2); break
P
  echo "tap $1 -> $(cat xy)"; adb shell input tap $(cat xy); sleep 3; }
tap 'تحديث'; sleep 15; s 1b-refreshed
adb shell input swipe 540 1200 540 1200 50; adb shell input tap 540 1000; adb shell input tap 540 1000; sleep 12; s 1c-zoom
tap 'وضع التجربة'
tap 'طريق مقطوعة'
adb shell input tap 540 1300; sleep 3; s 2-reasons
tap 'احتجاج'; sleep 6; s 3-pin
adb shell input tap 540 1300; sleep 3; s 4-details
tap 'ما زالت مقطوعة'
adb shell input tap 540 1300; sleep 3; tap 'ما زالت مقطوعة'; sleep 2; s 5-confirmed
adb logcat -d | grep -iE "flutter |AndroidRuntime: (FATAL|Shut)|Mbgl|maplibre|glyph" | tail -80 > shots/log.txt
