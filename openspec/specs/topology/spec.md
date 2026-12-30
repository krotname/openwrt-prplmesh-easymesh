# Report wired topology Specification

## Purpose

Define how the OpenWrt package must report wired topology.

## Requirements

### Requirement: Report wired topology

The package SHALL report wired topology.

#### Scenario: Query a standalone controller
- **WHEN** A valid topology query reaches a standalone wired controller
- **THEN** it SHALL reply with its local interface and Ethernet media type
