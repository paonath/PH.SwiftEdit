# Spec Delta: Application diagnostics logging

## Purpose
Give SwiftEdit local, rotating, privacy-safe diagnostic log files so that failures can be analysed after they happen.

## ADDED Requirements

### Requirement: REQ-001 Governed logging dependencies
The package manifest SHALL declare `swift-log` 1.18.0 and `CocoaLumberjack` 3.10.0 with exact versions for `SwiftEditUI` only, and `SwiftEditCore` SHALL NOT import either package. [AR-002][AR-005][SEC-008]

#### Scenario: P1 Allowlisted pins accepted
- **Path**: P1
- **Trait**: positive
- **GIVEN** the manifest with both exact pins
- **WHEN** the architecture fitness tests run
- **THEN** no dependency violation is reported

#### Scenario: N1 Core import rejected
- **Path**: N1
- **Trait**: security
- **GIVEN** a `SwiftEditCore` source importing `Logging` or `CocoaLumberjack`
- **WHEN** the import scanner reads it
- **THEN** one violation is reported

### Requirement: REQ-002 Closed diagnostic port
`SwiftEditCore` SHALL expose a diagnostic port whose event names, metadata keys and metadata values are closed `Sendable` types that cannot carry a path, a file name or document text. [AR-002][AR-004][SEC-006]

#### Scenario: P1 Event with closed metadata
- **Path**: P1
- **Trait**: positive
- **GIVEN** a Markdown file URL
- **WHEN** a `document.saved` event is built for it
- **THEN** its metadata holds only the kind `markdown`

#### Scenario: N1 Sensitive names reduced
- **Path**: N1
- **Trait**: security
- **GIVEN** a dotfile URL or a URL with an unknown extension
- **WHEN** the document kind is derived
- **THEN** the result is `dotfile` or `other` and no part of the name is retained

### Requirement: REQ-003 Redacted log line
WHEN a message from a `ph.swiftedit.` logger is formatted, the log formatter SHALL emit one line with ISO 8601 timestamp, level, label, event and sorted metadata, replacing the home directory with `~`. IF the label differs, THEN it SHALL drop the message. [SEC-006]

#### Scenario: P1 Structured line
- **Path**: P1
- **Trait**: positive
- **GIVEN** a `document.saved` message with two metadata entries
- **WHEN** it is formatted
- **THEN** the line lists them in key order after the event name

#### Scenario: N1 Foreign message dropped
- **Path**: N1
- **Trait**: security
- **GIVEN** a message without a `ph.swiftedit.` swift-log label
- **WHEN** it is formatted
- **THEN** the formatter returns nothing

### Requirement: REQ-004 Rotating local log files
WHEN the app launches, the logging bootstrap SHALL write only to files in `~/Library/Logs/PH.SwiftEdit` with mode `0700`, rolling at 24 hours or 5 MiB, keeping at most 7 files and 30 MiB, at `debug` level in Debug builds and `info` in Release. [SEC-006][SEC-011]

#### Scenario: P1 Line persisted
- **Path**: P1
- **Trait**: positive
- **GIVEN** an empty temporary log directory
- **WHEN** an event is reported and flushed
- **THEN** the directory has mode `0700` and a log file holds the line

#### Scenario: N1 Debug filtered in Release configuration
- **Path**: N1
- **Trait**: negative
- **GIVEN** a configuration with minimum level `info`
- **WHEN** a `debug` event is reported
- **THEN** no line is written

### Requirement: REQ-005 Fail-safe destination
IF the log directory cannot be created or is a symbolic link, THEN the logging bootstrap SHALL skip file logging and SHALL let the app start normally. [SEC-003]

#### Scenario: P1 Existing directory reused
- **Path**: P1
- **Trait**: positive
- **GIVEN** an existing real log directory with mode `0755`
- **WHEN** the destination is prepared
- **THEN** it is accepted and set to `0700`

#### Scenario: N1 Symlinked directory refused
- **Path**: N1
- **Trait**: security
- **GIVEN** the log directory path is a symbolic link
- **WHEN** the destination is prepared
- **THEN** no file logger is created and nothing is written at the link target

### Requirement: REQ-006 Workbench events
WHEN a document is opened or saved, session recovery runs, a log tail starts or stops, or an update check ends, the workbench SHALL report one event; failures SHALL carry only the error domain and code. A tail refresh SHALL NOT report events. [SEC-006]

#### Scenario: P1 Save reported
- **Path**: P1
- **Trait**: positive
- **GIVEN** a workbench with a recording reporter and an open Markdown file
- **WHEN** the document is saved
- **THEN** exactly one `document.saved` event with kind `markdown` is recorded

#### Scenario: N1 Failed save reported without details
- **Path**: N1
- **Trait**: security
- **GIVEN** a file system fake whose write throws an error containing a path
- **WHEN** the document is saved
- **THEN** one `document.save.failed` event carries kind, error domain and code only

### Requirement: REQ-007 Show Log Files command
WHEN the user chooses `Help > Show Log Files`, the workbench SHALL open the confined log folder in Finder. IF the folder is unavailable, THEN it SHALL show the banner `Log files are unavailable.` [SEC-003][SEC-004][AR-003]

#### Scenario: P1 Folder opened
- **Path**: P1
- **Trait**: positive
- **GIVEN** an existing log folder and a desktop workspace fake
- **WHEN** the command runs
- **THEN** the fake records exactly that folder

#### Scenario: N1 Folder missing
- **Path**: N1
- **Trait**: negative
- **GIVEN** the log folder does not exist
- **WHEN** the command runs
- **THEN** the unavailable banner is shown and nothing is opened
