# FamilyRx

**v1.4.0** opens a profile overview with medications, allergies, precautions, conditions and emergency contacts. Use the sidebar to open any medical section, or choose Sections on a phone. Add medications and conditions directly from the overview. Existing entries can be reopened and edited by administrators and assigned writers. Readers can view their authorized entries. All 14 section editors support manual entry. Test with fictional information.

**Local suggestions.** On first start the LXC downloads NLM prescribable RxNorm terms, the CMS FY2027 ICD-10-CM diagnosis descriptions, and FDA package NDC data. Medication and condition name fields search the corresponding local database after two characters. Select a suggestion to store its name and identifier. NDC lookup is available in the medication form. Product strength/form may be part of the selected product name; enter the prescribed dose and instructions yourself.

**Settings → Reference catalogs** shows download state and installed counts and lets an administrator retry or refresh. Imported catalogs persist in the data volume and can be searched without network access. A failed refresh preserves the installed copy. Refreshing catalogs never changes a saved entry.

This release provides profile data entry. The specification also describes future capabilities, including structured medication reconciliation, shared directory administration, attachments, summary exports, encrypted backups and optional TOTP.

Stable releases publish both a version tag and `latest`. With `latest` in Compose, run `docker compose pull && docker compose up -d` to install a new release.

## Native iPhone and Mac app

The [native SwiftUI development preview](native/README.md) is maintained in this same repository under `native/`. Open `native/FamilyRx.xcodeproj` for Mac or iPhone development. Native builds and Docker releases are independent; the app requires a privately accessible HTTPS FamilyRx server and existing login. The preview is not yet a signed production release; test with fictional records.

## Quick start on the LXC

Use an amd64 Linux LXC with Docker and Compose installed. Run the following inside the LXC:

```sh
mkdir -p /opt/familyrx
cd /opt/familyrx
```

Save this file as `docker-compose.yml`:

```yaml
services:
  familyrx:
    image: ghcr.io/sweenlab/familyrx:latest
    restart: unless-stopped
    ports:
      - "8080:8080"
    volumes:
      - familyrx-data:/data
    security_opt:
      - no-new-privileges:true
    cap_drop:
      - ALL

volumes:
  familyrx-data:
```

Pull the public image, start FamilyRx and read the setup key:

```sh
docker compose pull && docker compose up -d
docker compose logs familyrx
```

Open `http://<your-LXC-hostname>:8080` in your browser. Copy the value after **FamilyRx setup key:** from the logs into the web setup form. Choose an administrator username and password, then sign in. If you restart before completing setup, use the latest key. After the administrator exists, setup closes and subsequent starts do not print another key.

The named volume keeps profiles across container replacements. If upgrading an existing installation, keep its existing volume or bind mount at `/data`. Port 8080 listens on all LXC interfaces. Use a private test network and fictional profiles for this release.

## Link a login to a profile

After upgrading, sign in with your existing administrator login. Under **My profile**, select your existing family profile and choose **Link to my login**. If you need a new profile, use **Settings → Family profiles → Add a profile** first. Subsequent sign-ins open the linked profile directly.

In **Settings → Logins**, expand a login to change its linked profile, or choose **Add a login** to create one. For a standard user, explicitly grant read-only or read/write access to the linked profile. Other profiles default to no access. Administrators can access all profiles. A login can also have no linked profile.

## Reading order

| File | Development question |
|---|---|
| [PROJECT.md](PROJECT.md) | What can the family record and retrieve? |
| [DESIGN.md](DESIGN.md) | How should the identity, profile views and summaries appear? |
| [SECURITY.md](SECURITY.md) | Who may perform each action, and how is data recovered? |
| [DATABASE.md](DATABASE.md) | Which records belong together and what must survive changes? |
| [CATALOGS.md](CATALOGS.md) | How does local reference lookup work? |
| [ARCHITECTURE.md](ARCHITECTURE.md) | How do the UI, API and storage fit in one container? |
| [ROADMAP.md](ROADMAP.md) | How will a future implementation be accepted? |
| [AGENTS.md](AGENTS.md) | What constraints govern Codex work? |
| [LICENSE](LICENSE) | What license was selected for the application? |

## Specification baseline

The owner-supplied *FamilyRx — Architecture and Development Handoff* through December 12, 2026 is authoritative. Numbered sections in these files retain the handoff’s numbering for traceability. The [selected logo reference](assets/FamilyRx-brand-reference.png) accompanies the design requirements.

Approved product, access, branding and architecture decisions govern implementation. Physical tables, constraints, routes and operational mechanisms are proposals. The review dispositions at the end of DATABASE.md resolve specific integrity issues for migration design. ROADMAP.md identifies owner decisions and tests still due. The MIT notice retains placeholders for the actual year and holder.

The approved provider/pharmacy edit permissions and held-medication summary rules are specified in [PROJECT.md](PROJECT.md). Their acceptance tests are in [ROADMAP.md](ROADMAP.md).
