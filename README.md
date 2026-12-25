# فيي أوصل؟ / Feyye Ousal?

Toro2 ma2tou3a b Lebnen 3al map. Flutter + LBCI RSS + reports men l nes.

    LBCI RSS -> backend (GitHub Actions) -> closures.json (branch "data") -> app
    Users    -> Supabase ------------------------------------------------> app

## Tashghil
1. 7ott l project b repo **public** 3a GitHub (Actions free lal public; bel private l kel 5 d2aye2 btekhlas l 7ossa).
2. Settings > Actions > General > Workflow permissions: **Read and write**.
3. Actions > **Fetch news** > Run workflow. Ba3da byemshe la7alo.
4. Actions > **Build APK** > Run workflow. L APK byotla3 b Releases.
5. Actions > **Check places** > Run workflow: bi 2aren l coordinates ma3 OpenStreetMap. Sala7 li janbon `!!` b `backend/src/places.js`.

## Tef3il zerr l report (ekhtiyare)
1. Project free 3a supabase.com, w naffez `supabase/schema.sql` b SQL Editor.
2. GitHub > Settings > Secrets and variables > Actions > **Variables**: `SUPABASE_URL` w `SUPABASE_KEY` (l publishable/anon key, **mesh** l service_role).
3. Sha88el Build APK marra tenye.

## Tajribe bala server
Ekbos ayounet l mokhtabar 3a ras l app. L reports byeb2o 3a telephonak bas.
Actions > **Screenshot test** bi jarreb l APK 3a emulator w bi khazzen sowar.

## Zyedet TMC
Ektob `backend/src/sources/tmc.js` bi nafs shakl `lbci.js`, w zido b `sources/index.js`. L app ma bta7tej update.

## Lezem tna3ref
- L RSS bya3te 3enwen w awwal l khabar bas. Iza l amaken mesh maktoubin fi, l app bi farje l khabar ma3 link, w ma bi khammen.
- Shorout LBCI btemna3 l scraping w l esti3mel l tijare. Khod mouwaf2eton 2abl l nasher: support@lbcgroup.tv
- L device ID byen3amal 3al telephone, fa 7ada techni fi yzawwer votes. 2abl nasher kbir, zid Supabase Auth aw App Check.
- L APK mawke3 b debug key, lal tajribe bas. Google Play baddo key khas.
