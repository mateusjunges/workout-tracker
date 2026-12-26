<p align="center">
  <img src="assets/app-icon.svg" width="96" height="96" alt="Workouts app icon">
</p>

<h1 align="center">Workouts</h1>

<p align="center">
  A workout tracker for iPhone, iPad and Apple Watch, built around a weekly split.<br>
  Programs, phases and plates. No account, no tracking, no server.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-18%2B-black" alt="iOS 18 or later">
  <img src="https://img.shields.io/badge/watchOS-11%2B-black" alt="watchOS 11 or later">
  <img src="https://img.shields.io/badge/SwiftUI-SwiftData-black" alt="SwiftUI and SwiftData">
  <img src="https://img.shields.io/badge/languages-English%20%7C%20Portugu%C3%AAs-black" alt="English and Brazilian Portuguese">
</p>

![Workouts on iPhone](appstore/creative/header.png)

Workouts is for lifters who train on a weekly split and change things up on a schedule. Training is organized in programs of a few months, each with its own days and exercises. Within a program, phases such as Strength, Hypertrophy and Endurance set the sets and reps for every exercise, and the app works out the weights, the plates to load and the rest between sets. Everything is stored with SwiftData and synced through your private iCloud account, so there is nothing to sign up for and nothing leaves your Apple account.

The app is published on the App Store as Track Your Workouts.

## Screenshots

<p align="center">
  <img src="appstore/screenshots/01-train.png" width="32%" alt="Train tab with the current program and days">
  <img src="appstore/screenshots/02-workout.png" width="32%" alt="Workout in progress with sets and the rest timer">
  <img src="appstore/screenshots/03-logger.png" width="32%" alt="Logging a set with the weight and reps wheel">
</p>
<p align="center">
  <img src="appstore/screenshots/04-live.png" width="32%" alt="Live Activity on the lock screen">
  <img src="appstore/screenshots/05-progress.png" width="32%" alt="Progress charts">
  <img src="appstore/screenshots/06-program.png" width="32%" alt="Program summary">
</p>

### Apple Watch

<p align="center">
  <img src="appstore/screenshots-watch/01-set.png" width="19%" alt="Logging a set on the watch">
  <img src="appstore/screenshots-watch/02-rest.png" width="19%" alt="Rest timer on the watch">
  <img src="appstore/screenshots-watch/03-controls.png" width="19%" alt="Workout controls on the watch">
  <img src="appstore/screenshots-watch/04-exercises.png" width="19%" alt="Exercise list on the watch">
  <img src="appstore/screenshots-watch/05-start.png" width="19%" alt="Starting a workout on the watch">
</p>

### iPad

<p align="center">
  <img src="appstore/screenshots-ipad/02-workout.png" width="49%" alt="Workout in progress on iPad">
  <img src="appstore/screenshots-ipad/04-progress.png" width="49%" alt="Progress charts on iPad">
</p>

## Features

- **Programs, not just workouts.** Set up the days of your split and follow them in order. Starting the next program copies the days over, so you only swap the exercises that change.
- **Phases that set your reps.** Strength, Hypertrophy, Endurance or phases of your own set the sets and reps for every exercise, with overrides where needed. Plan the order of phases and get a nudge when it is time to switch.
- **Weights that follow the phase.** Starting weights come from the last time you did the exercise in the same phase, or are estimated from your estimated one rep max and rounded to the plates you own.
- **Fast logging.** For barbell sets, swipe the dial to [watch the plates slide on and off](docs/barbell/barbell.mp4). Tap the bar to see it end-on, or tap the weight or reps to open a wheel. Tap the check to log the set. Exercises can be paired into bisets and trisets, and a rest timer runs between sets.
- **Lock screen and Dynamic Island.** A Live Activity shows the next set and the rest countdown. Its buttons adjust the weight and reps, log the set, skip the rest and finish the workout without opening the app.
- **Apple Watch.** Log sets with the Digital Crown while a HealthKit strength training session runs on your wrist.
- **Session effort.** After a workout, rate how hard it felt on the 0 to 10 session RPE scale, with optional tags and a note. The rating times the workout's minutes is its training load, which Progress adds up per week.
- **Progress.** Charts for estimated one rep max, weight, volume and reps, colored by phase, plus a per program summary of weekly sets per muscle and how your lifts moved compared with the previous program.
- **Your data stays yours.** No account, no analytics, no ads. Data syncs through your private CloudKit database, settings through iCloud key value storage, and Settings can export and import a JSON backup.
- **Two languages.** English and Brazilian Portuguese, switchable in the app without a relaunch.

## Requirements

- Xcode 27 (the CI builds with it)
- iOS 18 or later for the iPhone and iPad app
- watchOS 11 or later for the watch app

There are no third party dependencies. Everything is SwiftUI, SwiftData, ActivityKit, App Intents and HealthKit.

## Getting started

Clone the repository, open `WorkoutTracker.xcodeproj` in Xcode and run the `WorkoutTracker` scheme on an iPhone simulator.

In the simulator, the app runs without iCloud. When a simulator build has no iCloud entitlement, or the container can not be reached, it falls back to a local store and logs `iCloud sync unavailable, using local storage only`. If Xcode asks for a development team, pick your own. An unsigned build, which has no entitlements at all, also works:

```sh
xcodebuild build -project WorkoutTracker.xcodeproj -scheme WorkoutTracker -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
```

### Running on your own device

The project is signed with the maintainer's team and uses the `iCloud.dev.junges.WorkoutTracker` container, which your account can not use. On a device the local storage fallback does not apply: CloudKit stops the process when the container is missing from the entitlements, so a device build needs a container you own. To run on a device:

1. Under Signing & Capabilities, pick your own team for the `WorkoutTracker`, `WorkoutWidgetsExtension` and `WorkoutWatch` targets.
2. Replace every `dev.junges` in the project with a reverse domain prefix you own, for example with `grep -rl dev.junges --exclude-dir=.git --exclude=README.md . | xargs sed -i '' 's/dev\.junges/com.example/g'`. Besides the bundle identifiers, the prefix appears in places that have to stay in step with them: the CloudKit container in both entitlements files and the `cloudContainerID` constants, the watch's companion app identifier in the build settings, and the watch's key value store identifier, which has to name the iPhone app's store for settings and the language to sync between them.
3. Build and run on your iPhone once. Xcode registers the app identifiers and the new CloudKit container with your account.

Please do not commit these changes in a pull request.

### Launch arguments

Debug builds accept a few launch arguments, set under Product, Scheme, Edit Scheme, Arguments:

| Argument | What it does |
| --- | --- |
| `-demo` | Fills an empty database with ten weeks of sample Push, Pull and Legs workouts, handy for the charts. |
| `-onboarding` | Shows the setup flow whatever the store holds. |
| `-skipOnboarding` | Never shows the setup flow. |
| `-initCloudKitSchema` | Creates every CloudKit record type in the development environment. See [iCloud](#icloud). |
| `-demoWorkout` | Watch only. Starts a workout in progress, together with `-demoDay <name>` and `-demoRest`. |
| `-page controls\|set\|exercises` | Watch only. Opens a page of the workout screen. |

A new install opens on a short setup: what programs, phases and weights are about, the units and plates you own, how many days you train, a starting phase and a program from a template, then the first workout. It shows only until it is finished or skipped, never to someone who had data before it existed or whose data is already in iCloud, and Settings can replay it.

## Project structure

| Folder | Contents |
| --- | --- |
| `Core` | SwiftData models and the workout logic shared by the iPhone and watch apps: program and workout builders, load estimation, the rest timer, settings. |
| `Shared` | Code and string catalogs shared with the widget extension: the theme, the Live Activity attributes, App Intents and localization. |
| `WorkoutTracker` | The iPhone and iPad app, with its views grouped by tab. |
| `WorkoutWidgets` | The Live Activity extension. |
| `WorkoutWatch` | The Apple Watch app and its HealthKit session. |
| `WorkoutTrackerTests` | Unit tests. |
| `appstore` | App Store listing, privacy policy and screenshots. |
| `docs` | Screen recordings of a few flows. |

## Tests

Unit tests live in `WorkoutTrackerTests` and use Swift Testing with an in memory store. Run them from Xcode with Cmd+U, or from the command line:

```sh
xcodebuild test -project WorkoutTracker.xcodeproj -scheme WorkoutTracker -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

## Contributing

Workouts is personal software, built mainly for my own training, and contributions are held to a high bar. Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening an issue or a pull request: it covers what is likely to be accepted, what will be closed, and what a pull request needs.

## Languages

The app is in English and Brazilian Portuguese. It follows the device's language by default, and Settings, Language can pick English or Português (Brasil) instead. The pick switches the app right away, without a relaunch: views take their strings and formatting from the `locale` environment set at the root, code outside of views looks strings up in `Bundle.app` and formats with `Locale.app`, and the tabs are rebuilt so navigation titles follow. Brazilian Portuguese is always formatted for Brazil, with comma decimals such as 82,5 kg, while English keeps the device's region.

The pick is stored in the app's own `AppleLanguages` preference, the same one iOS writes under Settings, Apps, Workouts, Language, so the two never disagree and the next launch starts in it. System controls drawn by iOS, such as alert buttons, the search field's Cancel and VoiceOver's names for system elements, switch at that next launch. The Live Activity shows its own labels in the language the app sends along with each update. The watch app follows the iPhone's pick through iCloud key value storage and uses the watch's language for system default. Widgets have no strings of their own beyond the Live Activity.

Strings live in `Shared/Localizable.xcstrings`, one catalog shared by the app, the widget extension and the watch app, with plural forms for every count. The HealthKit permission texts are in `WorkoutWatch/InfoPlist.xcstrings`. Built in exercises, phases, days and the starter program are stored with their English names, as they were seeded, so they read the same on every device, in iCloud and in backups. `Shared/BuiltInNames.xcstrings` translates them when shown, and a name the user typed is shown as typed. Editing a built in name and leaving it unchanged keeps the English one.

Command line builds do not add new strings to the catalog. After adding strings, build once and sync the catalog with the extracted strings, or build in Xcode, which does it on its own:

```sh
xcrun xcstringstool sync Shared/Localizable.xcstrings --stringsdata $(find ~/Library/Developer/Xcode/DerivedData/WorkoutTracker-*/Build/Intermediates.noindex -name '*.stringsdata' -not -path '*Tests*')
```

`LocalizationTests` fails when a string has no Brazilian Portuguese translation, when a translation drops or adds an argument, or when a built in name has no translation.

## Apple Watch

The watch app lives in `WorkoutWatch` and ships inside the iPhone app. It shares the models and the workout logic in `Core` with the iPhone app, syncs through the same iCloud container, and runs a HealthKit strength training session while a workout is in progress. Debug builds accept `-demo` for sample data, `-demoWorkout` (with `-demoDay <name>` and `-demoRest`) for a workout in progress, and `-page controls|set|exercises` to open a page, which is how the screenshots are made.

## iCloud

The app uses the `iCloud.dev.junges.WorkoutTracker` CloudKit container. Builds run from Xcode talk to the CloudKit development environment, while TestFlight and App Store builds use production, which is a separate database. Before the first TestFlight build, deploy the schema to production in the [CloudKit Console](https://icloud.developer.apple.com). The development schema only knows the record types that were synced, so first run a debug build once with the `-initCloudKitSchema` launch argument on a device signed in to iCloud; it creates every record type without touching the app's data. After a model change, run it again before deploying. From then on, schema changes must be additive: new properties need a default value or must be optional, and existing ones cannot be renamed or removed.

## Releasing

Publishing a stable GitHub release submits the app for App Review. Apple releases the update automatically after approval. Use a GitHub prerelease or run **TestFlight and App Review** manually from the Actions tab for a TestFlight-only build.

The [workflow](.github/workflows/testflight.yml) runs the tests, archives the app on the Xcode 27 runner and uploads it to TestFlight. The tag sets the version and the workflow run number sets the build number. For stable releases, the `app-review` job waits up to 55 minutes for Apple to process that exact iOS build, updates What’s New in both languages and submits it using the same App Store Connect key. This assumes an existing published app with English (U.S.) and Brazilian Portuguese listings. The workflow never runs on pull requests.

One time setup:

1. Run the app once on an iPhone from Xcode with the team selected. This registers the app, the widget extension and the iCloud container with the developer account.
2. In App Store Connect, create the app with the bundle ID `dev.junges.WorkoutTracker`. The App Store name has to be unique, so it can differ from the home screen name, Workouts.
3. In App Store Connect, under Users and Access, Integrations, App Store Connect API, create a team key with the Admin role, which automatic signing needs to create the distribution certificate and profiles. Download the `.p8` file; it can only be downloaded once.
4. Add the key to the repository secrets:

   ```sh
   gh secret set APP_STORE_CONNECT_API_KEY < AuthKey_XXXXXXXXXX.p8
   gh secret set APP_STORE_CONNECT_KEY_ID --body XXXXXXXXXX
   gh secret set APP_STORE_CONNECT_ISSUER_ID --body 00000000-0000-0000-0000-000000000000
   ```

5. In the [CloudKit Console](https://icloud.developer.apple.com), deploy the schema to production. TestFlight builds use the production database, so sync only works there after this step.

### Publishing an update

Publish a release from `main` with a numeric tag such as `v1.6.0`. Include both headings below exactly once in the GitHub release description. Use plain text, up to 4,000 characters per language. Each section ends at the next top-level or second-level heading, so GitHub’s generated changelog can follow these sections.

```markdown
## en-US
Swipe the weight dial to see which plates to add or remove on each side of the bar.

## pt-BR
Deslize o seletor de carga para ver quais anilhas colocar ou tirar de cada lado da barra.
```

To publish from the command line, save the two sections in a file and run `gh release create v1.6.0 --target main --notes-file notes.md --generate-notes` with the new tag.

If a section is missing or invalid, edit the release description and choose **Re-run failed jobs** in Actions. This reads the updated notes and reuses the uploaded build. You can also retry this way if processing times out or a previous review is still open. Wait for Apple to finish processing or resolve the other review first. A retry skips a build that is already in review.

The version lives in the project's build settings (`MARKETING_VERSION`), shared by the app and the Live Activity extension, and the workflow overrides it from the tag. The app declares that it only uses exempt encryption, so uploads skip the export compliance question.
