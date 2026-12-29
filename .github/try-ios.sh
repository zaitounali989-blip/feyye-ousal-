# L app l 7a2i2e 3a iPhone wehme, ma3 jawle (ios_res/tour.dart). Akhbar wehmiyye.
ID=com.feyyeousal.feyyeOusal; mkdir -p shots srv; rm -f done
python3 .github/fake-news.py closed > srv/closures.json
UDID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=[x for v in json.load(sys.stdin)['devices'].values() for x in v if 'Pro Max' in x['name']]
print(d[-1]['udid']); print(d[-1]['name'],file=sys.stderr)")
xcrun simctl boot $UDID; xcrun simctl bootstatus $UDID >/dev/null
xcrun simctl status_bar $UDID override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
xcrun simctl location $UDID set 33.8720,35.4955
xcrun simctl install $UDID build/ios/iphonesimulator/Runner.app
xcrun simctl privacy $UDID grant location $ID
python3 .github/try-ios.py $UDID > shots/log.txt 2>&1 &
sleep 2; xcrun simctl launch $UDID $ID
for i in $(seq 80); do sleep 10; [ -f done ] && break; done
[ -f done ] && echo "TOUR DONE" || { echo "TOUR DID NOT END"; xcrun simctl io $UDID screenshot shots/99-end.png; }
echo "alive: $(xcrun simctl spawn $UDID launchctl list | grep -c $ID)"; cat shots/log.txt
ls ~/Library/Logs/DiagnosticReports 2>/dev/null | grep -i runner
exit 0
