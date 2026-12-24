# Hyderabadi Rentals

Flutter app to find and post hostels, rooms, flats, houses, villas and co-living homes for rent in Hyderabad, and shops, offices and other places for a business. Its look, structure and animations come from the Mokshgna customer app.

Three parts: the Android app, a server with its database, and web pages for the admin dashboard and the APK download.

## What works

- Accounts with a mobile number and password; posts are shared between everyone
- Homes first. Shops and business places have a page of their own, opened from the end of Home, and never mix with homes
- Places near you, an area, another city or a point on the map, 1 to 40 km around it, with dropdown filters and a map with prices
- Post in 6 steps, with the needed and optional details of each type (`lib/fields.dart`, checked again in `server/server.mjs`)
- Free: 5 places of any type at a time, for 7 days. A flat, a room or a shop is one place, and so is each room of a PG. Plans give more, keep posts up and show a blue tick. All numbers are set in the dashboard
- Posts are counted for the person and the phone together, and the same place cannot be posted twice
- Reminders on the phone before a post or plan ends, alerts for new posts that fit a repeated search
- Owners see who visited; numbers only of people who got in touch or allow it
- Plans are paid through Razorpay or Cashfree (UPI, cards, banks, wallets), or by UPI ID, any payment link or a call until keys are set
- Room and flat numbers stay private unless the owner shows them
- Report a post; ask for a visit; call or WhatsApp the owner
- The app offers new versions, and can require one

## Admin dashboard

`/admin`: homes, people, revenue and payments, plans, banners and ads, reports, app updates and settings. The first time, it asks for the one-time code in `setup-code.txt` in the server's data folder.

## Payments

`server/gateways/` holds one small file for each payment company: Razorpay and Cashfree. Another is added with a file there and one in `server/public/gates/`; `index.mjs` says what it needs. The app opens `/pay/<order>`, where the company's own window takes the payment. A plan starts only after the server has asked the company and seen the full amount for that order: when the page reports back, on the webhook `/api/gateway/<company>`, when the app asks, and every five minutes for a day. The keys are typed in under Settings, Online payment, and live in `pay.json` in the data folder, outside the database and its backups. Test keys work only for one chosen mobile number and never count as revenue.

## Still to do

| Part | Now | Needed |
|---|---|---|
| Mobile number check | Not checked | An SMS service |
| Forgotten password | An admin resets it | An SMS service |
| Payments | Needs keys | An account with Razorpay or Cashfree in the owner's name |
| Alerts while the app is closed | Only post and plan reminders | A push service such as Firebase |
| Example homes | Shown until turned off in Settings | Real posts |
| APK signing | Debug key | Private key for Google Play |

## Server

Node 24 with SQLite, no packages. Run it with `node server/server.mjs`, or `docker compose up -d --build` in `server/`. It keeps the database, photos, APKs and seven daily backups in `DATA_DIR`. Tests: `node --test server/test/api.test.mjs`.

**Going live.** Push to `main`. The VPS looks at GitHub every minute (`server/deploy/update.py`), runs the server tests, rebuilds, and goes back to the version before if the new one is not healthy. Its log is `/var/log/rentals-update.log`.

**New app version.** Raise `version:` in `pubspec.yaml` and the numbers in `lib/api.dart`, build the APK with `flutter build apk --release --target-platform android-arm,android-arm64`, and make a GitHub release with it named `hyderabadi-rentals-<version>-b<build>.apk`. The first paragraph of the release text is shown as what's new. The download page has it within three minutes, and the app offers it.

Or publish a build from the dashboard, or with `node server.mjs release <file.apk> <version> <build> <notes>`.

## Code

- `lib/data.dart` areas, categories, listings; categories and example homes
- `lib/store.dart` app state and rules
- `lib/ui.dart` colours, text and shared parts
- `lib/api.dart` the server address and app version
- `lib/anim.dart` skyline, door, house and building animations; `lib/santa.dart` the Christmas flights
- `lib/screens/` every page
- `test/` rules, the full sign-up and posting flow, and every page in three phone sizes: `flutter test`

On Windows keep the project in a short folder path, or the build tools fail.

Photos: Unsplash License and Wikimedia Commons, credited in the app under Account, Photo credits. Santa and his sleigh were made for this app; his reindeer are the Stag model by Quaternius (CC0). Font: Hanken Grotesk, SIL Open Font License.
