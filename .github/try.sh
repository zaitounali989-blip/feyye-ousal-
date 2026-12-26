# L ta3rif, l splash, l icon, nos5a jdide, w bala internet. Ma byeb3at wala report.
mkdir -p shots srv; echo '{"build": 999999, "version": "9.9.9"}' > srv/version.json
python3 -m http.server 8000 -d srv >/dev/null 2>&1 &
P=com.feyyeousal.feyye_ousal
s() { adb exec-out screencap -p > "shots/$1.png"; }
start() { adb shell monkey -p $P -c android.intent.category.LAUNCHER 1 >/dev/null; }
tap() {
  adb shell uiautomator dump /sdcard/u.xml >/dev/null; adb pull /sdcard/u.xml u.xml >/dev/null
  python3 - "$1" <<'E' > xy
import re,sys
for n in re.findall(r'<node [^>]*>',open('u.xml',encoding='utf8').read()):
    if sys.argv[1] in n:
        a,b,c,d=map(int,re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n).groups()); print((a+c)//2,(b+d)//2); break
E
  echo "tap $1 -> $(cat xy)"; [ -s xy ] && adb shell input tap $(cat xy); sleep 3; }
adb shell settings put global hide_error_dialogs 1
adb install app-release.apk; adb logcat -c
start; for i in 1 2 3 4 5; do s 0-splash-$i; done
sleep 25; s 1-intro
tap 'التالي'; s 2-location; tap 'اسمح بالموقع'; s 3-permission
adb shell uiautomator dump /sdcard/u.xml >/dev/null; adb pull /sdcard/u.xml u.xml >/dev/null; grep -q 'While using' u.xml && tap 'While using'
s 4-trip; tap 'حدّد بيتك وعملك"'; sleep 25; s 5-pick-home; tap 'إلغاء'; sleep 6; s 6-map-update
tap 'ليس الآن'; sleep 1; s 7-dismissed
adb shell am force-stop $P; adb shell svc wifi disable; adb shell svc data disable; sleep 4
start; sleep 25; s 8-offline
adb shell svc wifi enable; adb shell svc data enable; sleep 45; s 9-back-online
adb shell cmd uimode night yes; adb shell am force-stop $P; sleep 2
start; for i in 1 2 3 4; do s a-splash-dark-$i; done; sleep 20; s b-dark
adb shell input keyevent HOME; sleep 2; adb shell input swipe 540 1900 540 500 300; sleep 3; s c-icon
adb logcat -d | grep -E "flutter|FATAL|AndroidRuntime" | tail -60 > shots/log.txt
exit 0
