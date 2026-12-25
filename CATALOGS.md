# FamilyRx reference catalogs

## 7. Local medical reference catalogs — Approved behavior, proposed implementation

Routine autocomplete runs locally, no transmission of patient records or search queries to external APIs. Support manual entry for medications, conditions, allergens, routes and other missing terms. Medication name search should recognize generic and brand names, approximate spelling, dose forms, strengths and identifiers; condition autocomplete should return human labels and ICD-10-CM codes without implying a diagnosis. Product selections supply terminology only, never personalized dosing/treatment. FDA NDC data is for reference, not label or barcode scanning. Use official sources and check current release formats, rights and redistribution terms before shipping. No API credentials or acceptance of license terms on behalf of owner without approval.

| Catalog | Source and proposed local storage |
|---|---|
| RxNorm | NLM RxNorm Current Prescribable Content (public-domain subset where available); official release files from https://www.nlm.nih.gov/research/umls/rxnorm/ . Prefer appropriate redistributable subset; do not silently import restricted proprietary full-source data. `rxnorm.db`. |
| ICD-10-CM | Official U.S. ICD-10-CM release files from CDC/NCHS (https://www.cdc.gov/nchs/icd/icd-10-cm/) or appropriate official CMS publication; `icd10cm.db`. Use ICD-10-CM, not WHO ICD-10 or ICD-10-PCS. |
| FDA NDC | Official FDA NDC Directory (https://www.fda.gov/drugs/drug-approvals-and-databases/national-drug-code-directory); `ndc.db` (proposed separate file). FDA NDC listing is not a proof of approval or safety; distinguish listed package/product identifiers and actual RxNorm mappings. |
| Local terminology | Deterministic seed data and administrator-maintained custom terms, versioned in the main DB `local_terms`. No external dependency. |

Official URLs are starting points, not pinned download endpoints; verify the current official release URLs, licensing, schema and checksum availability at implementation time. No external fetch is performed by this handoff.

### 7.1 Proposed reference schemas

**RxNorm:** `release_meta(release_id PK, published_at, imported_at, checksum, source)`, `concepts(rxcui PK, term_type, preferred_name, normalized_name, active_flag)`, `concept_names(id INTEGER PK, rxcui FK, name, normalized_name, term_type, is_preferred)`, `concept_relationships(source_rxcui, target_rxcui, relationship_type, PK(...))`, `product_attributes(rxcui PK FK, generic_display, brand_display, strength_text, dose_form, ... )`, `product_ingredients(product_rxcui, ingredient_rxcui, strength_text, ordinal, PK(...))` where supported by official content. Store actual source relationships and identifiers; no invented ingredient/brand associations. A normalized FTS5 index over names/aliases and joined product descriptors. Optional approximate spelling using bounded fuzzy candidate ranking after prefix/FTS search; avoid unbounded scans. Prioritize exact/normalized matches, then prefixes, then approximate; present drug/product distinction and let users choose strength/form explicitly.

**ICD-10-CM:** `release_meta`, `codes(code PK, short_description, long_description, normalized_description, parent_code nullable, billable_flag nullable, active_flag, effective_release)`, `code_aliases` if official or reviewed source supplies them, FTS5 for descriptions/codes. Support punctuation-insensitive search for ICD codes; distinguish category/group labels from selectable entries and do not force coding. Catalog update never overwrites existing diagnosis snapshot.

**NDC:** `release_meta`, `products(product_ndc PK, proprietary_name, nonproprietary_name, dosage_form, route_text, strength_text, labeler, marketing_status_dates, product_type, ...)`, `packages(package_ndc PK, product_ndc FK, package_description, ...)`, `ndc_rxnorm_mappings(package_or_product_identifier, rxcui, source, release, PK(...))` only where a reliable mapping exists. Preserve identifier formatting and leading zeroes as text. Do not guess NDC conversions or equivalence; distinguish original 10-digit segmented NDC from other representations if support is verified. No scanner integration. Local FTS on drug/product names and identifiers.

**Local terms:** namespaces with stable codes, labels and aliases; include common PO/oral, IM/intramuscular, IV/intravenous, SUBQ/subcutaneous, SL/sublingual, buccal, intradermal, intranasal, inhalation, topical, transdermal, rectal, vaginal, ophthalmic, otic, feeding-tube routes and manual other. Include dosage units and common frequencies plus free-text schedule; abbreviations displayed with full labels. Avoid ambiguous abbreviations in the actual clinical summary; do not convert unsupported or ambiguous values automatically.

### 7.2 Catalog update lifecycle

- Admin UI shows installed release, date, record count and status, check/update controls, optional automatic updates, safe progress and last error. Admin controls update scheduling and network use. Allow deployment with no catalogs installed and clear manual-entry fallback rather than blocking access to saved medical records.
- Fetch only configured trusted official sources over HTTPS. Limit file sizes, extraction paths and resource use; verify supplied checksums/signatures when available and record import checksum. Do not pretend a self-computed hash proves publisher authenticity.
- Parse into staging DB on local storage; validate record counts, schema, sample search results, FKs, FTS integrity and source version. Do not update patient tables during catalog import. If malformed/failed, preserve existing active catalog and report safe error. Activate validated catalog atomically using a reviewed file/version pointer mechanism that handles open SQLite connections and concurrent requests; retain previous version for rollback. No partially installed catalog exposed to users.
- Patient records store selection snapshots (source/version/ID/text) and optional manual overrides. New catalog availability does not change any saved medication/condition/allergy; if an old identifier becomes obsolete, show its recorded name and optionally a non-destructive mapping suggestion requiring confirmation. Do not silently change a patient's regimen.
- Schedule work using durable maintenance state in one app container; restrict concurrent import/backup/restore as needed. Avoid resource spikes on the target LXC; report progress from actual job state. Measure catalog file sizes, memory and latency. Verify catalog download/redistribution terms before publishing images or bundled releases. No scan dependencies.

## Medication suggestion deduplication

RxNorm suggestions group identical displayed names across different catalog codes. Leading `NDA` approval identifiers are hidden and ignored for duplicate comparison when the remaining medication description is identical. Distinct strength, formulation, release mechanism, brand, and inhaler actuation count remain separate. The chosen suggestion keeps one catalog code; this is a selection aid, not a substitution recommendation. Catalog source records are not altered.

## Plain-language condition suggestions

Condition search presents short condition names without visible ICD-10-CM codes or detailed episode/severity descriptions. Common searches for bipolar, ADHD, tachycardia, and PTSD use the familiar labels specified by the owner; bipolar has I and II choices. Other searches derive concise names from the installed local ICD-10-CM catalog, then deduplicate visible labels. These suggestions save as user-facing text with no inferred diagnostic code. Manual entry remains available.

## Product route suggestions

The local RxNorm search response includes an optional `route` string on an explicitly route-bearing product or individual grouped strength/form option. The existing two-column local FTS catalog still contains the complete source product name; the route is derived at lookup time using the explicit normalized dose form (see NLM [RxNorm naming](https://www.nlm.nih.gov/research/umls/rxnorm/overview.html) and [dose-form definitions](https://www.nlm.nih.gov/research/umls/rxnorm/docs/appendix2.html)). No catalog refresh, schema migration, or external search request is required. The grouped medication name itself never supplies a route. A generic tablet, ingredient, ambiguous solution, unspecified injection or other unrecognized form does not supply a route. NDC and ICD-10-CM lookups are unchanged.

Both editors fill an empty route after an explicit product selection. Selecting a different product or manually changing its name, strength or form invalidates a previous automatic route, but existing or manually entered routes are preserved; if the new catalog route differs, an explicit action can accept it. Route selection remains optional and supports existing/custom text. The user confirms the recorded route against the actual prescription; catalog metadata never determines the prescribed dose, schedule or clinical regimen. No previously saved record is changed automatically.
