# FamilyRx development specification

FamilyRx is a self-hosted family medical reference. Each person has a medical profile. A caregiver can use one login to maintain some profiles and consult others. An authorized reader can bring a printed summary to an appointment.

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

Approved product, access, branding and architecture decisions govern implementation. Physical tables, constraints, routes and operational mechanisms are proposals. The review dispositions at the end of DATABASE.md resolve specific integrity issues for migration design. ROADMAP.md identifies owner decisions and tests still due. No repository or release is authorized by this specification. The MIT notice retains placeholders for the actual year and holder.

The approved provider/pharmacy edit permissions and held-medication summary rules are specified in [PROJECT.md](PROJECT.md). Their acceptance tests are in [ROADMAP.md](ROADMAP.md).
