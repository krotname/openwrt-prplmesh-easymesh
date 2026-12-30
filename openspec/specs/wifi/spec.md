# Use stock Wi-Fi components Specification

## Purpose

Define how the OpenWrt package must use stock wi-fi components.

## Requirements

### Requirement: Use stock Wi-Fi components

The package SHALL use stock wi-fi components.

#### Scenario: Inspect the runtime payload
- **WHEN** An APK is extracted for release
- **THEN** it SHALL contain no replacement Wi-Fi daemon or link with a daemon name
