# Releasing

Publishing a stable GitHub release submits the app for App Review. Apple releases the update automatically after approval. Use a GitHub prerelease or run **TestFlight and App Review** manually from the Actions tab for a TestFlight-only build.

The [workflow](../.github/workflows/testflight.yml) runs the tests, archives the app on the Xcode 27 runner and uploads it to TestFlight. The tag sets the version and the workflow run number sets the build number. For stable releases, the `app-review` job waits up to 55 minutes for Apple to process that exact iOS build, updates What's New in both languages and submits it using the same App Store Connect key. This assumes an existing published app with English (U.S.) and Brazilian Portuguese listings. The workflow never runs on pull requests.

## One time setup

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

## Publishing an update

Publish a release from `main` with a numeric tag such as `v1.6.0`. Include both headings below exactly once in the GitHub release description. Use plain text, up to 4,000 characters per language. Each section ends at the next top-level or second-level heading, so GitHub's generated changelog can follow these sections.

```markdown
## en-US
Swipe the weight dial to see which plates to add or remove on each side of the bar.

## pt-BR
Deslize o seletor de carga para ver quais anilhas colocar ou tirar de cada lado da barra.
```

To publish from the command line, save the two sections in a file and run `gh release create v1.6.0 --target main --notes-file notes.md --generate-notes` with the new tag.

If a section is missing or invalid, edit the release description and choose **Re-run failed jobs** in Actions. This reads the updated notes and reuses the uploaded build. You can also retry this way if processing times out or a previous review is still open. Wait for Apple to finish processing or resolve the other review first. A retry skips a build that is already in review.

The version lives in the project's build settings (`MARKETING_VERSION`), shared by the app and the Live Activity extension, and the workflow overrides it from the tag. The app declares that it only uses exempt encryption, so uploads skip the export compliance question.
