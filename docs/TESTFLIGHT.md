# Getting Sonniher onto an iPhone with TestFlight

The **TestFlight** GitHub Actions workflow builds the app on a GitHub macOS runner, signs it with Apple's cloud-managed distribution certificate and uploads it to App Store Connect. You don't need a Mac. You do need a paid Apple Developer Program membership ($99/year).

## One-time setup (about 15 minutes)

### 1. Create the app in App Store Connect

1. Go to [App Store Connect > Apps](https://appstoreconnect.apple.com/apps), click **+** > **New App**.
2. Platform: iOS. Name: `Sonniher` (if the name is taken, use something like `Sonniher Sleep Sounds`; the home-screen name stays "Sonniher").
3. Bundle ID: the register-new-bundle-ID link opens the developer portal. Register an explicit App ID `com.sonniher.app` (no capabilities needed), then pick it here.
   - If `com.sonniher.app` is taken, register your own (for example `com.yourname.sonniher`) and add a repository **variable** `BUNDLE_ID` with that value (Settings > Secrets and variables > Actions > Variables).
4. SKU: anything, for example `sonniher`.

### 2. Create an App Store Connect API key

1. Go to [Users and Access > Integrations > App Store Connect API](https://appstoreconnect.apple.com/access/integrations/api) and generate a **Team key** with the **Admin** role. (Admin is needed so Xcode can use cloud-managed distribution certificates.)
2. Note the **Key ID** and the **Issuer ID** shown above the keys list.
3. Download the `.p8` file (you can only download it once).

### 3. Find your Team ID

[Developer account > Membership details](https://developer.apple.com/account#MembershipDetailsCard): the 10-character **Team ID**.

### 4. Add the GitHub secrets

In the repository: **Settings > Secrets and variables > Actions > New repository secret**:

| Secret | Value |
|---|---|
| `ASC_KEY_ID` | Key ID from step 2 |
| `ASC_ISSUER_ID` | Issuer ID from step 2 |
| `ASC_KEY_P8` | The whole contents of the `.p8` file, including the `BEGIN`/`END` lines (base64 of the file also works) |
| `APPLE_TEAM_ID` | Team ID from step 3 |

## Uploading a build

- **Actions > TestFlight > Run workflow**, or
- push a tag: `git tag v0.1.0 && git push origin v0.1.0`

The build number is the workflow run number, so every upload is unique. The version shown to testers is `MARKETING_VERSION` in `project.yml`.

After the workflow finishes, Apple processes the build for 5 to 30 minutes.

## Installing on your iPhone

1. In App Store Connect > your app > **TestFlight**, add yourself under **Internal Testing** (create a group, add your Apple ID). Internal testers don't need Apple's beta review.
2. The first build may ask about **export compliance**. Sonniher declares it uses no non-exempt encryption (`ITSAppUsesNonExemptEncryption = NO`), so this should be answered automatically.
3. Install the **TestFlight** app on the iPhone, accept the invite, and install Sonniher.

External testers (people outside your team) need a short Beta App Review the first time, plus a privacy policy URL and a test description.

## Troubleshooting

- **"No Accounts" / "No signing certificate"** during export: the API key probably isn't Admin. Create a new key with the Admin role.
- **"No profiles for 'com.sonniher.app'"**: the bundle ID in App Store Connect doesn't match. Set the `BUNDLE_ID` variable.
- **"The bundle version must be higher"**: re-run the workflow (a new run number is used).
- Failed runs upload `testflight-logs` as an artifact with the full xcodebuild output.
