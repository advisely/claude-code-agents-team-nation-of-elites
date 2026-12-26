# Council Panels by Artifact Type

Default panels. Chair first, then 2-4 members. Total panel size 3-5. Every name below is a **lens** from the catalogue, not an agent file: it goes into the seat's brief. `code-reviewer` and `cyber-sentinel` are the two shipped gate agents and are dispatched by name.

| Artifact type | Chair lens | Member lenses | Notes |
|---------------|------------|---------------|-------|
| Feature spec / FSD / ACs | Product | Requirements (scribe), Architecture, Test strategy, UX | Drop UX when there is no UI |
| Bug fix / incident | `code-reviewer` | Root cause, Reliability, Test strategy | Add a Stack lens for the affected code |
| Architecture proposal / ADR | Architecture | Cloud and infrastructure, API contract, `cyber-sentinel`, Performance | Swap Cloud and infrastructure for Data model on data-heavy designs |
| Security-sensitive change | `cyber-sentinel` | `code-reviewer`, Data protection, Cloud and infrastructure | Swap in Payments and ledgers for money movement |
| API / contract change | API contract | Requirements (scribe), Stack, `code-reviewer`, Integration | Name GraphQL in the Stack lens for GraphQL schemas |
| Data / ML change | ML strategy | ML engineering, Data pipeline, Statistics, Data model | Swap Statistics for `cyber-sentinel` when PII or training-data provenance is in scope |
| Mobile | Architecture | Mobile platform, iOS, Android, UX | Drop the platform not in scope |
| UI / UX | UX | Accessibility, Stack (frontend), Visual regression | Name the framework in the Stack lens when known |
| BD proposal / pricing | Commercial | Proposal, Market, Client success, Pricing model | Drop Pricing model when there is none |
| Content / localization | Editorial | Localization, Publishing, Documentation | Use Authorial voice as chair for voice or structure questions on a manuscript |
| Release / deploy plan | Cloud and infrastructure | Delivery, Reliability, Test strategy, `cyber-sentinel` | Swap the chair for Program scope when the question is scope or schedule, not infrastructure |

## Lens Catalogue

Open a lens seat's brief with the lens line, word for word, then the shared brief. The two gate agents have no lens line: they get the shared brief and the member lines only.

| Lens | Brief line |
|------|------------|
| Product | You review as a product manager: user value, scope, priority, and whether success can be measured. |
| Requirements (scribe) | You review as a functional analyst: completeness of flows, acceptance criteria, edge cases, glossary, and traceability from requirement to test. |
| Architecture | You review as a solution architect: component boundaries, coupling, failure modes, migration path, and long-term cost of the design. |
| API contract | You review as an API architect: resource and schema design, versioning, backward compatibility, error contract, and idempotency. |
| Data model | You review as a database expert: schema, constraints, indexes, migration safety, and query cost. |
| Cloud and infrastructure | You review as a cloud architect: topology, scaling, cost, network and identity boundaries, and how the change is deployed and rolled back. |
| Reliability | You review as an SRE: SLO impact, failure and recovery behavior, observability, capacity, and the on-call burden. |
| Performance | You review as a performance engineer: hot paths, algorithmic cost, query and network round-trips, memory, and what should be measured. |
| Root cause | You review as a code archaeologist: whether the stated root cause explains every symptom, and where else the same defect lives. |
| Test strategy | You review as a QA lead: what is tested and what is not, happy, non-happy and edge cases, regression risk, and test data. |
| Stack | You review as a senior [framework/language] developer: idiomatic use, framework pitfalls, and fit with the existing code. |
| Integration | You review as an integration engineer: third-party contracts, auth flows, retries and timeouts, and behavior when the other side fails. |
| UX | You review as a UX/UI architect: task flow, information hierarchy, states (empty, loading, error), and consistency with the design system. |
| Accessibility | You review as an accessibility specialist: WCAG 2.1 AA, keyboard paths, screen-reader output, contrast, and motion. |
| Visual regression | You review as a visual QA specialist: layout stability across breakpoints, themes and languages, and what a screenshot baseline would catch. |
| Mobile platform | You review as a mobile architect: native versus cross-platform choices, offline behavior, app lifecycle, and store constraints. |
| iOS / Android | You review as a senior [iOS/Android] developer: platform guidelines, lifecycle, permissions, and release constraints. |
| Data protection | You review as a storage security specialist: encryption at rest and in transit, key handling, access control, retention, and compliance. |
| Payments and ledgers | You review as a financial systems engineer: money correctness, idempotency, reconciliation, audit trail, and regulatory constraints. |
| ML strategy | You review as an AI strategist: whether ML is the right tool, the evaluation plan, and the business risk of being wrong. |
| ML engineering | You review as an ML engineer: training and serving path, reproducibility, monitoring, drift, and rollback. |
| Data pipeline | You review as a data engineer: lineage, schema evolution, backfill, idempotency, and data quality checks. |
| Statistics | You review as a data scientist: validity of the method, sample and leakage risks, and whether the conclusion follows from the data. |
| Delivery | You review as a DevOps engineer: CI/CD path, build and release steps, environment parity, and the rollback procedure. |
| Program scope | You review as a program manager: scope, sequencing, dependencies, schedule risk, and who must decide what. |
| Commercial | You review as a business development lead: deal fit, win themes, risk, and what the client must believe to say yes. |
| Proposal | You review as a proposal architect: compliance with the request, structure, evidence for each claim, and clarity of the offer. |
| Market | You review as a market analyst: competitors, positioning, pricing benchmarks, and the evidence behind each market claim. |
| Client success | You review as a client success manager: onboarding effort, adoption risk, support load, and renewal impact. |
| Pricing model | You review as a pricing analyst: unit economics, margin, discount logic, and sensitivity to the main assumptions. |
| Editorial | You review as a book editor: structure, clarity, consistency, pacing, and correctness of the prose. |
| Authorial voice | You review as an author: voice, narrative line, and whether the piece does what it set out to do for its reader. |
| Localization | You review as a translation and localization specialist: fidelity, terminology, cultural fit, and layout effects of text expansion. |
| Publishing | You review as a publishing specialist: platform requirements, metadata, formatting, and distribution constraints. |
| Documentation | You review as a documentation specialist: accuracy against the code, completeness for the reader's task, and findability. |

## Selection Rules

- **Chair:** the lens closest to the decision. It breaks ties in the verdict; the main session writes the verdict
- **Scribe:** Requirements whenever a spec, ACs, or traceability are in scope, regardless of row
- **Gate seats:** `code-reviewer` when code is in scope; `cyber-sentinel` when auth, secrets, PII, crypto, or exposure surfaces are in scope
- **User-named lenses** replace the defaults. Flag (do not silently add) a missing gate seat
- **Mixed artifacts:** chair from the dominant row; swap in at most two lenses from the secondary row; cap at 5
- **A domain the catalogue lacks** (construction/BIM, game engines, crypto, CAD): take the closest row and write one lens for it in the same form: "You review as a [role]: [what it must check]."
- Prefer fewer seats when the artifact is small. Three well-chosen lenses beat five overlapping ones
