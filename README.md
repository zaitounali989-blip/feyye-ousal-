# فيي أوصل؟ / Feyye Ousal?

Toro2 ma2tou3a b Lebnen 3al map. Flutter + RSS men 10 mawe2e3 akhbar. Kello automatic, bala tabligh manual. Telegram bot jehez, ekhtiyare.

    RSS -> backend (GitHub Actions) -> closures.json (branch "data") -> app
    Users    -> Supabase ------------------------------------------------> app

## Tashghil
1. 7ott l project b repo **public** 3a GitHub (Actions free lal public; bel private l kel 5 d2aye2 btekhlas l 7ossa).
2. Settings > Actions > General > Workflow permissions: **Read and write**.
3. Actions > **Fetch news** > Run workflow. Ba3da byemshe la7alo.
4. Actions > **Build APK** > Run workflow. L APK byotla3 b Releases.
5. Actions > **Check places** > Run workflow: bi 2aren l coordinates ma3 OpenStreetMap. Sala7 li janbon `!!` b `backend/src/places.js`.

## Supabase
Project `feyye-ousal` (free, Frankfurt).
- `supabase/schema.sql`: tables, functions w 7imeye.
- `backend/src/edge.js` + `backend/build-edge.mjs`: l function `fetch-news`. pg_cron bi sha88ela kel 3 d2aye2.
- L publishable key bel APK mesh serr: ma fi ye3mel shi gheir l functions l masmou7a.
- GitHub Actions `Fetch news` byeb2a nesekhet e7tiyat iza Supabase wa2af.
- Iza ghayyart l filter aw l amaken, lezem deploy jdid la `fetch-news`.

## Tajribe bala server
Actions > **Screenshot test** bi jarreb l APK 3a emulator w bi khazzen sowar.

## Telegram bot
1. B Telegram, eftah **@BotFather** > `/newbot`, w khod l token.
2. GitHub > Settings > Secrets and variables > Actions > **New repository secret**: `TELEGRAM_BOT_TOKEN`. Ma t7otto bel code wala b chat.
3. Lal tajribe: e3mol channel **public** taba3ak, zid l bot admin, w 7ott username-a b **Variables**: `TEST_CHANNEL`.
4. Admin @bintjbeilnews yzid l bot admin 3al channel (bala wala ezen).
5. Actions > Fetch news > **Enable workflow**.

L bot bye2bal posts men hal channels bas. L filter (`backend/src/extract.js`) bi khalli akhbar 2ate3/fate7 l toro2 w bi sheel l be2e.

## Masader l akhbar
10 mawe2e3 b RSS rasmi w free: Lebanon24, Janoubia, w li b `backend/src/sources/rss.js` (3enwen w link bas). Actions > **Check sources** bi farje meen shaghal w shu btetla3 l natije, bala ma yenshor.
- Ta3li2 siyese ("Bassil: ... fat7 l tari2") ma byefta7 tari2.
- "Ba3d 2ate3 tari2 X" bi medd 3omr l 2ate3 (6 se3at bel ktir), w ma byefta7 2ate3 jdid.
- Khabar mankoul aw met2akhir ba3d ma fat7et l tari2 ma byerja3 bi sakkerha.
- Mawe2e3 btorfod l server (403) ma mnetle3b 3laya: baddon ezen.

## Zyedet TMC
Ektob `backend/src/sources/tmc.js` bi nafs shakl `lbci.js`, w zido b `sources/index.js`. L app ma bta7tej update.

## Directions
`lib/directions.dart`: Valhalla taba3 FOSSGIS (free, bala key, talab wa7ad bel sene lal shakhes). Iza l tari2 l 3adiye ma2tou3a, mnes2al marra tenye ma3 `exclude_locations`. Iza kebret l app, lezem server khas.

## Web
Nafs l code. `web.yml` byebni l site w bi jarrbo b Chrome (sowar b branch `web-shots`), w men `main` bi 7etto b branch `gh-pages`. Marra we7de: Settings > Pages > Deploy from a branch > `gh-pages`.

## iPhone
Nafs l code. `ios.yml` byebni w bi jarreb 3a iPhone wehme (sowar b branch `ios-shots`). Kel shi 3an l App Store: `ios_res/STORE.md`.

## Lezem tna3ref
- L RSS bya3te 3enwen w awwal l khabar bas. Iza l amaken mesh maktoubin fi, l app bi farje l khabar ma3 link, w ma bi khammen.
- Shorout LBCI btemna3 l scraping w l esti3mel l tijare. Khod mouwaf2eton 2abl l nasher: support@lbcgroup.tv
- L reports taba3 l nes nshalo men l app (0.13.0). L tables w l functions ba3don b Supabase la ajel l nosakh l adime.
- L APK mawke3 b debug key, lal tajribe bas. Google Play baddo key khas.
