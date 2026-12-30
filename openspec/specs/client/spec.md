# Client capability reports Specification

## Purpose

Protect previously learned capabilities when the remote agent sends a report without an association frame.

## Requirements

### Requirement: Read only available association frames

The controller SHALL leave station data unchanged when no frame is available.

#### Scenario: Successful report with no frame
- **WHEN** an agent reports success with a zero-length association frame
- **THEN** the controller SHALL warn once and skip list access and parsing while continuing to process nonempty reports
