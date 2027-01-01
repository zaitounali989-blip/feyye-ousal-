# L tanbih: bayt w shoghol, l zerr, w ba3da 2ate3 wehme w l app msakkar. L akhbar men server wehme.
mkdir -p shots srv; echo '{"build": 1, "version": "0"}' > srv/version.json; python3 .github/fake-news.py empty > srv/closures.json
python3 -m http.server 8000 -d srv >server.txt 2>&1 &
P=com.feyyeousal.feyye_ousal
s() { adb exec-out screencap -p > "shots/$1.png"; }
start() { adb shell monkey -p $P -c android.intent.category.LAUNCHER 1 >/dev/null; }
tap() {
  adb shell uiautomator dump /sdcard/u.xml >/dev/null; adb pull /sdcard/u.xml u.xml >/dev/null
  python3 - "$1" <<'E' > xy
import re,sys
for n in re.findall(r'<node [^>]*>',open('u.xml',encoding='utf8').read()):
    if re.search(sys.argv[1].replace('\\|','|'), n):
        a,b,c,d=map(int,re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n).groups()); print((a+c)//2,(b+d)//2); break
E
  echo "tap $1 -> $(cat xy)"; [ -s xy ] && adb shell input tap $(cat xy); sleep 3; }
dump_() { adb shell dumpsys jobscheduler | grep -E "JOB .*$P" | sort -u; }
# L job hal2 b namespace: "JOB @androidx.work.systemjobscheduler@#u0a192/1: ..."
run_() { (dump_ | grep -oE "u0a[0-9]+/[0-9]+" | cut -d/ -f2; seq 0 6) | sort -nu | while read j; do
  echo "run $j: $(adb shell cmd jobscheduler run -f -n androidx.work.systemjobscheduler $P $j </dev/null 2>&1 | tail -1) / $(adb shell cmd jobscheduler run -f $P $j </dev/null 2>&1 | tail -1)"; done; }
adb root; sleep 5; adb wait-for-device
adb shell settings put global hide_error_dialogs 1; adb shell settings put global auto_time 0
adb install app-release.apk; adb logcat -c
start; sleep 30
# L telephone l wehme marrat bi 3alle2: "Pixel Launcher isn't responding".
for i in 1 2 3; do tap 'Wait"'; [ -s xy ] || break; sleep 8; done
tap 'التالي'; tap 'ليس الآن'; tap 'اختر طريقك"'; sleep 25; s 0-list
typed() { adb shell input tap 620 510; sleep 3; adb shell input text "$1"; sleep 7; s "$2"; tap "$3"; }
typed Hamra 1-typed 'الحمراء'; sleep 3
s 1-asks; adb emu geo fix 35.4955 33.8720; tap 'While using'; for i in 1 2 3 4; do adb emu geo fix 35.4955 33.8720; sleep 6; done; s 1-me-to-hamra
tap 'من&#10;'; s 1-from-list; tap 'content-desc="خلدة'; sleep 25; s 1-trip
adb shell input swipe 540 1500 540 1100 300; sleep 2; tap 'نبّهني'; s 2-permission
tap 'Allow"'; sleep 3; s 3-on; sleep 25
echo "jobs: $(dump_ | head -5)"; adb shell dumpsys jobscheduler $P | grep -E "JOB |Service:|namespace" | head -12
adb shell input keyevent HOME; sleep 2; sleep 5; adb shell "kill -9 \$(pidof $P)"; sleep 4; echo "running: [$(adb shell pidof $P)]"
python3 .github/fake-news.py closed > srv/closures.json
# Eshara 7a2i2iyye men Supabase/Firebase (cron "push-test" kel d2i2a), l app m2attal w bala ma nsha88el l fa7es l 3ade.
echo "alive before push: [$(adb shell pidof $P)] $(adb shell date)"
for i in 1; do
  adb shell dumpsys notification --noredact | grep -q "NotificationRecord.*pkg=$P" && { echo "PUSH ARRIVED after ~$((i*10-10))s"; break; }
  sleep 10; [ $i = 1 ] && echo "PUSH DID NOT ARRIVE"
done
s 4-push; adb logcat -d | grep -iE "alerts|FLTFire|FirebaseMessaging|flutter" | tail -8
adb shell date $(date -u -d '+16 min' +%m%d%H%M%Y.%S); sleep 3
run_
sleep 40; adb shell dumpsys notification --noredact | grep -A25 "pkg=$P" | grep -E "android.title|android.text|channel" | head
adb shell cmd statusbar expand-notifications; sleep 3; s 4-notification
# Marra tenye: ma lezem y3id nafs l tanbih.
adb shell date $(date -u -d '+33 min' +%m%d%H%M%Y.%S); run_; sleep 25
echo "notifications: $(adb shell dumpsys notification --noredact | grep -c "NotificationRecord.*pkg=$P")"
adb emu geo fix 35.4955 33.8720; tap 'قطع على طريقك'; sleep 12; s 5-asks; adb emu geo fix 35.4955 33.8720; tap 'While using'; adb emu geo fix 35.4955 33.8720; sleep 20; s 5-opened
# Ba3d l fat7: l tari2 li mnnabbeh 3anna mbayyne, w kabse 3laya btefta7a.
adb shell am force-stop $P; start; sleep 5; adb emu geo fix 35.4955 33.8720; sleep 25; s a-reopened
tap 'من خلدة إلى'; sleep 25; s b-watched-open; adb shell input keyevent BACK; sleep 4; s c-cleared
# Men mawke3e la 3enwen men l la2i7a, 3aks, w no2ta 3al map.
tap 'إلى&#10;'; s d-list; tap 'الدورة'; sleep 25; s e-from-me
tap 'اعكس الطريق'; sleep 25; s f-swapped
tap 'من&#10;'; tap 'اختر من الخريطة'; sleep 3; s g-map-pick; tap 'من هنا'; sleep 25; s h-map-picked
adb shell input keyevent BACK; sleep 3
tap 'إلى&#10;'; typed iisesolutions i-company 'ISE\|iis\|IIS'; sleep 25; s j-company-route
tap 'إلى&#10;'; s k-recents
cat server.txt | grep closures
adb logcat -d | grep -E "flutter|FATAL|WM-|Workmanager" | tail -60 > shots/log.txt
exit 0
