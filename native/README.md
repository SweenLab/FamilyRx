# FamilyRx for iPhone and Mac — development preview

A shared SwiftUI client for the existing self-hosted FamilyRx server. Native source is part of the same repository; Docker images and the web application are independent. No second server, database, or cloud account is required.

## Build and run

Open `FamilyRx.xcodeproj` in Xcode and select the shared **FamilyRx** scheme with My Mac or an iPhone simulator. The deployment targets are macOS 14 and iOS 17. The preview does not configure an Apple Developer team or distribution provisioning. For a physical iPhone, the owner must select a signing team and run on the device.

For the Mac development build and launch, from this directory:

```bash
./script/build_and_run.sh
```

The script recognizes `--verify`, `--debug`, `--logs`, and `--telemetry`. It uses a project-local DerivedData directory and ad-hoc signing for Mac development; no global Xcode selection is changed. The Codex Run action points to the same script.

Run the shared, synthetic API/model tests:

```bash
swift test --package-path Core
```

## Connect

Enter the **private HTTPS origin** of your own FamilyRx server (for example, its Tailscale Serve URL, without a path), then use an existing FamilyRx login. The server's `FAMILYRX_ORIGIN` must match the address used. The app does not expose your server or change its configuration. Use fictional profiles during preview testing. Do not enable public Funnel.

## Implemented preview

- HTTPS connectivity check, session login/logout, current account and authorized profile selection.
- Shared native views: iPhone tabs and Mac sidebar/list/detail; dark-first FamilyRx palette, light/system settings, native capsule icon.
- View and create/edit supported profile sections; medication grouping (active, temporarily held, discontinued, unknown), current version, dose/strength/instructions, catalog suggestions and manual entry. Saves use server-validated, complete versioned records and handle stale-version conflicts.
- Current-profile search, emergency reference view, catalog availability, refresh; no medical records stored persistently on the device.
- Read/write versus read-only controls based on profile grants; actual enforcement remains on the server.

## Security model and limitations

The networking client accepts an HTTPS origin only, rejects redirects, honors normal certificate validation and uses an ephemeral URLSession. The server's opaque Secure, HttpOnly session cookie stays in memory. POST requests match the existing Origin and X-FamilyRx-Request contract. No password, session token, patient data, clinical payload, or private endpoint is bundled in the source. Only server address and appearance preferences persist. Sign out invalidates the local session and attempts server logout; if offline, the server session expires on its own. On iPhone, inactive scenes conceal medical content behind the FamilyRx brand. The Mac target includes app sandbox and outgoing network entitlements. Neither this preview nor the existing server is claimed HIPAA compliant.

The native editor round-trips every server-declared field. Edits carry the original ID and version, and conflicts preserve the draft instead of silently overwriting. A failed/unconfirmed save requires reviewing server records before retrying; a committed write is never automatically retried. A held medication retains recorded instructions labeled as the pre-hold regimen. Hidden web sections and allergy status remain hidden. Do not infer dosage or schedule from catalog data.

The native client is a development preview, not a released medical product. Full historical version browsing, structured reconciliation, attachments, backend-wide search, PDF/CSV exports, backup/catalog administration, biometric reauthentication, and private app distribution are future work or require backend support and owner approval. The emergency screen is a live, user-maintained reference, not a certified medical record; it does not export data.

## Verification

- Shared Swift package: five unit tests passed (HTTPS origin validation, full-record edits/field preservation, legacy data, hidden sections and header/error contract).
- Independently audited existing backend commit `b3bfd7b` with 46 synthetic HTTP contract checks (authorization, session expiry/revocation, medication creation/editing/version conflicts, and local fixture catalogs). No real patient data was used.
- Xcode 27.3: ARM64 macOS Debug and generic iPhone simulator Debug builds succeeded. The Mac application was launched and its native login screen observed. The current automation shell cannot use the simulator runtime service; actual on-device/native sign-in, cross-device writes, accessibility review and signing/distribution need further testing.
- Compiler-plugin sandbox nesting failed in the restricted build executor; local builds used `OTHER_SWIFT_FLAGS=-Xfrontend -disable-sandbox` to permit Apple's compiler macros inside the outer managed sandbox. This is a local build-only override; the project and CI keep ordinary settings, and Mac app sandbox entitlements remain active.

The production LXC and backend/web source were not modified.
