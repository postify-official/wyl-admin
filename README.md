# WYL Admin

Operations console for the WYL passenger app and the WYL driver app. One Flutter
project for **Android, iOS and web** that talks to the **same Firebase project and
the same Firestore database (`framriding`)** as your two apps. No payment provider
is used; the panel never touches Stripe.

| Area | What you can do |
|------|-----------------|
| **Login** | Email + password. Access needs a document `admins/{uid}`. An auth guard protects every page, deep links survive the login. |
| **Dashboard** | Rides today, completed, revenue, platform commission, drivers online, accounts waiting for review, one chart (rides or revenue, 7 days) and a "needs attention" list. |
| **Rides** | List with period, status, category, payment, low-rating filters and search. Detail with route map, timeline, fare breakdown, rating, read-only chat. **Cancel** and **reassign**. |
| **Drivers** | Three tabs: *Drivers*, *Fleet owners*, *Fleet vehicles* (see "Review workflow" below). |
| **Customers** | List, search (name, phone, email, id), block / unblock with reason, ride history and spend. |
| **Fare settings** | Base fare, per-km, per-minute, minimum and booking fee per category, **commission**, surge, time-of-day multipliers, cancellation fees. Live price preview, change summary before publishing. |
| **Live map** | Online drivers (free / on trip, heading) and running trips with their route, real time. Free OpenStreetMap tiles, no API key. |
| **Activity log** | Every admin action (who, what, when) written atomically with the action itself. |

## Review workflow

Everything that needs a human decision goes through the same pattern: look at the
files, decide per document, then decide the account.

**Documents** (drivers, fleet owners and fleet vehicles)
* Approve / reject each file; a rejection needs a reason that the applicant can see.
* On documents that expire (licence, permit, insurance, registration, taximeter) you can enter the **expiry date**
  when approving. 30 days before it you get a warning, after it the document counts as *expired* and blocks approval.
* If the applicant uploads a new file after a review, the document shows **Re-uploaded** and needs a new decision.
* "Approve all" accepts every pending file at once.

**Driver account**: *Approve* (with the ride categories the driver may serve), *Reject*, *Request changes*
(sends the driver back to setup with your message, they fix it and submit again), *Block / Unblock*,
*Re-open review* (puts an active, rejected or blocked account back in the queue).

**Driver's own vehicle** (independent drivers): separate decision *Approve / Request changes / Reject* with reason.
Request changes also sends the driver back to setup. Approving the account warns while the car is not approved
and refuses while it is rejected.

**Fleet owner**: documents, *Approve / Reject / Block / Unblock / Re-open*, plus the list of their vehicles and drivers.

**Fleet vehicle**: documents and photos, then *Approve*, *Reject*, *Block / Unblock*, *Re-open review*.
The **Fleet vehicles** tab is the queue across all fleets (filters: under review, approved, rejected, blocked, documents expiring).

The sidebar badge counts everything waiting for a decision (drivers + fleet owners + vehicles).

## 1. Set up (about 15 minutes)

Requires Flutter 3.22 or newer. Use your own bundle id if `com.wyl.admin` is taken.

```bash
cd wyl_admin
flutter create --platforms=android,ios,web --org com.wyl --project-name wyl_admin .
del test\widget_test.dart   # PowerShell: Remove-Item test\widget_test.dart   (macOS/Linux: rm test/widget_test.dart)
flutter pub get

dart pub global activate flutterfire_cli
flutterfire configure --platforms=android,ios,web --android-package-name=com.wyl.admin --ios-bundle-id=com.wyl.admin
```

`flutterfire configure` must use the **same Firebase project** as your apps. It overwrites `lib/firebase_options.dart`
and adds `google-services.json` (Android) and `GoogleService-Info.plist` (iOS). The Firestore database id `framriding`
is set in `lib/core/config/app_config.dart` (override with `--dart-define=FIRESTORE_DB=...`).

### Android
1. In `android/app/build.gradle(.kts)` set `minSdk = 23` (Firebase needs 23, Flutter's default is 21).
2. Add to `android/app/src/main/AndroidManifest.xml`, inside `<manifest>` (release builds have no internet without it):
   `<uses-permission android:name="android.permission.INTERNET"/>`
3. Run on a device: `flutter run`. Build an APK to install directly (no Play Store needed):
   `flutter build apk --release` → `build/app/outputs/flutter-apk/app-release.apk`.

### iOS (needs a Mac with Xcode)
1. In `ios/Podfile` set `platform :ios, '13.0'` (or higher).
2. `cd ios && pod install && cd ..`, then open `ios/Runner.xcworkspace`, choose your Team under *Signing & Capabilities*.
3. `flutter run` on a device or simulator. For other people's phones use TestFlight or an ad-hoc build.

### Web
`flutter run -d chrome`, and for hosting `flutter build web --release` then upload `build/web`
(Firebase Hosting works well: `firebase init hosting`, public dir `build/web`, single-page app = yes).
Add your hosting domain under **Authentication → Settings → Authorized domains**.

### Firebase console (once)
1. **Authentication → Sign-in method**: enable *Email/Password*.
2. **Authentication → Users → Add user**: create the admin's email and password and copy the **UID**.
3. **Firestore (framriding) → Data**: collection `admins`, document id = that **UID**, fields `name` (string), `email` (string).
   (`disabled: true` locks an admin out without deleting the user.)
4. **Rules**: merge the blocks from `firestore.rules` into your existing rules and publish to the `framriding` database.
   Keep `rules_version = '2';` at the top (needed for the fleet-vehicle collection-group rule).

No composite index is needed: every query filters or sorts on one field only (the vehicle queue reads the
`vehicles` collection group without filters and filters in the app).

## 2. Make your apps honour the admin's decisions

* **Blocked customers**: see `passenger_app_patch.md` (3 small changes). Until then blocking only records the flag.
* **Drivers**: `rejected`, `suspended` and `onboarding` are already handled by your driver app and the reason is shown.
* **Vehicle review of independent drivers** is stored in `driver_applications/{uid}.vehicleReview`; the driver app is
  told through *Request changes* (status `onboarding` + message). To also show per-document reasons next to each upload
  slot, read `documentReviews.<key>` in the driver app.
* **Fleet vehicles**: the panel writes `status` (`pending | approved | rejected | suspended`) and `statusReason` on
  `fleets/{id}/vehicles/{vid}`. Show `statusReason` in the fleet app where a rejected or blocked car is listed.
* **Fares**: the passenger app already reads `config/pricing`; saved values apply to the next quote.

## 3. How it maps to your data

Collections read: `rides`, `ride_chats/*/messages`, `driver_applications`, `fleets` (+ `members`, `vehicles`),
`passengers`, `driver_locations`, `config/pricing`.

Fields the panel writes (all other fields are untouched, and `firestore.rules` enforces that list):

| Document | Fields |
|----------|--------|
| `driver_applications/{uid}` | `status`, `statusReason`, `documentReviews.<doc>` *(new)*, `vehicleReview` *(new)*, `approvedCategories`, `reviewedAt/By`, `approvedAt` |
| `fleets/{uid}` | `status`, `reason`, `documentReviews.<doc>` *(new)*, `reviewedAt/By`, `approvedAt` |
| `fleets/{uid}/vehicles/{id}` | `status`, `statusReason` *(new)*, `documentReviews.<doc>` *(new)*, `reviewedAt/By`, `approvedAt` |
| `passengers/{uid}` | `blocked`, `blockedReason`, `blockedAt/By`, `unblockedAt` *(new)* |
| `config/pricing` | tariffs, commission, multipliers, fees (`merge: true`) |
| `rides/{id}` | cancel: `status`, `cancelledBy: 'system'`, `cancelledByAdmin`, `cancelReason`; reassign: driver fields, `status: accepted` |
| `driver_trips/{uid}`, `ride_offers`, `driver_locations` | kept consistent when a ride is cancelled / reassigned or a driver is blocked |
| `admin_audit/{id}` *(new)* | the activity log |

## 4. Things to know

* **Cancel / reassign write the same documents your Cloud Functions write** (`rides`, `driver_trips`, `driver_locations.busy`,
  `ride_offers`). I could not see your functions' source, so test on a staging ride first. If you prefer server authority,
  swap `RideRepository.cancelRide` / `reassignRide` for callable functions; nothing else depends on them.
* **Fleet vehicle papers**: I assumed the fleet app stores them in `documents.<key>` like drivers' papers
  (`vehicleInsurance`, `vehicleRegistration`, `taximeter` are expected). A paper that is not uploaded only warns, it does not block approval.
* **Card payments**: cancelling does not refund or release an authorised card payment (no payment code in this panel).
* **Search** loads up to 2,000 customers / 1,500 drivers / 1,000 vehicles and filters in the app. For a larger base use Algolia or Typesense.
* **Time zone**: dates and "today" use Norwegian time (`AppConfig.useOsloTime`), matching your driver app's daily stats.
* **Map tiles** are public OpenStreetMap / CARTO tiles: fine for an internal tool, not for heavy public traffic.
* The panel adapts to phones: the sidebar becomes a menu, tables become compact rows, the live map stacks map and list.

## Project layout

```
lib/
  core/        config, theme (light + dark), router + auth guard, time/format utils
  data/        models (mirror your Firestore shapes) and repositories (all writes are atomic, with audit)
  features/    auth, shell, dashboard, rides, drivers (+ vehicles), customers, fare, live_map, activity
  shared/      panel, tables, KPI strip, dialogs, fields, map parts
firestore.rules          rules to merge into yours
passenger_app_patch.md   changes for the passenger app
test/                    unit tests (fare maths, Oslo time, polyline, expiry, helpers)
```
#   w y l - a d m i n  
 