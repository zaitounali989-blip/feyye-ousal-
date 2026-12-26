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
tap 'الإعدادات'; s 1a-settings; tap 'وضع التجربة'; sleep 2
adb shell uiautomator dump /sdcard/u.xml >/dev/null; adb shell cat /sdcard/u.xml | grep -q 'هاتفك فقط' || { echo 'test mode is off, stopping'; exit 0; }
tap 'ملخص اليوم'; sleep 4; s 2-today; tap '7 أيام'; sleep 2; s 3-week
adb shell input keyevent BACK; sleep 2
tap 'حدّد بيتك'; sleep 3
adb shell input tap 540 210; sleep 3; adb shell input text Khalde; sleep 6
adb shell input tap 540 340; sleep 6; tap 'هذا بيتي'
adb shell input tap 540 210; sleep 3; adb shell input text Hamra; sleep 6
adb shell input tap 540 340; sleep 6; tap 'هذا عملي'; sleep 9
tap 'اسمع الوضع'; sleep 2; s 4-voice
tap 'الإعدادات'; tap 'داكن'; sleep 2; s 5-dark-settings; tap 'English'; sleep 2
adb shell input keyevent BACK; sleep 10; s 6-dark-en
tap 'Settings'; tap 'Français'; tap 'Clair'; adb shell input keyevent BACK; sleep 9; s 7-light-fr
P=$(adb shell pidof com.feyyeousal.feyye_ousal); adb logcat -d --pid=$P | grep -E "flutter|Mbgl|FATAL" | tail -60 > shots/log.txt
