# Contributing

Workouts is personal software. I built it for the way I train, I use it every week, and I decide what goes into it. The code is public so you can read it, learn from it, report bugs and fork it, not because I am looking to grow it into a general purpose fitness app.

Contributions are welcome, but the bar is high and my time is limited. I will close pull requests that do not fit, often with a short comment and sometimes without one. That is not personal. If you want the app to work differently, a fork is the right place for it.

## Open an issue first

Anything larger than a small, obvious fix needs an issue before a pull request. Describe the problem, not just the solution, and wait until we agree on an approach. A pull request for a feature nobody asked for will most likely be closed, however good the code is.

## What is likely to be accepted

- Bug fixes with clear steps to reproduce.
- Fixes to the English or Brazilian Portuguese text, and accessibility improvements.
- Performance improvements backed by a measurement.
- Small features that fit how the app already works, after we agreed on them in an issue.

## What will be closed

- Features I would not use, or that turn the app into something it is not (social features, accounts, ads, analytics, a backend).
- Redesigns, restyles and changes in taste.
- Refactors, renames and formatting changes that do not fix anything a user can notice.
- New third party dependencies.
- Generated code the author has not read, tested and can not explain. Using AI tools is fine; sending their output unreviewed is not.
- Changes to signing, the development team, bundle identifiers or the release workflow.

## Pull request checklist

- Keep it to one change. Smaller pull requests get reviewed sooner.
- Make sure it builds and the tests pass:

  ```sh
  xcodebuild test -project WorkoutTracker.xcodeproj -scheme WorkoutTracker -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
  ```

- Translate every new string into Brazilian Portuguese. `LocalizationTests` fails otherwise. The [Languages](README.md#languages) section explains how the string catalog is kept up to date.
- Keep model changes additive. Data syncs through CloudKit, so new properties need a default value or must be optional, and existing ones can not be renamed or removed. See [iCloud](README.md#icloud).
- Follow the style of the code around your change.
- Explain why the change is needed in the description, and add screenshots for anything visible.

## Reporting bugs

Include the iOS or watchOS version, the device, what you did, what you expected and what happened instead. A screen recording helps a lot. Feature requests are fine to open, but expect them to be closed if they are not something I need.
