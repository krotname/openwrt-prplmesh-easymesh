# Start only selected roles Specification

## Purpose

Define how the OpenWrt package must start only selected roles.

## Requirements

### Requirement: Start only selected roles

The package SHALL start only selected roles.

#### Scenario: Controller with no AP sockets
- **WHEN** Enabled controller mode with no hostapd sockets
- **THEN** transport and controller SHALL start without an agent
