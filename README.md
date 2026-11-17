<img src="assets/app-icon.svg" width="64" height="64" alt="">

# Workouts

A personal SwiftUI workout tracker for iPhone and iPad, built around a weekly split. Training is organized in programs of a few months, each with its own days and exercises; starting the next program copies the days so you only swap the exercises that change. Within a program, phases such as Strength, Hypertrophy and Endurance set the sets and reps for every exercise, and starting weights follow the phase: they come from the last time you did the exercise in that phase, or are estimated from your estimated 1RM. Build routines, log sets with a wheel picker, see the plates to load for barbell lifts, rest between sets with a timer, and follow your progress with estimated 1RM charts. After a workout you can rate how hard the whole session felt on the 0 to 10 scale sports scientists use for session RPE, with a few optional tags and a note. The rating times the workout's minutes is its training load, which Progress adds up per week. Rating is optional, and History can add or change it later. Data is stored with SwiftData and syncs through your private iCloud account with CloudKit, so it follows you to a new phone without any server. Settings sync through iCloud key value storage. Settings also has an export and import of a JSON backup, which uses the same stable identifiers and could seed an API later.

While a workout is running, a Live Activity on the lock screen and in the Dynamic Island shows the next set and the rest countdown. Its buttons adjust the weight and reps, log the set, skip the rest and, once every planned set is logged, finish the workout without opening the app. A workout finished this way leaves a short recap on the lock screen, and the summary screen is waiting when the app opens.

## Running

Open `WorkoutTracker.xcodeproj` in Xcode and run the `WorkoutTracker` scheme on a simulator or your iPhone. To run on a device, pick your personal team under Signing & Capabilities for both the `WorkoutTracker` and `WorkoutWidgetsExtension` targets.

Debug builds accept a `-demo` launch argument that fills an empty database with ten weeks of sample Push, Pull and Legs workouts, which is handy for trying the charts.

A new install opens on a short setup: what programs, phases and weights are about, the units and plates you own, how many days you train, a starting phase and a program from a template, then the first workout. It shows only until it is finished or skipped, never to someone who had data before it existed or whose data is already in iCloud, and Settings can replay it. Debug builds accept `-onboarding` to show it whatever the store holds, and `-skipOnboarding` to never show it.

## Tests

Unit tests live in `WorkoutTrackerTests` and use Swift Testing with an in-memory store. Run them from Xcode with Cmd+U, or from the command line:

```sh
xcodebuild test -project WorkoutTracker.xcodeproj -scheme WorkoutTracker -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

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

Publishing a GitHub release uploads a build to TestFlight. The workflow in `.github/workflows/testflight.yml` runs the tests, archives the app on GitHub's Xcode 27 runner and uploads it with an App Store Connect API key. The release tag sets the version, so `v1.2.0` becomes version 1.2.0, and the workflow run number becomes the build number.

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

To release, publish a release from `main`:

```sh
gh release create v1.0.0 --generate-notes
```

The workflow can also be started by hand from the Actions tab with a version. The build shows up in TestFlight once Apple has processed it, usually within a few minutes of the upload. Each run takes about ten minutes on a macOS runner, which GitHub bills at ten times the Linux rate for private repositories.

The version lives in the project's build settings (`MARKETING_VERSION`), shared by the app and the Live Activity extension, and the workflow overrides it from the tag. The app declares that it only uses exempt encryption, so uploads skip the export compliance question.
