# Preserve runtime configuration Specification

## Purpose

Define how the OpenWrt package must preserve runtime configuration.

## Requirements

### Requirement: Preserve runtime configuration

The package SHALL preserve runtime configuration.

#### Scenario: Migrate runtime files
- **WHEN** A legacy file and an existing runtime configuration are both present
- **THEN** migration SHALL preserve the existing runtime configuration
