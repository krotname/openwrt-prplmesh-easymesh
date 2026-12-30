# Start only selected roles Specification

## Purpose

Define how the OpenWrt package must start only selected roles.

## Requirements

### Requirement: Start only selected roles

The package SHALL start only selected roles.

#### Scenario: Controller with no AP sockets
- **WHEN** Enabled controller mode with no hostapd sockets
- **THEN** transport and controller SHALL start without an agent

### Requirement: Ignore a stale PID that identifies the caller

The startup cleanup routine SHALL NOT signal its own process.

#### Scenario: The OS reuses a PID after an unclean stop
- **WHEN** the PID file contains the current process ID
- **THEN** cleanup SHALL skip termination signals and the wait for process exit

#### Scenario: A previous instance still runs
- **WHEN** a different live PID matches the expected process name
- **THEN** cleanup SHALL retain the existing termination procedure
