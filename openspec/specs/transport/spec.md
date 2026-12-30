# Recover a recreated bridge Specification

## Purpose

Define how the OpenWrt package must recover a recreated bridge.

## Requirements

### Requirement: Recover a recreated bridge

The package SHALL recover a recreated bridge.

#### Scenario: Missing link-up notification
- **WHEN** A tracked bridge has no socket and forwarding resumes after a lost up event
- **THEN** the transport SHALL perform only local probes after 1, 2, 4, 8, 16 and 32 seconds, then every 60 seconds at most, and rebind when possible
