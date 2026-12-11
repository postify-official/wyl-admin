# Passenger app: honour "blocked" customers

The admin panel blocks a customer by writing `blocked: true` (plus
`blockedReason`) on `passengers/{uid}`. Your passenger app does not read that
field yet, so add these three small changes. Paths are from your `passenger`
project (the one with `PassengerGate`).

## 1. `lib/data/models/passenger_profile.dart`

Add two fields to `PassengerProfile`:

```dart
const PassengerProfile({
  // ...existing parameters...
  this.blocked = false,
  this.blockedReason = '',
});

final bool blocked;
final String blockedReason;
```

and in `PassengerProfile.fromMap(...)` pass them to the constructor:

```dart
blocked: map['blocked'] == true,
blockedReason: map['blockedReason'] as String? ?? '',
```

(If your `fromMap` has a `copyWith`, add the two fields there too.)

## 2. `lib/features/home/screens/passenger_gate.dart`

Right after `if (profile == null) { ... }` and before `return HomeShell(...)`:

```dart
if (profile.blocked) {
  return _Message(
    icon: Icons.block_rounded,
    title: 'Account blocked'.tr,
    body: profile.blockedReason.isEmpty
        ? 'Your account cannot request rides. Contact support.'.tr
        : profile.blockedReason,
  );
}
```

`_Message` already shows a Sign-out button, so the customer is never stuck.

## 3. Server side (important)

A blocked customer who still has the old app open could call your ride-request
Cloud Function. In the function that creates a ride, reject when the profile
is blocked:

```ts
const profile = await db.doc(`passengers/${uid}`).get();
if (profile.get("blocked") === true) {
  throw new HttpsError("permission-denied", "Account blocked");
}
```

If rides are created straight from the app (no function), add to your `rides`
create rule:

```
&& !(get(/databases/$(database)/documents/passengers/$(request.auth.uid)).data.get('blocked', false))
```

## Optional: nicer per-document feedback in the driver app

The panel stores each document's review in `driver_applications/{uid}.documentReviews.<key>`
as `{status: approved|rejected, reason, reviewedAt, reviewedBy, reviewedByName}`.
The driver app does not need this to work (the panel can send the driver back to
setup with a written reason via "Request changes"), but you can read it to show
which file was rejected and why next to each upload slot.
