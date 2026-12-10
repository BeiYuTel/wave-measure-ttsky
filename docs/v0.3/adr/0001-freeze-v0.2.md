# ADR 0001: freeze v0.2 signoff baseline

Date: 2026-12-10

## Context

Commit `89489c8fcb2c1ae1cf9fbf249278dcb1d3971ffc` has a complete RTL, gate-level and backend evidence set. Those artifacts are revision-specific.

## Decision

- Preserve the commit as tag `course-v0.2-89489c8`.
- Perform usability work on `feature/v0.3-usability`.
- Do not modify v0.2 RTL, constraints, GDS or evidence in place.
- Treat documentation/software additions as separate from any future hardware release.

## Consequences

- The v0.2 package remains directly usable as a course-delivery artifact.
- New host tooling can be developed and tested without invalidating v0.2 signoff.
- Any future RTL change will create a new release and require a complete new evidence chain.
