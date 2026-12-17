# Cheetah Savings & Payments App

Cheetah is BOCTRUST's Flutter mobile app for savings, transfers, bill payments
and account management. It uses Riverpod for state, Dio for HTTP, and two
backends: the **User Service** (auth, profile, KYC, notifications) and the
**Core Service** (bank accounts, savings, transfers, bills, limits). A route
registry and a capability map decide which screens and actions a build can
offer.

This README is the only guide in the repository. Plans, specs, runbooks and
tests are kept out of git on purpose (see [Repository rules](#repository-rules)).

## At a glance

| Area | Source of truth |
| --- | --- |
| Startup and app root | [`lib/main.dart`](lib/main.dart), [`lib/app/bootstrap_provider.dart`](lib/app/bootstrap_provider.dart) |
| Route paths | [`lib/app/app_router.dart`](lib/app/app_router.dart) (`AppRoutes`) |
| Route registry and access | [`lib/module/app_flow/route_definitions.dart`](lib/module/app_flow/route_definitions.dart) (`appRouteDefinitions`) |
| Feature gates | [`lib/app/feature_capability.dart`](lib/app/feature_capability.dart) (`capabilityRequirements`) |
| User and Core endpoints | [`lib/app/api_endpoints.dart`](lib/app/api_endpoints.dart), [`lib/app/core_api_endpoints.dart`](lib/app/core_api_endpoints.dart) |
| Build configuration | [`lib/app/services.dart`](lib/app/services.dart), [`.env.example`](.env.example) |
| Firebase | [`firebase.json`](firebase.json), [`lib/firebase_options.dart`](lib/firebase_options.dart), [`lib/helper/firebase_bootstrap.dart`](lib/helper/firebase_bootstrap.dart) |
| Store updates and Shorebird | [`lib/app/update/`](lib/app/update), [`shorebird.yaml`](shorebird.yaml) |
| Release checks | [`tool/release_preflight.dart`](tool/release_preflight.dart) |

## Setup

1. Install Flutter **3.44.6** (Dart **3.12.2**), the version CI pins; the
   Dart SDK constraint is `^3.12.2`. Local development currently runs Flutter
   **3.50.1** (Dart 3.14.0), which reports extra deprecation infos that 3.44.6
   does not, such as the `package:flutter/material.dart` import. 3.50.1 is not
   the CI version, and changing the SDK is a separate decision. For iOS,
   install Xcode (26.6 is used locally) and a simulator. The app supports iOS
   **15.0+**.

   `pubspec.lock` was resolved on Flutter 3.50.1 and needs Flutter 3.47 or
   newer. On 3.44.6, `flutter pub get` rewrites it; do not commit that
   rewrite. Aligning the SDK is a separate decision.
2. Fetch packages and create a local environment file:

   ```sh
   flutter pub get
   cp .env.example .env.stage
   ```

3. Fill in `.env.stage` (keys below). Environment files are gitignored; never
   commit real values.
4. For Smile ID capture, have the environment's secret-delivery process place
   the Smile ID partner config at `assets/json/smile_config.json`
   (gitignored). Without it the app still builds and the document-capture
   screen shows a retry state.
5. Run on a device or simulator:

   ```sh
   flutter run --dart-define-from-file=.env.stage
   ```

Signed-in flows need a reachable User Service. An empty `CORE_BASE_URL` is
allowed, but every Core-backed capability is then unavailable. If Firebase
fails to start, the app still opens and signs in; Firebase features stay off.

### Build-time configuration

Read as Dart compile-time defines in [`lib/app/services.dart`](lib/app/services.dart).
Changing a value needs a new run or build.

| Key | Purpose |
| --- | --- |
| `ENV` | `staging` or `prod`; validated at bootstrap. |
| `BASE_URL` | HTTPS User Service root ending in `/api`; the app appends `/v1`. |
| `CORE_BASE_URL` | Optional HTTPS Core Service root ending in `/api`; the app appends `/v1`. |
| `SITE_URL` | HTTPS public site root for legal pages. |
| `SECURE_STORAGE_NAMESPACE` | Separates stored sessions per environment. Use a different value for each. |
| `DOJAH_SELFIE_WIDGET_ID` | Dojah BVN selfie/liveness widget. |
| `DOJAH_GOVERNMENT_WIDGET_ID` | Dojah government-ID widget. |
| `DOJAH_TRANSFER_WIDGET_ID` | Dojah widget for transfer liveness (identity reconfirmation). |
| `DOJAH_USE_SANDBOX_BVN` | `true` substitutes Dojah's sandbox BVN, staging only. |
| `CRASHLYTICS_ENABLED` | `true` allows Crashlytics collection (see [Crashlytics](#crashlytics)). |

Do not set `SMILE_ID_API_KEY`. That is the backend's signing secret; the
mobile SDK takes its token from `smile_config.json`.

## Architecture

```mermaid
flowchart LR
    Device[Flutter app] --> Router[Route registry + private route gate]
    Router --> State[Riverpod feature providers]
    State --> User[Dio: User Service /api/v1]
    State --> Core[Dio: Core Service /api/v1]
    User --> Auth[Auth, profile, KYC, FCM tokens]
    Core --> Banking[Accounts, savings, transfers, bills, limits]
    Device --> Secure[Namespaced secure storage]
    Device --> Prefs[SharedPreferences]
    Device --> Firebase[Firebase]
    Device --> Identity[Dojah / Smile ID capture]
    Firebase --> Messaging[Cloud Messaging]
    Firebase --> Crashlytics[Crashlytics]
    Firebase --> Remote[Remote Config]
    Device --> Shorebird[Shorebird patches]
```

- Both API clients send the User Service bearer token. A User Service `401`
  ends the local session. A Core `401` is reported as a Core error and does
  **not** sign the customer out.
- Clients use 30-second timeouts, envelope mapping, logging and error
  classification ([`lib/app/interceptors.dart`](lib/app/interceptors.dart),
  [`lib/app/api_failure_classifier.dart`](lib/app/api_failure_classifier.dart)).
- `lib/module/<feature>/` holds each feature's models, services, providers and
  screens. `lib/module/component/` holds shared UI, `lib/helper/` device
  integrations (storage, Firebase, notifications, biometrics), and
  `lib/utils/` formatting and validation.

## Firebase controls

All builds use the checked-in FlutterFire configuration for the `boctrust`
Firebase project. Staging and production share it; `ENV` and
`CRASHLYTICS_ENABLED` are build-time switches, not separate Firebase apps.

| Platform | Native configuration |
| --- | --- |
| Android | [`android/app/google-services.json`](android/app/google-services.json); Google Services and Crashlytics Gradle plugins in [`android/app/build.gradle.kts`](android/app/build.gradle.kts). |
| iOS | [`ios/Runner/GoogleService-Info.plist`](ios/Runner/GoogleService-Info.plist); the Runner project uploads Crashlytics symbols. |
| macOS | [`macos/Runner/GoogleService-Info.plist`](macos/Runner/GoogleService-Info.plist). |
| Web, Windows | Entries in `lib/firebase_options.dart` only. Linux has none. |

### Remote Config parameters

Set up in [`lib/app/firebase_remote_config_service.dart`](lib/app/firebase_remote_config_service.dart).
Fetch timeout 10 s, minimum fetch interval 1 h. Real-time updates are
activated as they arrive, so open apps react without a restart.

| Key | Type | In-app default | What it controls |
| --- | --- | --- | --- |
| `app_update_policy_v1` | JSON | `{"android":{"enabled":false},"ios":{"enabled":false}}` | Store update prompts and the required-update gate. See [Store updates](#store-updates). |
| `scan_to_pay_promo_enabled` | Boolean | `false` | Features Scan to Pay to signed-in users. Each user sees it until they have used Scan to Pay 6 times (counted per user on the device). |
| `app_security_policy_v1` | JSON | `{}` (no policy: the app stays closed) | Whole-app lockdown, the money-movement switch and each feature's status. See [Feature flags](#feature-flags). |
| `sec_restricted_*`, `sec_pilot__*` | Boolean | `false` | Per-customer restriction and pilot lists, resolved by Firebase conditions. See [Feature flags](#feature-flags). |

If Remote Config can't be reached, the last activated values apply. Updates
stay off and the promo stays hidden. The security policy is the exception: it
**fails closed**, so a phone that has never fetched a valid policy, or whose
policy is more than 12 hours old without a successful fetch, cannot open the
app.

`store_review_login_v1` is no longer read: the app always sends its own
device token at sign-in.

### Feature flags

The app gates every route, bottom-navigation tab, capability and API request
on a remote policy, so features can be switched off without a release.

- **Statuses.** Each feature in `app_security_policy_v1` is `live`, `pilot`
  (only listed customers), `off`, `unavailable` (not built for production)
  or `comingSoon`. A feature that is missing or has an unknown status is off.
  Switching off a parent (for example `transfers`) switches off everything
  under it.
- **Global switches.** `appEnabled: false` locks the whole app and signs
  customers out. `moneyMovementEnabled: false` refuses every debit (transfers,
  bills, airtime, data, savings deposits and withdrawals) while balances,
  history, transfer status and account freeze keep working.
- **Per-customer lists.** After sign-in the app sends Firebase the customer's
  user ID and SHA-256 hashes of their email and phone as custom signals.
  Firebase conditions on those signals put a customer on the global list
  (signed out), the money-movement list, or a single feature's list. Raw
  emails and phone numbers never go into Remote Config.
- **Where it is enforced.** Routes and tabs show "This isn't available right
  now", capability checks report the feature unavailable, and a request for a
  refused or unregistered operation is stopped on the phone before it is
  sent ([`lib/app/security/`](lib/app/security/)).
- **Limit.** This is enforced by the app only. It does not stop a modified
  app or direct API calls; server-side enforcement is planned.

**Before releasing a build with these gates, publish the security policy to
the `boctrust` Firebase project.** Without it the app does not open, in
staging or production. The template, the operator steps and the hash tool
(`dart run tool/restriction_identity.dart <email|phone>`) are covered in the
private security runbook.

A new route, capability or endpoint stays blocked until it is mapped in
[`security_catalog.dart`](lib/app/security/security_catalog.dart) or
[`security_operations.dart`](lib/app/security/security_operations.dart) and
its status is published.

### Cloud Messaging

- After sign-in, the app asks for notification permission, gets the FCM token
  and registers or refreshes it with the User Service.
- **Payload contract.** The app never shows server-sent text. Every
  notification displays as **"Cheetah"** / **"You have a new notification."**
  Only two `data` fields are read, each at most 128 characters:
  - `route`: an app route from the [route table](#routes). An unknown route
    opens `/notifications` and is reported to Crashlytics.
  - `id`: an optional entity id passed to that screen.
- Foreground messages are shown as local notifications. Data-only background
  messages are shown by the background handler when they carry a `route`,
  an `id` or notification content.
- Taps go through the normal navigation flow and wait for a signed-in session
  when the route is private.

Local notifications the app posts itself carry an `action` (never read from a
remote message). Handlers are registered in
[`lib/helper/notification_actions.dart`](lib/helper/notification_actions.dart):

| Action | Posted when | Tap opens |
| --- | --- | --- |
| App update | An optional store update is available (once per target version). | The store listing. Works without a session. |
| Biometric login nudge | Biometric login is off; repeats at most every 7 days. | `/account/security` |
| Savings reminder | A savings plan reminder is due. SmartSave contribution reminders default to **Morning of** for a plan the user hasn't set on this device; an Off choice is stored and kept. | The matching savings plan. |

### Crashlytics

- Collection runs only when **all** of these hold: `CRASHLYTICS_ENABLED=true`,
  a non-debug build, Android or iOS, and Firebase started. Otherwise a no-op
  reporter is used.
- Native crashes are fatal. `FlutterError.onError` and `PlatformDispatcher.onError`
  are non-fatal.
- The only custom key is `env`, which is how staging and production are told
  apart.
- API failures are classified in
  [`lib/app/api_failure_classifier.dart`](lib/app/api_failure_classifier.dart):
  - **Non-fatal:** timeouts, transport errors, Core `401`, `429`, `5xx`,
    malformed `4xx` or `2xx` envelopes, and parser rejections.
  - **Breadcrumb only:** session expiry, offline, enveloped `4xx`, and
    `success:false`.
  - **Ignored:** cancellations.
- Throttling for API, upload and parser non-fatals: 1 per group key per
  10 minutes, and at most 4 per session.
  - Group key: `backend|method|endpoint|category|code|action`.
  - Flutter, platform and routing events are not throttled.
- Navigation to an unregistered route name is one non-fatal. The name is shown
  only if it matches `^/[a-z0-9-]{1,32}$`. Route arguments, payloads, URLs and
  headers are never sent.
- Release builds are obfuscated. Upload the `--split-debug-info` symbols for
  every release and every Shorebird patch.

## Store updates

On Android and iOS release builds the app reads `app_update_policy_v1` in three
cases: at launch, on return from the background, and when Remote Config
activates a change. Web, desktop and debug builds skip this.

Policy shape (a platform entry is used only if every rule holds; anything
else means disabled):

```json
{
  "android": { "enabled": true, "targetVersion": "1.1.0", "targetBuild": 12, "force": false },
  "ios": { "enabled": true, "targetVersion": "1.1.0", "appStoreId": "1234567890", "country": "ng", "force": false }
}
```

- `enabled` must be `true`.
- `targetVersion` must be `x.y.z`.
- `force` must be a boolean when present.
- Android: `targetBuild` must be a positive integer.
- iOS: `appStoreId` must be all digits and `country` two lowercase letters.

```mermaid
flowchart LR
    Policy[Remote Config policy] --> UpToDate{Installed meets target?}
    UpToDate -->|yes| None[No update]
    UpToDate -->|no| Store{Store confirms target?}
    Store -->|no| None
    Store -->|uncertain| Keep[Keep previous decision]
    Store -->|yes, last-number bump| Optional[One local notification]
    Store -->|yes, first/middle bump or force| Required[Full-screen update gate]
```

- **Up to date:** on Android, the installed build is at least `targetBuild`;
  on iOS, the installed version is at least `targetVersion`.
- **Required** blocks every route until the user updates or the policy is
  relaxed.
- **Store checks:**
  - Android asks Play. On iOS the app calls
    `https://itunes.apple.com/lookup?id=<appStoreId>&country=<country>`.
  - The lookup is CDN-cached and can lag a release by hours.
  - Avoid a required gate on iOS during a phased release.
- **Release order:**
  1. Publish the binary.
  2. Confirm the store offers it on a real device.
  3. Publish the policy.
- **Rollback:** publish `enabled: false`, or `force: false` to lift a forced
  gate.

### Shorebird patches

`shorebird.yaml` registers the app with `auto_update: false`, so the app runs
its own check (launch and foreground return) and shows one status banner on
Android and iOS release builds:

- **Downloading update…** while a patch downloads.
- **Close and reopen Cheetah to finish updating**, with Dismiss.
- **Update couldn't download**, with Retry.

Patches go to the `stable` track and never satisfy a required store update.

```sh
shorebird release android --flutter-version=3.44.6 --dart-define-from-file=.env.prod -- --obfuscate --split-debug-info=build/symbols/android
shorebird release ios --flutter-version=3.44.6 --dart-define-from-file=.env.prod -- --obfuscate --split-debug-info=build/symbols/ios
shorebird patch android --release-version=<ver> --track=stable --dart-define-from-file=.env.prod -- --obfuscate --split-debug-info=build/symbols/android
shorebird patch ios --release-version=<ver> --track=stable --dart-define-from-file=.env.prod -- --obfuscate --split-debug-info=build/symbols/ios
```

## Release

Versions follow `pubspec.yaml` (`x.y.z+build`). Every store release raises the
build number. iOS compares only `x.y.z`, so each App Store release needs a new
version. Run the preflight before and after building:

```sh
dart run tool/release_preflight.dart --env .env.prod --staging .env.stage
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols/android --dart-define-from-file=.env.prod
flutter build ipa --release --obfuscate --split-debug-info=build/symbols/ios --dart-define-from-file=.env.prod
dart run tool/release_preflight.dart --artifact build/app/outputs/bundle/release/app-release.aab
dart run tool/release_preflight.dart --artifact build/ios/ipa/<name>.ipa
```

The preflight prints key names and pass or fail, never values. It fails on:

- `ENV` other than `prod`.
- Non-HTTPS or staging hosts.
- A blank `CORE_BASE_URL`, unless `--allow-no-core` is passed.
- A staging storage namespace or staging Dojah widget IDs.
- `DOJAH_USE_SANDBOX_BVN=true`.
- `CRASHLYTICS_ENABLED` other than `false`. Pass `--crashlytics-approved` to
  require `true` instead.
- Unknown keys.
- A `shorebird.yaml` without `auto_update: false`.

With `--artifact` it also scans the built binary for staging hosts and the
staging storage namespace. Android signing reads `android/key.properties`,
which is local and gitignored.

## Routes

Routes are **client navigation paths**, not API endpoints. Public routes need
no session. Every other route needs a restored session and a created PIN;
first-PIN setup needs a session but no PIN. "Unavailable" routes open a
placeholder screen.

```mermaid
flowchart TD
    Boot["/bootstrap"] -->|valid session| Pin{First PIN created?}
    Boot -->|no session, first launch| Onb["/onboarding"]
    Boot -->|no session, returning| Login["/login"]
    Onb --> Pin
    Login -->|new device| NewDev["/login/new-device-otp"] --> Pin
    Login --> Pin
    Pin -->|no| Create["/onboarding/create-pin"] --> Home
    Pin -->|yes| Home["/home"]
    Home --> Tabs["/savings · /send · /payments · /account"]
```

| Area | Route | Opens |
| --- | --- | --- |
| **Entry** (public) | `/bootstrap` | Session restore and splash |
| | `/onboarding` | Onboarding carousel and sign-up |
| | `/onboarding/verification-method` | Choose OTP channel |
| | `/onboarding/otp` | Sign-up OTP |
| | `/onboarding/create-password` | Create password |
| | `/onboarding/create-pin` | First PIN (needs session) |
| | `/login`, `/login/biometric` | Sign in (password or biometrics) |
| | `/login/password-reset` | Password reset |
| | `/login/new-device-otp` | New-device OTP |
| **Tabs** | `/home`, `/savings`, `/send`, `/payments`, `/account` | Bottom-navigation sections |
| **Savings** | `/savings/flex` | Flex savings |
| | `/savings/flex/top-up` | Add money |
| | `/savings/flex/statement`, `/savings/account` | Account detail and history |
| | `/savings/target`, `/savings/target/create` | SmartSave product and creation |
| | `/savings/lock`, `/savings/lock/create` | Fixed deposit product and creation |
| | `/savings/group`, `/savings/group/create` | Padi product and creation |
| | `/savings/plan` | Savings plan detail (fund, withdraw, delete) |
| | `/savings/interest-history` | Interest history |
| | `/savings/flex/withdraw`, `/savings/flex/settings`, `/savings/new`, `/savings/target/sort`, `/savings/lock/details`, `/savings/lock/add-money`, `/savings/group/contribute`, `/savings/group/invite`, `/savings/group/members` | Unavailable |
| **Funding** | `/wallet/add-money`, `/wallet/bank-transfer` | Funding account details |
| | `/wallet/card` | Unavailable |
| **Send** | `/send/own-account` | Move between own accounts |
| | `/send/beneficiary` | BOCTRUST (intrabank) transfer |
| | `/send/other-bank` | Interbank transfer |
| | `/send/scan-to-pay` | On-device OCR of an account number |
| **Transactions** | `/transactions`, `/transactions/detail` | History and detail |
| | `/transaction/authorize`, `/transaction/receipt` | Unavailable (legacy entry points). Transfer checks run inside the send flow; receipts open from transaction detail as a shareable PDF. |
| **Payments** | `/payments/airtime`, `/payments/data` | Airtime and data |
| | `/payments/billers/electricity`, `/payments/billers/cable` | Electricity and cable TV |
| | `/payments/billers/more`, `/payments/billers/search`, `/payments/billers/category`, `/payments/bill-pay` | Biller browsing and payment |
| | `/payments/billers/water`, `/payments/billers/internet`, `/payments/billers/education` | Coming soon |
| | `/payment/webview` | Unavailable (hosted checkout) |
| **Account** | `/account/profile`, `/account/preferences`, `/account/theme` | Profile, preferences, theme |
| | `/account/preferences/notifications`, `/account/preferences/accessibility` | Device-only preferences |
| | `/account/tier`, `/account/tier/bvn`, `/account/tier/nin` | KYC tiers and identity (BVN/NIN) |
| | `/account/tier/government-id`, `/account/tier/address`, `/account/tier/next-of-kin` | Government ID, utility bill, next of kin |
| | `/account/limits` | View and change transaction limits |
| | `/account/beneficiaries`, `/account/linked-banks` | Beneficiaries and withdrawal banks |
| | `/account/security`, `/account/security/freeze` | Security centre (password, PIN, biometrics) and account freeze |
| | `/account/statement` | Account statement |
| | `/account/delete` | Account deletion (capability currently unavailable) |
| | `/account/loans`, `/account/loans/notify-me`, `/account/cards`, `/account/cards/notify-me` | Coming soon |
| **Public info** | `/account/legal/privacy`, `/account/legal/terms` | Legal pages |
| | `/account/support`, `/account/support/chat`, `/account/support/call`, `/account/support/email` | Support contacts (in-app chat unavailable) |
| | `/account/social/facebook`, `/account/social/x`, `/account/social/linkedin` | Unavailable (no official handles yet) |
| **Other** | `/notifications` | Notification inbox |

Back on Home with nothing beneath asks for a second Back within 3 seconds
before closing the app.

## Feature availability

[`featureAvailabilityProvider`](lib/app/feature_capability.dart) makes a
capability available only when **every** endpoint it needs is listed in
`capabilityRequirements`, its backend is configured (`CORE_BASE_URL` for Core),
and it is not staging-only or coming soon. A capability missing from the map
is unavailable. A ready capability is also refused when the security policy
refuses its permission (see [Feature flags](#feature-flags)). No capability is currently staging-only.

| State | Capabilities |
| --- | --- |
| **Live** (Core) | Flex view, savings catalogue, SmartSave and fixed-deposit creation, savings plans (view, deposit, withdraw, delete), flex interest, account history and activity, statements, freeze, transaction limits (view and edit), beneficiaries, BOCTRUST and interbank transfers, scan to pay, airtime, data, bills |
| **Live** (User) | Linked banks (view and manage), KYC identity, government ID, utility bill, password and PIN controls |
| **Device only** | Notification and accessibility preferences, biometric login, biometric transfer approval |
| **Unavailable** | Flex top-up, flex withdraw, flex statement, auto-save, Padi create and join, plan edit, device sessions, account deletion, change mobile, wallet and card funding, and the legacy generic transfer and receipt screens |
| **Coming soon** | Loans, cards |

## Key flows

### Sign-in and session

- `/bootstrap` restores the namespaced session. First launch goes to
  onboarding and a returning user to `/login`. Signing in on a new device
  goes through `/login/new-device-otp`.
- A first PIN is required before any private route opens.
- **Inactivity:** after 2 minutes idle a warning shows; after 3 minutes the
  app signs out. A clock that moves backward by more than 5 s counts as
  expired.
- Biometric login keeps the saved credential in secure storage and releases
  it only after the device biometric prompt succeeds. When it is off, a nudge notification repeats at most
  weekly.
- **Logout and expiry** open Login once. Whoever ends the session sends the
  user there; gated screens on the stack do not redirect again.
- After sign-in, no private screen opens until the security policy has been
  fetched for that customer. See [Feature flags](#feature-flags).

### Home

Home loads the balance first. Every other section loads after it, follows its
capability, hides quietly when its data fails, and masks amounts while the
balance is hidden.

- **Balance card:** navy card with the tier pill, funding account number and
  bank, and a 30-day money in and out. The in/out figure appears only when
  the whole 30-day window was read exactly (up to 10 pages of 100 rows, with
  the total and rows unchanged between pages); otherwise it is left out.
- **Quick actions,** then a **promo strip** of up to three cards: tier upgrade
  (when a higher tier exists), the Flex interest rate, and Scan to Pay.
- **Savings card:** Flex, SmartSave and fixed-deposit progress from Core.
- **Send to:** saved beneficiaries; a tap opens the transfer prefilled.
- **Recent transactions** with an icon and title for each kind of row.
- **Existing-customer prompt:** see below.

### Existing-customer linking (Core)

Core holds a new user's BocFlex opening when their verified BVN already banks
with BOCTRUST. `GET /me/bank-accounts` then returns `existingCustomer.action`
(`confirm_accounts`, `verify_otp` or `visit_branch`), and Home opens a link
sheet for it, on the Home tab only.

| Step | Call | Results |
| --- | --- | --- |
| Find the record | `POST /me/existing-customer/lookup` | `confirm_accounts`, `visit_branch`, `unmatched`, `already_onboarded`, `new_customer` |
| "Are these your accounts?" | `POST /me/existing-customer/confirm` | `linked`, `otp_required`, `visit_branch` |
| Enter the code | `POST /me/existing-customer/otp/verify` | `linked`, `visit_branch` |
| Resend the code | `POST /me/existing-customer/otp/resend` | `otp_required`, `visit_branch` |

- The app sends no BVN, phone or account number; Core reads them server-side.
  Existing accounts appear masked (`•••• 1234`); the only full number shown is
  the new BocFlex number on the linked screen.
- `confirm` and `otp/verify` are sent once per tap, never automatically. The
  code lives only in the input and the request body.
- A timeout, `5xx` or unknown status never counts as `new_customer`. The app
  re-reads `GET /me/bank-accounts` instead and follows a reloaded action at
  most once.
- Copy never says which check failed. A branch referral also shows the
  support phone and email.
- Signing out clears the flow.

### Account page

- A navy **identity card** (shared background with Home's balance card)
  shows name, contact, tier pill, the funding account number with copy, and
  **Share details**, which shares only account name, bank and number. Tapping
  the card opens My profile.
- The tier row reads "Upgrade to Tier N" when a higher tier exists.
- **Contact support** is one row with Call and Email. Privacy and Terms links
  sit in the footer, above the version label.

### Transfers (Core)

```mermaid
flowchart LR
    Init[POST .../initiate] --> Checks{requiredChecks}
    Checks --> PIN[POST .../pin/verify]
    PIN -->|otp required| OTP[POST .../otp/verify]
    PIN -->|liveness required| Live[Dojah identity reconfirmation]
    OTP --> Final[POST .../finalize]
    Live --> Final
    PIN -->|no more checks| Final
    Final --> Outcome{Outcome}
    Outcome -->|unknown| Requery[Status / requery]
```

- **Initiate.** Initiate records a pending transfer. It returns a `reference`
  (12 hex characters), `requiredChecks` (always `pin`, optionally `otp` and
  `liveness`) and `expiresAt`. No money moves until finalize.
- **Checks.** The PIN goes to `{reference}/pin/verify` and the OTP to
  `{reference}/otp/verify`. A wrong value returns `401`.
  - Biometric transfer approval can supply the saved PIN after a biometric
    prompt.
  - Liveness uses `DOJAH_TRANSFER_WIDGET_ID`, and the verified identity must
    be bound to the same reference.
- **Finalize.** Finalize has no body and is sent once.
  - An expired initiation is rejected.
  - On a liveness transfer, a `403` means the identity was not confirmed.
    Otherwise it means the account is restricted.
  - Accepted or unknown outcomes refresh balances and history.
  - Unknown outcomes are resolved with the status and requery endpoints.
- **Limits.** Transaction-limit changes follow the same
  initiate → PIN → OTP → finalize pattern under `/me/transaction-limits`.

### KYC

- **Provider choice.** The backend's initiation response picks the provider
  (`dojah` or Smile ID). The app passes only the backend reference and the
  widget ID, never the BVN or document number. Completion is checked against
  backend status, not the SDK's return value.
- **Dojah on each platform.** Dojah runs natively on Android. On iOS it opens
  the hosted flow (`https://identity.dojah.io/?widget_id=…`) in a WebView.
- **Government-ID documents.** Two reads drive the list:
  - `GET /users/me/kyc/government-id/document-types` returns the document
    catalogue. If it fails or comes back empty, Retry is shown.
  - `GET /users/me/kyc/provider-config` filters it by provider.
  - A staging build accepts only `sandbox` and a prod build only `live`.
  - The document number is sent only when the row has
    `requiresDocumentNumber: true`.
  - Smile supports only `voter_id`.

### Account freeze

- **Freeze.** Freezing from `/account/security/freeze` blocks money movement.
- **Unfreeze.** Unfreezing needs an OTP. A restricted transfer reply refreshes
  accounts so Home shows the frozen state.

## Platform notes

- **iOS** uses Swift Package Manager only; there is no Podfile.
  - Do not reintroduce CocoaPods or register the Dojah plugin for iOS. CI
    fails if either returns.
  - Open `ios/Runner.xcworkspace` with the Runner scheme after one
    `flutter run`, so Xcode inherits the generated settings.
  - Don't commit `ios/Flutter/ephemeral`, `Generated.xcconfig` or generated
    registrants.
  - The display name is **Cheetah by BocTrust**, in the Finance category.
    iPhone is portrait only. iPad lists all four orientations, which App Store
    validation requires for multitasking.
- **Dojah plugin.** [`packages/dojah_kyc_sdk_flutter`](packages/dojah_kyc_sdk_flutter)
  is a local, Android-only plugin.
- **Physical devices.** Native KYC capture (Dojah, Smile ID) needs one; it
  can't run on a simulator.

## Logging

API traffic is logged on the device only (logcat or os_log); nothing ships
logs off the device.

- **Staging and debug builds** log request and response payloads unredacted,
  for controlled test devices only.
- **Production release builds** (`ENV=prod` + release mode) log metadata only:
  method, URL, status, duration, error type and request ID. Bodies, headers,
  queries and messages are dropped.
- **Signed upload URLs** are logged as their host only, in every environment.
- **Always redacted, in every environment:** `auth_token`, `partner_id`, the
  Smile config and callback URL, `accountNumber`, `identityNumber`,
  `documentNumber`, and raw SDK results (`_alwaysRedactedKeyParts` in
  [`lib/app/interceptors.dart`](lib/app/interceptors.dart)).

## CI

[`.github/workflows/flutter-quality.yml`](.github/workflows/flutter-quality.yml)
runs on pull requests and pushes to `main`:

- **analyze:** `dart format --output=none --set-exit-if-changed lib` and
  `flutter analyze --no-pub`.
- **ios-build:** a simulator Debug build and an unsigned Release build, then
  checks that CocoaPods and native iOS Dojah have not come back.

CI pins Flutter **3.44.6**. Local runs on 3.50.1 can show more analyzer infos
than CI does; they are not a CI failure. To check locally before a pull
request:

```sh
flutter pub get
flutter analyze --no-pub
dart format --output=none --set-exit-if-changed lib
flutter test --no-pub
```

On 3.50.1, `flutter analyze --no-pub` passes when it reports no errors or
warnings; the `package:flutter/material.dart` deprecation infos are expected.
Or run `flutter analyze --no-pub --no-fatal-infos` locally.

On 3.50.1, the format check flags
`lib/module/core_banking/screens/interbank_transfer_screen.dart`, because the
newer formatter lays out one expression differently. Do not reformat it; CI's
3.44.6 format result is the one that counts.

Tests are local-only (see Repository rules), so CI does not run them.

## Repository rules

Only code and the files needed to build and ship the app are tracked.
`.gitignore` keeps everything else out:

- **Docs:** every `*.md` except this `README.md`, plus `docs/`, `plan/`,
  `plans/`, `specs/`, `design/` and `agent_assets/`.
- **Tests:** `test/`, `integration_test/`, `test_driver/` and `*_test.dart`.
- **Worktrees:** `.worktrees/`, `worktrees/`, `.claude/` and `.codex/`.
- **Secrets:** `.env*` (except `.env.example`), `smile_config.json`, and
  `android/key.properties` (via `android/.gitignore`).

```text
lib/
├── app/          bootstrap, routing, API clients, theme, capabilities, updates
├── helper/       secure storage, Firebase, notifications, biometrics
├── module/       feature slices and shared UI components
├── utils/        validation and formatting
└── main.dart     process startup
packages/dojah_kyc_sdk_flutter/   local Android Dojah plugin
assets/           fonts, images, SVGs, runtime JSON (smile_config.json injected)
tool/             release preflight, icon and branding generators
.github/workflows/ CI
```
