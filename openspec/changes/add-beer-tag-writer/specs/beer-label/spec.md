# Spec Delta

## Purpose

Lets the user describe a beer step by step, turns that description into a black/white portrait label and stores it for reuse. The label is sized exactly for the 2.7" e-paper module.

## ADDED Requirements

### Requirement: Beer details entry
The app SHALL let the user enter a beer name, an IBU value and an alcohol percentage. The name MUST be 1 to 40 characters after trimming whitespace. IBU MUST be blank or a whole number from 0 to 999. Alcohol percentage MUST be blank or a number from 0 to 99.9 with at most one decimal place, and MUST accept either a comma or a period as the decimal separator.

#### Scenario: Valid details
- **WHEN** the user enters the name "Hop Lantern", IBU "65" and alcohol "6.8"
- **THEN** the app accepts the details and allows the label to be written

#### Scenario: Comma as decimal separator
- **WHEN** the user enters alcohol "6,8"
- **THEN** the app treats it as 6.8 percent

#### Scenario: Missing name
- **WHEN** the name is empty or only whitespace
- **THEN** writing is unavailable

#### Scenario: Out-of-range value
- **WHEN** the user enters alcohol "120"
- **THEN** the app shows an error next to that field and writing is unavailable

### Requirement: Logo selection
The app SHALL let the user choose a logo or picture from the photo library or from the Files app, or create one with Image Playground where the iPhone offers it, replace it, and remove it. The logo SHALL be optional.

#### Scenario: Choose from photos
- **WHEN** the user picks a picture from the photo library
- **THEN** the picture appears in the label preview

#### Scenario: Describe a logo
- **WHEN** the user chooses to create a logo and describes it in their own words
- **THEN** Image Playground opens with that description plus instructions for a bold black and white look

#### Scenario: Create a logo with AI
- **WHEN** Apple Intelligence is available and the user creates an image in Image Playground
- **THEN** the image becomes the logo, converted to black and white like any other

#### Scenario: Apple Intelligence unavailable
- **WHEN** the iPhone doesn't offer Image Playground
- **THEN** the option to create a logo isn't shown

#### Scenario: Remove the logo
- **WHEN** the user removes the chosen logo
- **THEN** the label is shown without a logo and the text uses the freed space

#### Scenario: Unreadable file
- **WHEN** the chosen file can't be read as an image
- **THEN** the app says so and keeps the previous logo, if any

### Requirement: Portrait label at native resolution
The app SHALL generate a portrait label of exactly 176 pixels wide by 264 pixels high in which every pixel is either pure black or pure white.

#### Scenario: Output format
- **WHEN** a label is generated from any valid details and logo
- **THEN** the result is 176 × 264 pixels and contains only black and white pixels

### Requirement: Label content
The label SHALL show the logo, the beer name, the IBU value marked "IBU" and the alcohol percentage marked "ABV". A blank IBU or alcohol value and its marking SHALL be left off. No content SHALL be clipped or overlap other content.

#### Scenario: Full label
- **WHEN** name, logo, IBU and alcohol are all provided
- **THEN** the label shows all four

#### Scenario: Blank IBU
- **WHEN** IBU is blank and alcohol is "5"
- **THEN** the label shows the alcohol percentage and nothing for IBU

#### Scenario: Long name
- **WHEN** the name is 40 characters long
- **THEN** the whole name is readable on the label, wrapped or reduced in size as needed

### Requirement: Logo conversion to black and white
The app SHALL fit the whole logo inside its area without distorting it, treat transparent areas as white, and offer two conversions: one suited to photos that simulates grays with dots, and one suited to line-art logos that gives solid black and white. Text SHALL always be solid.

#### Scenario: Transparent logo
- **WHEN** the logo has a transparent background
- **THEN** the background is white on the label

#### Scenario: Switch conversion
- **WHEN** the user switches from the photo conversion to the line-art conversion
- **THEN** the preview updates with the logo in solid black and white

### Requirement: Accurate preview
The app SHALL show a preview that updates as details change and that shows, pixel for pixel, the label as it will be seen by someone looking at the mounted module.

#### Scenario: Preview matches the written label
- **WHEN** a label is written successfully
- **THEN** the module shows the same black and white pixels as the preview

### Requirement: Flip option
The app SHALL provide an option that rotates the written image by 180 degrees, without mirroring, so the label reads upright on a module mounted the other way up. The option SHALL be off by default, which suits the way the user mounts their modules. The app SHALL show whether the option is on and remember it between launches.

#### Scenario: Flip on
- **WHEN** the flip option is on and a label is written
- **THEN** the label is upside down compared with the same label written with the option off

#### Scenario: Setting remembered
- **WHEN** the user turns the flip option on and later reopens the app
- **THEN** the flip option is still on

### Requirement: Step-by-step label creation
The app SHALL guide the user through a new label in four steps: name, strength (IBU and alcohol), logo, and write. It SHALL show which step the user is on and let them go back without losing anything. Continuing SHALL be unavailable while the current step holds an invalid value. Strength and logo SHALL be skippable.

#### Scenario: Create a label
- **WHEN** the user completes the name, strength and logo steps
- **THEN** the app shows the finished label, ready to write

#### Scenario: Invalid step
- **WHEN** the strength step holds alcohol "120"
- **THEN** the app shows an error next to that field and the user can't continue

#### Scenario: Go back
- **WHEN** the user goes back from the logo step to the name step
- **THEN** all values entered so far are still there

### Requirement: Stored labels
The app SHALL store a label when its logo step is completed, whether or not it is then written, and keep it until the user deletes it. The home screen SHALL show stored labels as a stack with the most recently used in front, each with its name and strength. The front label SHALL also show when it was last written and offer to write it directly. The user SHALL be able to write a stored label again without re-entering anything, edit it, and delete it after confirming.

#### Scenario: Rewrite a stored label
- **WHEN** the user opens a stored label and starts a write
- **THEN** the same label is written again

#### Scenario: Edit a stored label
- **WHEN** the user edits a stored label and completes the steps
- **THEN** the stored label is updated and no second copy is created

#### Scenario: Abandon an edit
- **WHEN** the user closes the wizard after changing a stored label and confirms discarding the changes
- **THEN** the stored label is unchanged

#### Scenario: Delete a stored label
- **WHEN** the user deletes a stored label and confirms
- **THEN** it no longer appears in the list, including after the app is reopened

#### Scenario: Nothing stored
- **WHEN** no labels are stored
- **THEN** the home screen says so and offers to create one

### Requirement: Unfinished label kept
The app SHALL keep one unfinished new label, with its logo and step, when the user closes the wizard or the app. When the user next starts a new label, the app SHALL offer to continue it or start over.

#### Scenario: Continue after reopening
- **WHEN** the user enters a name, closes the app, reopens it and chooses to continue
- **THEN** the wizard opens at the same step with the same details

### Requirement: Liquid beer visual style
The app SHALL always use a dark appearance with golden beer filling part of the screen. The beer SHALL stay level with the ground as the iPhone is tilted slightly, slosh gently when it is moved, and settle within about two seconds. Its surface SHALL look smooth. The glass SHALL be fuller with each step of creating a label. While a label is being written, the beer level SHALL show the progress. Text SHALL stay readable both in and out of the beer. The label preview SHALL stay black on white.

#### Scenario: Tilt the iPhone
- **WHEN** the user tilts the iPhone slightly to one side
- **THEN** the beer gathers on the lower side and its surface stays level with the ground

#### Scenario: iPhone in light appearance
- **WHEN** the iPhone uses light appearance
- **THEN** the app is still dark and the label preview is black on white

#### Scenario: Write progress
- **WHEN** a label is being sent
- **THEN** the beer rises as more of the label is sent

#### Scenario: Reduce Motion
- **WHEN** the iPhone's Reduce Motion setting is on
- **THEN** the beer is flat and still, and there is no burst after a write
