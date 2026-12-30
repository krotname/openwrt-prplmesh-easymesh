# Compile offline Specification

## Purpose

Define how the OpenWrt package must compile offline.

## Requirements

### Requirement: Compile offline

The package SHALL compile offline.

#### Scenario: Enforce build isolation
- **WHEN** The compile stage runs under the wrapper
- **THEN** it SHALL have a private network and no access to the user home
