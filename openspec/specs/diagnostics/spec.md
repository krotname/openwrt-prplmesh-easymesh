# Respect disabled management data model Specification

## Purpose

Define how the controller must respect disabled management data model.

## Requirements

### Requirement: Respect disabled management data model

The controller SHALL respect disabled management data model.

#### Scenario: Normal standalone operation
- **WHEN** The data model is disabled and connected stations are inspected
- **THEN** the controller SHALL avoid dummy Device allocation, empty operating class writes and error logs for normal station visits
