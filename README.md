<p align="center">
  <img src="assets/app-icon.svg" width="96" height="96" alt="Workouts app icon">
</p>

<h1 align="center">Workouts</h1>

<p align="center">
  A workout tracker for lifters who follow a weekly split.<br>
  It works out your sets, your weights and the plates to load.
</p>

<p align="center">
  <a href="https://apps.apple.com/app/id6826266700"><img src="https://tools.applemediaservices.com/api/badges/download-on-the-app-store/black/en-us" height="44" alt="Download on the App Store"></a>
</p>

<p align="center">
  iPhone, iPad and Apple Watch. Free, with no account, ads or tracking.
</p>

<p align="center">
  <img src="appstore/screenshots/01-train.png" width="24%" alt="Train tab with the current program, its phase and the days of the split">
  <img src="appstore/screenshots/02-workout.png" width="24%" alt="Workout in progress with the plates for each set and the rest timer">
  <img src="appstore/screenshots/04-live.png" width="24%" alt="Live Activity on the lock screen with buttons to log the next set">
  <img src="appstore/screenshots/05-progress.png" width="24%" alt="Chart of the estimated one rep max of an exercise, colored by phase">
</p>

I built Workouts for my own training and use it every week. It is on the App Store as [Track Your Workouts](https://apps.apple.com/app/id6826266700).

## How it works

1. **A program** covers a few months of training. It holds the days of your split, such as Push, Pull and Legs, and the exercises of each day. The next program starts as a copy, so you only swap the exercises that change.
2. **A phase** sets the sets and reps of every exercise, for example 4 × 8 for Strength. Plan the order of your phases and the app tells you when it is time to switch.
3. **Your weights** come from the last time you did the exercise in the same phase. If you have only done it in another phase, the app estimates a weight from your one rep max and rounds it to what your plates can load.

## Features

### See the plates before you load them

<img src="docs/barbell/barbell.gif" width="260" align="right" alt="Swiping the weight dial from 100 to 115 kg while plates slide on and off the bar">

Swipe the dial and the plates slide on and off the bar, using the bar and plates you own. Tap the bar to turn it and see it end-on.

Tap the check to log the set and the rest timer starts. Exercises can be paired into bisets and trisets.

### Log without opening the app

A Live Activity puts the next set and the rest countdown on the lock screen and in the Dynamic Island. Its buttons change the weight and reps, log the set, skip the rest and finish the workout.

### See what is working

Charts show estimated one rep max, weight, volume and reps for each exercise. Each program gets a summary with weekly sets per muscle and how your lifts moved since the previous one. You can also rate how hard a workout felt, and Progress adds the ratings up into a weekly training load.

### Keep your data

Workouts are stored on your device and sync through your private iCloud database, which I can not read. Settings can export and import everything as a JSON backup.

<br clear="right">

### Train from your wrist

Start a day on Apple Watch, set the weight with the Digital Crown and get a tap when the rest is over. Workouts are saved to Apple Health with your heart rate and calories.

<p align="center">
  <img src="appstore/screenshots-watch/05-start.png" width="24%" alt="Starting a day on the watch">
  <img src="appstore/screenshots-watch/01-set.png" width="24%" alt="Setting the weight of a set with the Digital Crown">
  <img src="appstore/screenshots-watch/02-rest.png" width="24%" alt="Rest timer on the watch">
  <img src="appstore/screenshots-watch/03-controls.png" width="24%" alt="Workout controls and heart rate on the watch">
</p>

### Use the whole screen

On iPad, charts and history sit next to their lists. On iPhone Duo, the workout keeps your sets on one side of the fold and the rest of the plan on the other.

<p align="center">
  <img src="appstore/screenshots-ipad/04-progress.png" width="49%" alt="Progress on iPad, with the exercise list next to a chart">
  <img src="appstore/screenshots-duo/01-workout.png" width="47%" alt="Workout on iPhone Duo, with sets on one side and exercises on the other">
</p>

The app is in English and Brazilian Portuguese, and you can switch between them in Settings.

## Build it yourself

You need Xcode 27. The app runs on iOS 18 and watchOS 11 or later and has no third party dependencies.

```sh
git clone https://github.com/mateusjunges/workout-tracker.git
cd workout-tracker
open WorkoutTracker.xcodeproj
```

Run the `WorkoutTracker` scheme on an iPhone simulator. It works without iCloud or a paid developer account. To start with sixteen weeks of sample workouts, add the `-demo` launch argument to the scheme.

Running on a real device takes a few more steps, because the project is tied to my developer team and iCloud container. They are in the [development guide](docs/development.md#running-on-your-own-device).

## Project layout

Everything is SwiftUI and SwiftData, with ActivityKit and App Intents for the Live Activity and HealthKit on the watch.

| Folder | Contents |
| --- | --- |
| [`Core`](Core) | Models and workout logic shared by the iPhone and watch apps |
| [`Shared`](Shared) | Theme, translations and Live Activity code shared with the widget extension |
| [`WorkoutTracker`](WorkoutTracker) | The iPhone and iPad app |
| [`WorkoutWatch`](WorkoutWatch) | The Apple Watch app |
| [`WorkoutWidgets`](WorkoutWidgets) | The Live Activity |
| [`WorkoutTrackerTests`](WorkoutTrackerTests) | Unit tests |
| [`appstore`](appstore) | App Store listing, privacy policy and screenshots |

## Documentation

- [Development](docs/development.md): devices, launch arguments, tests, translations and iCloud
- [Releasing](docs/releasing.md): TestFlight, App Review and the one time setup
- [Contributing](CONTRIBUTING.md): what is likely to be accepted and what is not
- [Privacy policy](appstore/privacy-policy.md) and [support](appstore/support.md)

## Contributing

Bug reports with clear steps are welcome, and so are small fixes. This is personal software, so I close pull requests that do not fit how I train. Read [CONTRIBUTING.md](CONTRIBUTING.md) before you start on one.
