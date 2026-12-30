# Spec Delta

## Purpose

Writes a finished label to a Waveshare 2.7" black/white (Rev2.2) NFC-powered e-paper module from an iPhone and tells the user reliably whether it worked.

## ADDED Requirements

### Requirement: Start a write
The app SHALL start an NFC write when the user asks for one, and SHALL tell the user where to hold the iPhone and to keep it still. The label written SHALL be the one previewed when the write was started.

#### Scenario: Start writing
- **WHEN** the label is valid and the user taps the write button
- **THEN** the iPhone's NFC prompt appears with instructions for holding the phone against the module

#### Scenario: User cancels
- **WHEN** the user dismisses the NFC prompt before a module is found
- **THEN** the app returns to the label without showing an error

### Requirement: Support the Rev2.2 module
The app SHALL write to the Rev2.2 version of the 2.7" black/white module.

#### Scenario: Rev2.2 module
- **WHEN** a Rev2.2 2.7" module is held to the iPhone during a write
- **THEN** the label appears on the module

### Requirement: Reject other tags
The app SHALL NOT send write commands to a tag it doesn't recognize as a supported Waveshare module.

#### Scenario: Unrelated NFC tag
- **WHEN** an unrelated NFC card or tag is held to the iPhone during a write
- **THEN** the app says the tag isn't a supported module and leaves the tag unchanged

#### Scenario: Original-generation module
- **WHEN** a Waveshare module of the original generation is held to the iPhone during a write
- **THEN** the app says that this older version isn't supported and leaves the module unchanged

#### Scenario: Several tags at once
- **WHEN** more than one tag is detected
- **THEN** the app asks the user to present only one and keeps looking

### Requirement: Progress feedback
The app SHALL show progress while the image is sent and SHALL show that the screen is refreshing after the image has been sent. Reported progress SHALL never go backward within a write.

#### Scenario: Writing in progress
- **WHEN** the image is being sent
- **THEN** the NFC prompt shows an increasing percentage

#### Scenario: Screen refreshing
- **WHEN** the image has been sent and the screen is redrawing
- **THEN** the NFC prompt tells the user to keep holding the iPhone in place

### Requirement: Confirmed success
The app SHALL report success only after the module reports that its screen refresh has finished.

#### Scenario: Refresh confirmed
- **WHEN** the module reports that the refresh has finished
- **THEN** the app reports success

#### Scenario: Refresh never confirmed
- **WHEN** the image was sent but the module never reports that the refresh finished
- **THEN** the app reports that the write couldn't be confirmed and offers a retry

### Requirement: Failure and retry
When a write fails, the app SHALL end the NFC prompt, explain the problem in plain language, keep the label, and let the user retry. Every write SHALL succeed or fail by itself, before iOS ends the NFC session.

#### Scenario: Contact lost
- **WHEN** the iPhone moves away from the module during a write
- **THEN** the app says contact was lost and offers a retry with the same label

#### Scenario: Retry after failure
- **WHEN** the user retries after a failed write
- **THEN** the complete label is sent again from the beginning

### Requirement: Devices without NFC
On a device that can't read NFC tags, the app SHALL still allow labels to be created and previewed, and SHALL explain why writing is unavailable.

#### Scenario: No NFC support
- **WHEN** the app runs on a device without NFC tag reading
- **THEN** the write button is disabled and the reason is shown

### Requirement: Failure details
After a failed write, the app SHALL let the user view and copy technical details: the detected tag type, the step that failed and the module's last reply. The details SHALL NOT include the image data.

#### Scenario: Copy details
- **WHEN** a write fails and the user opens its details
- **THEN** the failed step and last reply are shown and can be copied
