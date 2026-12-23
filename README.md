# Hyderabadi Rentals

Flutter app to find and post hostels, rooms, flats, houses, villas and co-living homes for rent in Hyderabad. Its look, structure and animations come from the Mokshgna customer app.

**This is a test version without a server.** Accounts and posts are kept on the phone that made them, so other people cannot see them yet.

## Install

Open Releases, download the APK on an Android phone and install it.

## What works

- Sign up or log in with a mobile number or Gmail address (the test OTP is always 0000)
- Asks for the location on opening, then shows homes within 2, 5, 10 or 25 km; or pick one of 17 areas
- Search, a map with prices, and a line of dropdown filters: place, type, rent, size, tenants, furnishing, amenities, deposit, posted and sort
- Home page with photos, rent, deposit, map, call, WhatsApp and visit request
- Post a home in 3 steps: details, up to 6 photos, location
- Posts come down after 7 days; 10 posts every 7 days
- Edit, mark as rented, delete, post again, alerts before a post ends
- Saved homes, dark mode

## Still to connect

| Part | Now | Needed |
|---|---|---|
| Posts and accounts | Kept on one phone | A server and database |
| Mobile OTP | Fixed at 0000 (`testOtp` in `lib/screens/auth.dart`) | An SMS service |
| Gmail login | Address is typed, not checked | Google sign-in |
| 24 example homes | `sampleListings` in `lib/data.dart` | Real posts |
| APK signing | Debug key | Private key for Google Play |

## Code

- `lib/data.dart` areas, categories, listings; `postDays` and `maxPosts` set the limits
- `lib/store.dart` app state and rules
- `lib/ui.dart` colours, text and shared parts
- `lib/screens/` every page
- `test/` rules, the full sign-up and posting flow, and every page in three phone sizes: `flutter test`

On Windows keep the project in a short folder path, or the build tools fail.

Photos: Unsplash License and Wikimedia Commons, credited in the app under Account, Photo credits. Font: Hanken Grotesk, SIL Open Font License.
