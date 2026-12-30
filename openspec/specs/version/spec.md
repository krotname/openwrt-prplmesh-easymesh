# Keep package revisions consistent Specification

## Purpose

Define how the OpenWrt package must keep package revisions consistent.

## Requirements

### Requirement: Keep package revisions consistent

The package SHALL keep package revisions consistent.

#### Scenario: Run legacy verification on current output
- **WHEN** The compatibility command verifies a current MediaTek package
- **THEN** it SHALL use the current full verifier for that revision
