# Keep package revisions consistent Specification

## Purpose

Define how the OpenWrt package must keep package revisions consistent.

## Requirements

### Requirement: Keep package revisions consistent

The package SHALL keep package revisions consistent.

#### Scenario: Run legacy verification on current output
- **WHEN** The compatibility command verifies a current MediaTek package
- **THEN** it SHALL use the current full verifier for that revision

#### Scenario: Distinguish the downstream package from upstream libraries
- **WHEN** preparing release v6.3.1 for OpenWrt 25.12.5
- **THEN** both `aarch64_generic` and `aarch64_cortex-a53` APKs SHALL identify as `prplmesh-stock` version `6.3.1-r1` and keep the upstream prplMesh `6.3.0` library suffix `.so.6.3.0` under `/usr/lib`
