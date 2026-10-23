<img src="assets/app-icon.svg" width="64" height="64" alt="">

# Workouts

A personal SwiftUI workout tracker for iPhone, built around a weekly split. Training is organized in programs of a few months, each with its own days and exercises; starting the next program copies the days so you only swap the exercises that change. Within a program, phases such as Strength, Hypertrophy and Endurance set the sets and reps for every exercise, and starting weights follow the phase: they come from the last time you did the exercise in that phase, or are estimated from your estimated 1RM. Build routines, log sets with a wheel picker, see the plates to load for barbell lifts, rest between sets with a timer, and follow your progress with estimated 1RM charts. Data is stored with SwiftData and syncs through your private iCloud account with CloudKit, so it follows you to a new phone without any server. Settings sync through iCloud key value storage. Settings also has an export and import of a JSON backup, which uses the same stable identifiers and could seed an API later.

While a workout is running, a Live Activity on the lock screen and in the Dynamic Island shows the next set and the rest countdown. Its buttons adjust the weight and reps, log the set and skip the rest without opening the app.

## Running

Open `WorkoutTracker.xcodeproj` in Xcode and run the `WorkoutTracker` scheme on a simulator or your iPhone. To run on a device, pick your personal team under Signing & Capabilities for both the `WorkoutTracker` and `WorkoutWidgetsExtension` targets.

Debug builds accept a `-demo` launch argument that fills an empty database with ten weeks of sample Push, Pull and Legs workouts, which is handy for trying the charts.

## Tests

Unit tests live in `WorkoutTrackerTests` and use Swift Testing with an in-memory store. Run them from Xcode with Cmd+U, or from the command line:

```sh
xcodebuild test -project WorkoutTracker.xcodeproj -scheme WorkoutTracker -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

## iCloud

The app uses the `iCloud.dev.junges.WorkoutTracker` CloudKit container. Builds run from Xcode talk to the CloudKit development environment, while TestFlight and App Store builds use production, which is a separate database. Before the first TestFlight build, deploy the schema to production in the [CloudKit Console](https://icloud.developer.apple.com). From then on, schema changes must be additive: new properties need a default value or must be optional, and existing ones cannot be renamed or removed.
