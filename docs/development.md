# Development

How to build, run and test the app, and what to know before changing its strings or its data model. For what a pull request needs, read [CONTRIBUTING.md](../CONTRIBUTING.md). For shipping a version, read [Releasing](releasing.md).

- [Running in the simulator](#running-in-the-simulator)
- [Running on your own device](#running-on-your-own-device)
- [Launch arguments](#launch-arguments)
- [Tests](#tests)
- [Languages](#languages)
- [iCloud](#icloud)
- [Apple Watch](#apple-watch)

## Running in the simulator

Open `WorkoutTracker.xcodeproj` in Xcode 27 and run the `WorkoutTracker` scheme on an iPhone or iPad simulator. If Xcode asks for a development team, pick your own.

The simulator does not need iCloud. When a build has no iCloud entitlement, or the container can not be reached, the app falls back to a local store and logs `iCloud sync unavailable, using local storage only`. An unsigned build, which has no entitlements at all, also works:

```sh
xcodebuild build -project WorkoutTracker.xcodeproj -scheme WorkoutTracker -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
```

A new install opens on a short setup: what programs, phases and weights are about, the units and plates you own, how many days you train, a starting phase and a program from a template, then the first workout. It shows only until it is finished or skipped, never to someone who had data before it existed or whose data is already in iCloud, and Settings can replay it.

## Running on your own device

The project is signed with the maintainer's team and uses the `iCloud.dev.junges.WorkoutTracker` container, which your account can not use. On a device the local storage fallback does not apply: CloudKit stops the process when the container is missing from the entitlements, so a device build needs a container you own. To run on a device:

1. Under Signing & Capabilities, pick your own team for the `WorkoutTracker`, `WorkoutWidgetsExtension` and `WorkoutWatch` targets.
2. Replace every `dev.junges` in the project with a reverse domain prefix you own, for example with `grep -rl dev.junges --exclude-dir=.git --exclude='*.md' . | xargs sed -i '' 's/dev\.junges/com.example/g'`. Besides the bundle identifiers, the prefix appears in places that have to stay in step with them: the CloudKit container in both entitlements files and the `cloudContainerID` constants, the watch's companion app identifier in the build settings, and the watch's key value store identifier, which has to name the iPhone app's store for settings and the language to sync between them.
3. Build and run on your iPhone once. Xcode registers the app identifiers and the new CloudKit container with your account.

Please do not commit these changes in a pull request.

## Launch arguments

Debug builds accept a few launch arguments, set under Product, Scheme, Edit Scheme, Arguments:

| Argument | What it does |
| --- | --- |
| `-demo` | Fills a new install with sixteen weeks of sample workouts across two programs, handy for the charts. Does nothing once there are workouts. |
| `-onboarding` | Shows the setup flow whatever the store holds. |
| `-skipOnboarding` | Never shows the setup flow. |
| `-initCloudKitSchema` | Creates every CloudKit record type in the development environment. See [iCloud](#icloud). |
| `-demoWorkout` | Watch only. Starts a workout in progress, together with `-demoDay <name>` and `-demoRest`. |
| `-page controls\|set\|exercises` | Watch only. Opens a page of the workout screen. |

## Tests

Unit tests live in `WorkoutTrackerTests` and use Swift Testing with an in memory store. Run them from Xcode with Cmd+U, or from the command line:

```sh
xcodebuild test -project WorkoutTracker.xcodeproj -scheme WorkoutTracker -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

If you do not have that simulator, use the name of any iPhone listed by `xcrun simctl list devices available`.

## Languages

The app is in English and Brazilian Portuguese. It follows the device's language by default, and Settings, Language can pick English or Português (Brasil) instead. The pick switches the app right away, without a relaunch: views take their strings and formatting from the `locale` environment set at the root, code outside of views looks strings up in `Bundle.app` and formats with `Locale.app`, and the tabs are rebuilt so navigation titles follow. Brazilian Portuguese is always formatted for Brazil, with comma decimals such as 82,5 kg, while English keeps the device's region.

The pick is stored in the app's own `AppleLanguages` preference, the same one iOS writes under Settings, Apps, Workouts, Language, so the two never disagree and the next launch starts in it. System controls drawn by iOS, such as alert buttons, the search field's Cancel and VoiceOver's names for system elements, switch at that next launch. The Live Activity shows its own labels in the language the app sends along with each update. The watch app follows the iPhone's pick through iCloud key value storage and uses the watch's language for system default. Widgets have no strings of their own beyond the Live Activity.

Strings live in `Shared/Localizable.xcstrings`, one catalog shared by the app, the widget extension and the watch app, with plural forms for every count. The HealthKit permission texts are in `WorkoutWatch/InfoPlist.xcstrings`. Built in exercises, phases, days and the starter program are stored with their English names, as they were seeded, so they read the same on every device, in iCloud and in backups. `Shared/BuiltInNames.xcstrings` translates them when shown, and a name the user typed is shown as typed. Editing a built in name and leaving it unchanged keeps the English one.

Command line builds do not add new strings to the catalog. After adding strings, build once and sync the catalog with the extracted strings, or build in Xcode, which does it on its own:

```sh
xcrun xcstringstool sync Shared/Localizable.xcstrings --stringsdata $(find ~/Library/Developer/Xcode/DerivedData/WorkoutTracker-*/Build/Intermediates.noindex -name '*.stringsdata' -not -path '*Tests*')
```

`LocalizationTests` fails when a string has no Brazilian Portuguese translation, when a translation drops or adds an argument, or when a built in name has no translation.

## iCloud

The app uses the `iCloud.dev.junges.WorkoutTracker` CloudKit container. Builds run from Xcode talk to the CloudKit development environment, while TestFlight and App Store builds use production, which is a separate database. Before the first TestFlight build, deploy the schema to production in the [CloudKit Console](https://icloud.developer.apple.com). The development schema only knows the record types that were synced, so first run a debug build once with the `-initCloudKitSchema` launch argument on a device signed in to iCloud; it creates every record type without touching the app's data. After a model change, run it again before deploying. From then on, schema changes must be additive: new properties need a default value or must be optional, and existing ones cannot be renamed or removed.

## Apple Watch

The watch app lives in `WorkoutWatch` and ships inside the iPhone app. It shares the models and the workout logic in `Core` with the iPhone app, syncs through the same iCloud container, and runs a HealthKit strength training session while a workout is in progress. The watch only [launch arguments](#launch-arguments) are how its App Store screenshots are made.
