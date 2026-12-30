# iPhone / App Store

L project ma mawjoud bel repo: `flutter create` + `ios_res/setup.rb` bya3mlou (workflow **iPhone**). Ma baddak Mac.

## Lamma tsir jehez (marra we7de)
1. Eshterik b **Apple Developer Program** (99 USD bel sene): https://developer.apple.com/programs/enroll/
2. GitHub Pages sha8al: Apple baddo link la saf7et l khousousiye (`web/privacy.html`).
3. App Store Connect > Users and Access > Integrations > **App Store Connect API** > key jdid, dor **Admin**. Nazzil l `.p8` (byenzal marra we7de).
4. developer.apple.com > Identifiers > App ID: `com.feyyeousal.feyyeOusal`.
5. App Store Connect > Apps > **+**: iOS, l logha Arabic, nafs l bundle ID, SKU `feyye-ousal`.
6. GitHub > Settings > Secrets and variables > Actions > Secrets: `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY` (kel li b alb l .p8). **Ma teb3aton b chat wala t7otton bel code.**
7. Actions > **iPhone** > Run workflow > 3allim **Upload to App Store Connect**. (Hal khotwe ma tjarrabet: ma btemshe bala 7seb.)
8. TestFlight 3a iPhone 7a2i2e, ba3da **Submit for Review**.
9. Ba3d l mouwef2a: GitHub > Variables > `STORE_URL` = link l App Store.

## L nosous
**Name:** فيي أوصل؟
**Subtitle (ar):** الطرقات المقطوعة في لبنان
**Category:** Navigation (tenye: News)   **Price:** Free
**Keywords (ar):** طرقات,لبنان,قطع,زحمة,خريطة,بيروت,سير,طريق,بديلة,مقطوعة
**Privacy Policy:** https://zaitounali989-blip.github.io/feyye-ousal-/privacy.html
**Support:** https://github.com/zaitounali989-blip/feyye-ousal-/issues

**Description (ar):**
اعرف الطريق المقطوعة قبل أن تنطلق.

«فيي أوصل؟» يجمع أخبار قطع الطرقات وفتحها في لبنان ويضعها على الخريطة. وإذا كانت طريقك مقطوعة، يقترح عليك طريقاً غيرها.

• الطرقات المقطوعة على الخريطة، مع وقت الخبر
• طريق بديلة تتجنّب القطع المعروف
• اختر من أين وإلى أين من عناوينك المحفوظة، واعرف وضع طريقك كلما فتحت التطبيق
• بحث عن الأماكن والمحلات في لبنان
• اسمع الوضع بصوت عربي
• ملخص اليوم
• بالعربية والإنكليزية والفرنسية، بلا حساب وبلا إعلانات

التطبيق ليس مصدراً رسمياً، وقد يتأخر الخبر أو ينقص. للتأكد اتصل بغرفة التحكم المروري: 1720.

**Description (en):**
Know which road is closed before you go.

Feyye Ousal? gathers news of road closures in Lebanon and puts them on a map. If your road is closed, it suggests another way.

• Closed roads on the map, with the time of the news
• Other routes that avoid known closures
• Pick from and to from your saved addresses, and see how your road is each time you open the app
• Search for places and shops in Lebanon
• Hear the situation read aloud
• Daily summary
• Arabic, English and French, with no account and no ads

This is not an official source, and news can be late or incomplete. To be sure, call the Traffic Management Center: 1720.

**Review notes (en):**
No account is needed. The app covers Lebanon only: to test routes, search "Khalde" and choose "Hamra" as the start, or set the simulated location to 33.8720, 35.4955. Some days have no closures, and the list is then empty. Location is used only while the app is open.

## App Privacy (l as2ile b App Store Connect)
- Location > Precise Location: App Functionality, not linked, no tracking.
- Search History: App Functionality, not linked, no tracking.
- Gheir hek: la.

## Lezem tna3ref abel ma tb3at
- **Tanbihat l 2ate3 ma mawjoude bel iPhone.** Baddon key men Apple (APNs), y3ne 7seb madfou3, w code zyede. L zerr mkhabba, w l wasef ma bi 2oul enno fi.
- **7o2ou2 l akhbar:** Apple bi tes2al iza ma3ak 7a2 testa3mel ma7tawa gheirak, w l app bi farje 3anewin men mawe2e3 akhbar. Khod mouwef2a khattiye, aw ma tfarje l 3anewin.
- Age rating: jaweb 3al as2ile metel ma hiyye; l akhbar momken tezkor 7arb aw 3onf.
- Sowar 6.9": branch `ios-shots` (akhbar wehmiyye; sawwerha men jdid 3a akhbar 7a2i2iyye abel l nasher).
