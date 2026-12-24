# Hyderabadi Rentals

Flutter app to find and post hostels, rooms, flats, houses, villas and co-living homes for rent in Hyderabad. Its look, structure and animations come from the Mokshgna customer app.

Three parts: the Android app, a server with its database, and web pages for the admin dashboard and the APK download.

## What works

- Accounts with a mobile number and password; posts are shared between everyone
- Homes near you, by distance or area, with dropdown filters and a map with prices
- Post in 5 steps: type, room or flat number and floor, rent, photos, location
- Posts end by themselves, with a limit per person. Both numbers are set in the dashboard (7 days and 10 posts at first)
- Room and flat numbers stay private unless the owner shows them
- Report a post; ask for a visit; call or WhatsApp the owner
- The app offers new versions, and can require one

## Admin dashboard

`/admin`: homes, people, reports, app updates and settings. The first time, it asks for the one-time code in `setup-code.txt` in the server's data folder.

## Still to do

| Part | Now | Needed |
|---|---|---|
| Mobile number check | Not checked | An SMS service |
| Forgotten password | An admin resets it | An SMS service |
| 24 example homes | Shown until turned off in Settings | Real posts |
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
- `lib/anim.dart` skyline, door, house and building animations
- `lib/screens/` every page
- `test/` rules, the full sign-up and posting flow, and every page in three phone sizes: `flutter test`

On Windows keep the project in a short folder path, or the build tools fail.

Photos: Unsplash License and Wikimedia Commons, credited in the app under Account, Photo credits. Font: Hanken Grotesk, SIL Open Font License.
