# FamilyRx native — v1.2.0 Mac development preview

A shared SwiftUI client for the existing self-hosted FamilyRx server. Native source is part of the same repository; Docker images and the web application are independent. No second server, database, or cloud account is required.

## Build and run

Open `FamilyRx.xcodeproj` in Xcode and select the shared **FamilyRx** scheme with My Mac or an iPhone simulator. The deployment targets are macOS 14 and iOS 17. The preview does not configure an Apple Developer team or distribution provisioning. iPhone installation and device testing are deferred by the owner; keep the existing shared iOS source.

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

Enter the **private HTTPS origin** of your own FamilyRx server (for example, its Tailscale Serve URL, without a path), then use an existing FamilyRx login. The server's `FAMILYRX_ORIGIN` must match the address used. The app does not expose your server or change its configuration. Use fictional profiles during preview testing. Do not enable public Funnel. The last successfully authenticated HTTPS origin is saved locally and filled in at subsequent sign-ins.

### Optional Mac device sign-in

On the first successful username/password sign-in, select **Remember this login with Touch ID or Mac password**. Subsequent sign-ins can use the protected sign-in button for that same HTTPS origin; macOS controls the authentication prompt and the app still submits a normal server login. This is not a local bypass of server authentication or a persistent session. Sign out ends the server session and clears clinical state but intentionally retains the opt-in saved login. Choose **Forget saved sign-in** on the login screen to remove the Keychain entry. To change the saved account, sign in manually with the new credentials and select the checkbox again. One protected login is supported. A password change, unavailable Secure Enclave, lost Keychain entry, or denied authentication may require normal sign-in. The option is Mac-only; no iPhone signing or biometric changes are part of this version.

## Implemented preview

- HTTPS connectivity check, session login/logout, current account and authorized profile selection.
- Shared native views: iPhone tabs and Mac sidebar/list/detail; dark-first FamilyRx palette, light/system settings, native capsule icon.
- View and create/edit supported profile sections; medication grouping (active, temporarily held, discontinued, unknown), current version, dose/strength/instructions, catalog suggestions and manual entry. Saves use server-validated, complete versioned records and handle stale-version conflicts.
- Current-profile search, emergency reference view, catalog availability, refresh; no medical records stored persistently on the device.
- Read/write versus read-only controls based on profile grants; actual enforcement remains on the server.

## Security model and limitations

The networking client accepts an HTTPS origin only, rejects redirects, honors normal certificate validation and uses an ephemeral URLSession. The server's opaque Secure, HttpOnly session cookie stays in memory. POST requests match the existing Origin and X-FamilyRx-Request contract. No password, session token, patient data, clinical payload, or private endpoint is bundled in the source. Server address, appearance, and the optional saved-login origin are ordinary local preferences. Credentials are not persisted by default. Opt-in Mac credential storage uses a Secure Enclave P-256 key with a system user-presence constraint, an ephemeral P-256 key agreement, HKDF-SHA256 and AES-GCM authenticated encryption bound to the exact HTTPS origin. Only the encrypted credential envelope and device-bound key representation are written to the Mac login Keychain; no plaintext credential, iCloud synchronization, or server-side token change. This design avoids requiring the paid-program data-protection Keychain access-group entitlement for ad-hoc Mac builds. It fails closed if device authentication/storage fails; a fresh authentication context is used per unlock. The original server permissions and normal TLS validation remain in force. Sign out invalidates the local session and attempts server logout; if offline, the server session expires on its own. On iPhone, inactive scenes conceal medical content behind the FamilyRx brand. The Mac target includes app sandbox and outgoing network entitlements. Neither this preview nor the existing server is claimed HIPAA compliant.

The native editor round-trips every server-declared field. Edits carry the original ID and version, and conflicts preserve the draft instead of silently overwriting. A failed/unconfirmed save requires reviewing server records before retrying; a committed write is never automatically retried. A held medication retains recorded instructions labeled as the pre-hold regimen. Hidden web sections and allergy status remain hidden. Do not infer dosage or schedule from catalog data.

The native client is a development preview, not a released medical product. Full historical version browsing, structured reconciliation, attachments, backend-wide search, PDF/CSV exports, backup/catalog administration, iPhone biometric reauthentication, and private app distribution are future work or require backend support and owner approval. The emergency screen is a live, user-maintained reference, not a certified medical record; it does not export data.

## Medication route (v1.2.0)

- A native menu replaces the route text-field-only control, with standard choices, an optional empty value, and custom route text.
- A selected RxNorm product or individual strength/form can supply optional route metadata from the updated server. Older servers omit this field; manual selection remains available. Grouped medication names and unsupported/ambiguous products do not autofill.
- An automatic route follows the selection and is cleared if its product is invalidated; a recorded/manual route is preserved and can be replaced explicitly with the catalog suggestion. Dose and frequency are not inferred. Existing saved records are not changed until the user explicitly saves an edit.

## Verification

### v1.2.0 Mac (2026-12-24)

- Xcode 27.3 macOS ARM64 Debug build passed; version 1.2.0, build 3. All six Swift Core tests passed, including missing route metadata, catalog selection invalidation and manual route preservation. An isolated Mac editor fixture visibly showed the Route menu changing from Not recorded to Oral after selecting a synthetic catalog tablet; the prescribed dose stayed blank.
- Three offline Python regression tests passed against synthetic RxNorm/FTS data; authenticated synthetic API test passed route metadata, authorization, custom route round-trip, preservation of manual dose, and stale version rejection.
- Web TypeScript/Vite production build passed. Existing browser smoke test expectations updated for route autofill and manual override. No Docker container or production data was accessed locally; the updated server image must be installed before native route autofill can use its new metadata.

### v1.1.0 Mac (2026-12-24)

- Fixed the vertically compressed Mac record list and split detail panes. Verified in an isolated synthetic profile build: full-height list, grouped records, selecting a row, and no-match search state confined to the list pane.
- Mac ARM64 Debug build succeeded; bundle marketing version 1.1.0, build 2. The rebuilt login screen launched with the saved server origin and the opt-in device sign-in control visible.
- All five existing Swift Core tests passed again. Separately, a temporary app with its own bundle identifier successfully created a Secure Enclave key, saved an encrypted fictional credential in Keychain, and deleted the test item. Actual biometric unlock, password fallback and re-login to the private server require the owner to complete the system authentication prompt and validate privately. No real credential or record was accessed during these tests.
- No iPhone device build, Docker image, server deployment, or release tag was made for this update. The native version is independent of the web/container version.

### Prior development preview

- Shared Swift package: five unit tests passed (HTTPS origin validation, full-record edits/field preservation, legacy data, hidden sections and header/error contract).
- Independently audited existing backend commit `b3bfd7b` with 46 synthetic HTTP contract checks (authorization, session expiry/revocation, medication creation/editing/version conflicts, and local fixture catalogs). No real patient data was used.
- Xcode 27.3: ARM64 macOS Debug and generic iPhone simulator Debug builds succeeded. The Mac application was launched and its native login screen observed. The current automation shell cannot use the simulator runtime service; actual on-device/native sign-in, cross-device writes, accessibility review and signing/distribution need further testing.
- Compiler-plugin sandbox nesting failed in the restricted build executor; local builds used `OTHER_SWIFT_FLAGS=-Xfrontend -disable-sandbox` to permit Apple's compiler macros inside the outer managed sandbox. This is a local build-only override; the project and CI keep ordinary settings, and Mac app sandbox entitlements remain active.

The production LXC and backend/web source were not modified.

### Mac v1.3.0 — record actions
The Mac detail header stays visible while the record scrolls; Edit and Delete sit together. Right-click a record (or its detail header) for New, Edit and Delete; right-click empty list space for New. Search results offer the same actions. Delete requires explicit confirmation naming the record and profile, read/write access, the matching record version and a server advertising `supports_entry_deletion`. Older servers do not show Delete. The server hides the removed entry without erasing its version history; use Edit → status to record a medication as discontinued instead. There is no restore UI in this release. No iPhone deployment or web UI redesign is included.
