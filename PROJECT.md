# FamilyRx product specification

## 1. Product definition and release scope — Approved

FamilyRx is a self-hosted, family-oriented **medical reference system**. Its primary purpose is to make accurate, current medication lists, prescribed doses and other important medical information available to authorized family members/caregivers at a moment's notice, especially for appointments, EMS or emergency departments. It is not a medication-taking tracker, full EHR, clinical decision-support system, or prescribing system. Users update records when information changes and may reconcile/review lists to confirm their accuracy. A family profile and a login account are independent objects.

### 1.1 Core features

- Multiple family profiles with custom relationships (no assumptions about family composition), personal and demographic information, optional profile photos, and a last-reviewed indicator.
- Current, temporarily held, and discontinued prescriptions; prescription-level change history; manual entry and RxNorm autocomplete; medication photos and attachments; indication links to medical conditions; medication reconciliation; last verified date; CSV import/export.
- Medical conditions and diagnoses, including historical/resolved conditions and status; ICD-10-CM autocomplete and manual entries.
- Allergies, intolerances and adverse reactions, with type, reaction, severity and status. Explicitly distinguish unknown/unrecorded information from a verified no-known-allergies assertion.
- Critical medical precautions, significant medical/surgical history, medical devices/implants, accessibility and communication needs, emergency contacts, healthcare providers, pharmacies, preferred hospitals, insurance, advance directives/healthcare proxies, and additional notes.
- Reusable provider, pharmacy and hospital directories; local terminology lists for routes, frequencies, dosage units, reactions, specialties and related suggestions.
- Global search limited to authorized data; configurable information visibility; responsive desktop/tablet/mobile interfaces; installable PWA; dedicated emergency medical summary; print, PDF, CSV and deliberate secure sharing/export; explicit offline exports; customizable summary presets.
- Local user accounts, full administrators, per-profile RO/RW/no-access for standard users, optional TOTP 2FA, audit logs, account and session administration, backup and restore, local catalog administration.
- Local storage, local routine searches, no mandatory cloud services, no telemetry, single application container. Catalog downloads are optional network activity for installation/update, not a requirement for routine searches once installed.

### 1.2 Explicit exclusions and the latest decision about scanning

**Do not include in the first release:** prescription-label OCR, prescription barcode/NDC scanning, scanner module or `/api/v1/scan`, Tesseract, ZXing, OpenCV or other scanning dependencies. Prescription scanning was initially discussed but explicitly deferred by the owner. Do not add placeholders or unfinished scanner UI. The FDA NDC reference catalog, manual entry, RxNorm autocomplete, medication photographs, and document attachments remain in scope. NDC reference lookup is not barcode scanning.

Also excluded: dose-taken tracking, missed-dose tracking, daily medication administration records, medication reminders or notification features, adherence analytics, pill counting, refill reminders, medication inventory, appointment scheduling, daily vital signs, lab result tracking, AI medical advice/diagnosis, insurance claims, pharmacy-system integration, and cloud-account requirements. Prescription change history is not an administration history. Medication reconciliation is verification of the stored list, not verification that doses were taken.

### 1.3 Default medical summary — Approved direction

The accepted default is the 13-section summary subsequently presented in chat. The original live checkbox state was not independently retrievable; this list is the explicitly presented and subsequently approved baseline, rather than a claim to have recovered the checkbox state.

1. Patient identification
2. Current medications (active, followed by temporarily held)
3. Medical conditions
4. Allergies and intolerances
5. Critical medical precautions
6. Surgical/significant medical history
7. Healthcare providers
8. Pharmacies
9. Advance directives
10. Insurance information
11. Medical devices
12. Emergency contacts
13. Additional notes

Whenever current medications are selected, show each held prescription once in a **Temporarily held** group immediately after active medications, including in emergency and reconciliation summaries. Label each entry **On hold** on screen, in print and in PDF. Show its hold date and recorded reason when available. Label retained dosing instructions **Regimen before hold**. Any recorded review or planned restart date is informational. Only an explicit status change by an authorized RW user or administrator can reactivate the prescription.

Discontinued medications remain available in the application but are excluded from this default export. All 14 sections, including discontinued medications, remain selectable. Accessibility and preferred hospital details can be presented within the relevant selected section (proposed mapping); do not silently include information from unselected sections. Provide emergency, medication-reconciliation and comprehensive summary presets, with user-selectable content. The medication-reconciliation preset includes medication, dosage, indication, allergy and pharmacy details; the emergency preset prioritizes identification, medications, conditions, allergies, critical precautions, devices and emergency contacts. Exact preset ordering, field visibility and handling of sensitive identifiers should be reviewed as part of implementation. Never present missing information as negative findings; mark unknown, unverified or withheld as appropriate. Show generation date/time and last verification clearly. This is user-maintained reference information, not an independently verified clinical record.

### 2.2 Medication entry — Who, What, Where, When, Why, How

| Group | Information |
|---|---|
| Who | Person taking the medication and prescribing provider |
| What | Generic/brand name, formulation, strength, prescribed amount, product reference, medication photo(s) |
| Where | Pharmacy, location/contact, prescription number when known |
| When | Frequency, time(s) or time-of-day, start/end, scheduled or PRN, temporary holds as applicable |
| Why | Free-text indication and links to zero or more documented conditions; discontinuation reason if known |
| How | Administration route (PO, IM, IV, SUBQ, etc.), full route description, amount/unit per dose, special instructions |

Keep medication strength (e.g., 25 mg per tablet) distinct from amount administered (e.g., half a tablet) and prescribed active drug amount (e.g., 12.5 mg). Support non-tablets and complex instructions: inhalers, patches, liquids, injections, compounded products, combinations, tapers, alternating schedules, variable dosing and PRN. Always retain user-entered prescription/SIG text as an authoritative representation of what was recorded. Structured details are supplements, not an automatic prescribing engine. Never invent a dose, schedule, indication, pharmacy or route; suggestions of formulation/route from a product can be offered for explicit confirmation, but never silently treated as the prescribed route. Allow unknown values rather than forcing guesses. In emergency/print view, display strength, actual prescribed dose, route and frequency without confusing the two amounts.

### 8.3 PDF/print/CSV and reconciliation

PDF/print renders authorized, explicitly selected sections on backend or safe same-origin renderer with no remote requests. Use readable type, page breaks, repeated table headers, no clipped medical content, clear patient identification on pages, print-friendly contrast and generation/verification timestamps. Include complete prescribed instructions for complex regimens and clear clinical status. Do not include unauthorized attachments or unselected sensitive sections. Test long names, non-ASCII, mixed units and multi-page exports. PDF library selection is proposed and must be reviewed for footprint/security. No external document conversion service.

CSV import/export is data portability, not clinical ingestion from a pharmacy. Define documented headers and version; show dry-run errors, duplicate warnings, manual mapping and explicit confirmation. Import only into authorized selected profile, validate every record, preserve raw text and no automatic medication guesses. Use transaction/all-or-clear partial error behavior documented before implementation. Neutralize spreadsheet formula injection in exported cells (e.g. leading `=`, `+`, `-`, `@` and control characters); preserve canonical data separately so round-trip doesn't corrupt medical text. CSV does not substitute for encrypted full backup. No real patient data in fixture files. Authorized exports must be explicitly initiated; avoid automatic sensitive data downloads/cache. Print/export remains available to RO users for their assigned profiles. Exports are copies: they may become outdated and cannot be recalled after leaving FamilyRx.

## Shared providers and pharmacies — approved

Administrators edit and archive shared provider and pharmacy entries, including names, addresses and telephone numbers. Within an assigned RW profile, a caregiver may create a provider or pharmacy, link a visible entry, change the preferred pharmacy, edit profile-specific notes or remove a link. RO users may view and export authorized information. Directory suggestions, counts and edit messages must never reveal another inaccessible profile’s associations.
