mkdir -p shots
adb shell settings put secure immersive_mode_confirmations confirmed
adb install app.apk
adb logcat -c
adb shell monkey -p com.feyyeousal.feyye_ousal -c android.intent.category.LAUNCHER 1
s() { adb exec-out screencap -p > "shots/$1.png"; }
tap() {
  adb shell uiautomator dump /sdcard/u.xml >/dev/null; adb pull /sdcard/u.xml u.xml >/dev/null
  python3 - "$1" <<'P' > xy
import re,sys
for n in re.findall(r'<node [^>]*>',open('u.xml',encoding='utf8').read()):
    if sys.argv[1] in n:
        a,b,c,d=map(int,re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n).groups()); print((a+c)//2,(b+d)//2); break
P
  echo "tap $1 -> $(cat xy)"; adb shell input tap $(cat xy); sleep 3; }
sleep 40; tap 'Wait'; s 1-start
# Wad3 l tajribe awwal: l test ma lezem yeb3at report 7a2i2e.
tap 'وضع التجربة'
tap 'بلّغ عن'
sleep 6; tap 'احتجاج'; s 2-report
tap 'بلّغ'; sleep 5; s 3-pin
adb shell input tap 540 1200; sleep 3; s 4-details
tap 'ما زالت'
adb shell input tap 540 1200; sleep 3; tap 'ما زالت'; sleep 5; s 4b-line
adb shell input swipe 540 1900 540 900 300; sleep 3; s 5-confirmed
P=$(adb shell pidof com.feyyeousal.feyye_ousal); adb logcat -d --pid=$P | grep -E "flutter|Mbgl|FATAL" | tail -60 > shots/log.txt
