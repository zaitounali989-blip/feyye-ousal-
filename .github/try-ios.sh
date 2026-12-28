# L app 3a iPhone wehme: l ta3rif, so2el l mawke3, l map, l ba7es, w tari2. Akhbar wehmiyye.
export MAESTRO_CLI_NO_ANALYTICS=1 PATH="$PATH:$HOME/.maestro/bin"
ID=com.feyyeousal.feyyeOusal; mkdir -p shots srv
python3 .github/fake-news.py closed > srv/closures.json; python3 -m http.server 8000 -d srv >server.txt 2>&1 &
UDID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=[x for v in json.load(sys.stdin)['devices'].values() for x in v if 'Pro Max' in x['name']]
print(d[-1]['udid']); print(d[-1]['name'],file=sys.stderr)")
xcrun simctl boot $UDID; xcrun simctl bootstatus $UDID >/dev/null
xcrun simctl status_bar $UDID override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
xcrun simctl location $UDID set 33.8720,35.4955
xcrun simctl install $UDID build/ios/iphonesimulator/Runner.app
s() { xcrun simctl io $UDID screenshot shots/$1.png >/dev/null 2>&1; }
# do_ <name> <maestro steps>
do_() { printf 'appId: %s\n---\n%s\n' "$ID" "$2" > flow.yaml
  if maestro --device $UDID test flow.yaml > flow.txt 2>&1; then echo "ok   $1"; else echo "FAIL $1"; tail -15 flow.txt; fi; sleep 3; s "$1"; }
xcrun simctl launch --stdout="$PWD/app.txt" --stderr="$PWD/app-err.txt" $UDID $ID; sleep 1; s 0-launch; sleep 14; s 1-intro
do_ 2-location-step '- tapOn: "التالي"'
do_ 3-permission '- tapOn: "متابعة"'
do_ 4-daily '- tapOn: ".*(While Using|أثناء استخدام|أثناء).*"'
do_ 5-map '- tapOn: "لاحقاً"'; sleep 25; s 5-map-later
do_ 6-settings '- tapOn: "الإعدادات"'
do_ 7-english '- tapOn: "English"
- swipe: {start: "50%,60%", end: "50%,98%"}'
do_ 8-search '- tapOn: ".*Where to.*"
- inputText: "Khalde"'; sleep 6; s 8-search-results
do_ 9-route '- tapOn: {point: "50%,20%"}'; sleep 25; s 9-route-later
do_ a-listen '- tapOn: "Listen"'
do_ b-closed '- tapOn: "Close directions"'
echo "alive: $(xcrun simctl spawn $UDID launchctl list | grep -c $ID)"
cat app.txt app-err.txt | tail -60 | tee shots/log.txt
xcrun simctl spawn $UDID log show --last 10m --predicate 'process == "Runner" && messageType >= 16' --style compact 2>/dev/null | tail -30 >> shots/log.txt
exit 0
