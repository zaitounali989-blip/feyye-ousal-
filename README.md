# فيي أوصل؟ / Feyye Ousal?

Toro2 ma2tou3a b Lebnen 3al map. Flutter + RSS Lebanon24 w Janoubia + reports men l nes. Telegram bot jehez, ekhtiyare.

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
- `backend/src/edge.js` + `backend/build-edge.mjs`: l function `fetch-news`. pg_cron bi sha88ela kel 10 d2aye2.
- L publishable key bel APK mesh serr: ma fi ye3mel shi gheir l functions l masmou7a.
- GitHub Actions `Fetch news` byeb2a nesekhet e7tiyat iza Supabase wa2af.
- Iza ghayyart l filter aw l amaken, lezem deploy jdid la `fetch-news`.

## Tajribe bala server
Ekbos ayounet l mokhtabar 3a ras l app. L reports byeb2o 3a telephonak bas.
Actions > **Screenshot test** bi jarreb l APK 3a emulator w bi khazzen sowar.

## Telegram bot
1. B Telegram, eftah **@BotFather** > `/newbot`, w khod l token.
2. GitHub > Settings > Secrets and variables > Actions > **New repository secret**: `TELEGRAM_BOT_TOKEN`. Ma t7otto bel code wala b chat.
3. Lal tajribe: e3mol channel **public** taba3ak, zid l bot admin, w 7ott username-a b **Variables**: `TEST_CHANNEL`.
4. Admin @bintjbeilnews yzid l bot admin 3al channel (bala wala ezen).
5. Actions > Fetch news > **Enable workflow**.

L bot bye2bal posts men hal channels bas. L filter (`backend/src/extract.js`) bi khalli akhbar 2ate3/fate7 l toro2 w bi sheel l be2e.

## Zyedet TMC
Ektob `backend/src/sources/tmc.js` bi nafs shakl `lbci.js`, w zido b `sources/index.js`. L app ma bta7tej update.

## Directions
`lib/directions.dart`: Valhalla taba3 FOSSGIS (free, bala key, talab wa7ad bel sene lal shakhes). Iza l tari2 l 3adiye ma2tou3a, mnes2al marra tenye ma3 `exclude_locations`. Iza kebret l app, lezem server khas.

## Web
Nafs l code. `web.yml` byebni l site w bi jarrbo b Chrome (sowar b branch `web-shots`), w men `main` bi 7etto b branch `gh-pages`. Marra we7de: Settings > Pages > Deploy from a branch > `gh-pages`.

## Lezem tna3ref
- L RSS bya3te 3enwen w awwal l khabar bas. Iza l amaken mesh maktoubin fi, l app bi farje l khabar ma3 link, w ma bi khammen.
- Shorout LBCI btemna3 l scraping w l esti3mel l tijare. Khod mouwaf2eton 2abl l nasher: support@lbcgroup.tv
- L device ID byen3amal 3al telephone, fa 7ada techni fi yzawwer votes. 2abl nasher kbir, zid Supabase Auth aw App Check.
- L APK mawke3 b debug key, lal tajribe bas. Google Play baddo key khas.
