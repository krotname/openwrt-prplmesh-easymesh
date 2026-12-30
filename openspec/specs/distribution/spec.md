# Protect existing output Specification

## Purpose

Define how the OpenWrt package must protect existing output.

## Requirements

### Requirement: Protect existing output

The package SHALL protect existing output.

#### Scenario: Existing collection destination
- **WHEN** The requested output directory already exists
- **THEN** the collector SHALL fail and preserve existing contents
