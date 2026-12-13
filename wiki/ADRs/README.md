# Architecture Decision Records

Lightweight records of significant technical decisions made for Mather.

## Index

| ADR | Title | Status | Date |
|---|---|---|---|
| [ADR-0001](ADR-0001-record-architecture-decisions.md) | Record architecture decisions | Accepted | 2026-03-31 |
| [ADR-0002](ADR-0002-personal-distribution-not-app-store.md) | Personal distribution — not App Store | Accepted | 2026-03-31 |
| [ADR-0003](ADR-0003-release-workflow.md) | Release workflow | Accepted | 2026-04-01 |
| [ADR-0004](ADR-0004-theme-architecture.md) | Theme architecture | Accepted | 2026-04-02 |
| [ADR-0005](ADR-0005-adaptive-color-system.md) | Adaptive color system | Accepted | 2026-04-03 |
| [ADR-0006](ADR-0006-sensor-finale-stage.md) | Sensor-powered finale stage | Accepted | 2026-04-10 |
| [ADR-0007](ADR-0007-on-device-memory-card-rewriting.md) | On-device Memory card rewriting | Accepted | 2026-08-08 |
| [ADR-0008](ADR-0008-downloadable-memory-gallery-content.md) | Downloadable Memory Gallery content | Proposed | 2026-10-01 |
| [ADR-0009](https://github.com/ganesh47/mather/wiki/ADRs-ADR-0009-compare-camp-adventures) | Compare Camp adventures and local exploration passport | Accepted | 2026-10-02 |
| [ADR-0012](ADR-0012-memory-adventures.md) | Shared Memory adventures and pairing feedback | Accepted | 2026-10-02 |
| [ADR-0018](ADR-0018-world-quest-offline-geography.md) | World Quest offline geography and remote navigation | Accepted | 2026-10-18 |
| [ADR-0019](ADR-0019-xcode-cloud-pull-releases.md) | Xcode Cloud pulls releases; Actions observes | Proposed | 2026-12-13 |

---

## ADR Template

Filename: `ADR-<NNNN>-<short-title>.md`

```
# ADR-<NNNN>: <Title>

**Date**: YYYY-MM-DD
**Status**: Proposed | Accepted | Deprecated | Superseded by ADR-<NNNN>
**Deciders**: @<handle>, ...

## Context
What situation or problem forced this decision?

## Decision
What did we decide to do?

## Rationale
Why this option over alternatives? Key trade-offs accepted.

## Alternatives Considered
- **Option A**: why we didn't choose it
- **Option B**: why we didn't choose it

## Consequences
- Positive: ...
- Negative / trade-offs: ...
- Neutral: ...

## References
- Related research: [[Research/<Topic>]]
- Related spec: [[Specs/<Feature>]]
```

- [ADR-0012: Authenticate downloadable content releases](ADR-0012-authenticated-content-releases.md)
