# FamilyRx design specification

![Selected FamilyRx brand reference](assets/FamilyRx-brand-reference.png)

## 2. Branding, UI and interaction — Approved

| Item | Specification |
|---|---|
| Name | FamilyRx (mixed case, not all caps or small caps) |
| License | MIT for application code; upstream catalog and dependency terms remain separate |
| Logo direction | Tilted capsule centered above wordmark; green outline and center divider, dark upper half, orange lower fill; orange `Family`, green `Rx`; stacked layout on charcoal; no horizontal layout or oversized F/R |
| Tagline | Your family’s health. Organized. |
| Default theme | Dark on first use, regardless of device system setting |
| Alternatives | Light and system theme optional; persist user's explicit preference |
| Main background | `#101418` |
| Cards/navigation | `#191F26` |
| Borders | `#2D3742` |
| Orange | `#F97316` — primary actions, selection and focus where accessible |
| Green | `#22C55E` — successful save, verification and active status |
| Primary text | `#F1F5F9` |
| Secondary text | `#94A3B8` |
| Critical alert/destructive | `#EF4444` — reserve for actual alerts and destructive actions |
| Typography/icons | Inter; Lucide outline icons |
| Style | Professional healthcare application, not a bare/janky HTML interface; restrained accents, subtle rounding and transitions, no excessive gradients, clutter or saturation |

The supplied PNG is the selected visual reference. Preserve its centered wordmark, diagonal capsule and tagline. The bottom swatches are palette references. Use the UI token values above for application surfaces. Bundle licensed Inter and Lucide assets locally. Verify keyboard navigation, screen-reader labels and contrast. Every medical status needs a text equivalent.

### 2.1 Navigation and pages

Desktop sidebar and mobile bottom navigation, with secondary screens grouped under directory/settings as necessary. Overview, family profiles, medications, conditions, allergies, providers, pharmacies, medical summaries, reference catalogs (admin), and settings. Global search and fast access to emergency view. All unauthorized navigation and records are hidden, but the backend is the actual access control.

Dashboard: profile cards, names/photos, counts of medications/conditions/allergies, status and last review; minimal useful indicators, not adherence charts. Profile: identification and critical alerts near the top; medication, condition, allergy, precaution, history, device, accessibility, provider, pharmacy, hospital, insurance, contact, directive and notes sections. Empty optional sections can be collapsed/hidden without removing the ability to add information. An empty list is not proof there are no conditions/allergies. Medication editor: responsive searchable selectors, manual fallback, complete label instructions, no default dose inferred from a product name. Emergency view: clean read-only presentation with no editing chrome; still authenticated; print/PDF/export as authorized. Administration: user/profile grants, sessions, catalogs, backups/restores, audit and settings.

## Directory edits and medication holds

Label profile actions by their effect, such as “Change preferred pharmacy.” Identify shared contact edits as administrator actions without naming other members who use the entry.

Whenever current medications are selected, show each held prescription once in a **Temporarily held** group immediately after active medications, including in emergency and reconciliation summaries. Label each entry **On hold** on screen, in print and in PDF. Show its hold date and recorded reason when available. Label retained dosing instructions **Regimen before hold**. Any recorded review or planned restart date is informational. Only an explicit status change by an authorized RW user or administrator can reactivate the prescription.

## Medication indications — approved update

Indication supports selecting multiple conditions from the current profile using labeled checkboxes. Existing recorded text remains selected, including text no longer present in Conditions. Users may deselect any or all indications. Choices never include another profile’s conditions.

Implementation: the existing indication text column stores a JSON string array for multiple selections, plain text for one, and an empty string for none. Display and editing decode arrays without splitting punctuation inside condition names. This preserves existing records without a schema migration; selections remain recorded labels rather than live condition links.

Acceptance: save and reopen two selections (including punctuation), deselect one and verify the remaining legacy-compatible selection persists, then clear all and verify none return. The release browser test exercises these cases.

## Condition editor — approved update

New conditions default to Active. Editing a condition preserves its recorded status, including blank or non-active values. Managing provider is an optional dropdown populated from the current profile’s Care providers; an existing value absent from that list remains available as previously recorded. History provider entry remains unchanged. No database migration is required.

Acceptance: verify Active on new conditions, save a managing provider and reopen to verify both fields, then save Resolved and verify editing preserves that status and provider.

## Allergies and intolerances — approved field updates

Use Allergen instead of Substance and Status instead of Allergy status. Classification and Severity no longer offer Unknown for new selections. Preserve previously recorded Unknown values on edit without making them newly selectable. Reaction offers common reaction checkboxes plus a custom reaction entry; multiple selections use the same text/JSON compatibility encoding as medication indications. Existing reaction text remains selectable. Do not infer reaction severity or status.

Acceptance: verify labels and available options, save/reopen multiple reactions including custom text with punctuation, and clear all selections. Render readable reactions in both lists and overview.

## Allergy status removal — approved update

Remove Status from allergy/intolerance add and edit forms, record details, and overview cards. Preserve existing status data in storage and when editing another field. New records have no default status. Medication and condition status controls are unchanged.

## Critical precautions removal — approved update

Remove the Critical precautions section from profile navigation and the overview. Existing stored entries remain intact; this interface change does not delete medical records or alter other sections. Acceptance: navigation has 14 buttons including Overview, overview has four panels, and neither exposes Critical precautions.

## Section names — approved update

Rename Conditions to Medical conditions and Medical and surgical history to Surgical history throughout navigation and section headings. Surgical history uses Add/Edit procedure and a Procedure name field. Existing records and storage identifiers remain intact. Medication indication guidance refers to Medical conditions.

## Accessibility and communication removal — approved update

Remove Accessibility and communication from profile navigation. Preserve existing stored entries. Navigation now has 13 buttons including Overview; the four overview panels remain.

## Provider specialty and hospital section — approved updates

Provider Specialty uses a dropdown of common specialties with an Other / custom specialty option. Preserve existing custom values when editing. Preferred hospitals is removed from profile navigation; existing stored entries are preserved. Navigation now has 12 buttons including Overview. Browser acceptance covers saving/reopening standard and custom specialties and absence of removed navigation sections.

## Emergency contact relationship — approved update

Relationship uses a dropdown of common family, friend, and caregiver relationships plus Other / enter my own. Existing custom relationships reopen in the custom text field without loss. Selection is optional. Browser acceptance covers saving and reopening both a listed relationship and custom text.

## Profile identity and navigation — approved update

Profiles have optional date of birth and blood type. Display recorded values directly below the profile name. Blood type is chosen from A+, A-, B+, B-, AB+, AB-, O+, O-. Validate the date and reject future dates. Profile creation and editing live in Settings, respecting existing read/write permissions; account and catalog administration remain admin only. The dashboard offers Switch profiles only when another profile is accessible. Remove the Other accessible profiles disclosure and the dashboard Edit profile action. Existing profile records gain empty optional columns through migration 0005.

## Liquid medication dose — approved update

For medication names or selected forms containing solution, suspension, syrup, elixir, liquid, or drops, the editor shows a free-text Prescribed volume (mL) field in place of the solid-dose count dropdown. Existing dose text remains editable. This records the prescribed amount without calculating or recommending it; oral solids retain their count options.

## Provider practice name — approved update

Care providers have an optional free-text Practice name field directly after Specialty in the editor. Existing provider records receive an empty value through migration 0006. Saves preserve it across later provider revisions. The browser acceptance check verifies field order and persistence.
