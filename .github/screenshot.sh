mkdir -p shots
adb shell settings put global hide_error_dialogs 1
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
sleep 40
adb shell uiautomator dump /sdcard/u.xml >/dev/null; adb shell cat /sdcard/u.xml | grep -q 'responding' && tap 'Wait'
s 1-start
# Wad3 l tajribe awwal: l test ma lezem yeb3at report 7a2i2e.
tap 'وضع التجربة'
adb shell uiautomator dump /sdcard/u.xml >/dev/null; adb shell cat /sdcard/u.xml | grep -q 'هاتفك فقط' || { echo 'test mode is off, stopping'; exit 0; }
adb emu geo fix 35.4955 33.8860
tap 'موقعي'; s 1b-permission; tap 'While using'; adb emu geo fix 35.4956 33.8861; sleep 8; s 1c-me
tap 'حدّد بيتك'; sleep 3
adb shell input tap 540 210; sleep 3; adb shell input text Khalde; sleep 6; s 2-search
adb shell input tap 540 340; sleep 6; s 2b-home
tap 'هذا بيتي'
adb shell input tap 540 210; sleep 3; adb shell input text Hamra; sleep 6; s 2c-search
adb shell input tap 540 340; sleep 6
tap 'هذا عملي'; sleep 9; s 3-route
tap 'بلّغ عن'; sleep 4; s 4-report
tap 'احتجاج'; tap 'بلّغ'; sleep 5
for i in 1 2; do tap 'تجربة، '; sleep 2; tap 'ما زالت'; done; sleep 4; s 5-blocked
adb shell input swipe 540 1900 540 900 300; sleep 3; s 6-list
P=$(adb shell pidof com.feyyeousal.feyye_ousal); adb logcat -d --pid=$P | grep -E "flutter|Mbgl|FATAL" | tail -60 > shots/log.txt
