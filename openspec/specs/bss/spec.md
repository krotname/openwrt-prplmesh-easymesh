# Serialize optional SSID policy Specification

## Purpose

Define how the controller must serialize optional SSID policy.

## Requirements

### Requirement: Serialize optional SSID policy

The controller SHALL serialize optional SSID policy.

#### Scenario: Mixed SSID policies
- **WHEN** A radio has unspecified, hidden and visible SSID policies
- **THEN** the controller SHALL emit only configured entries with advertisement bits zero and one
