# MasterMachinist

MasterMachinist is a free iPhone app from Happyhaa LLC. It keeps a machinist's own speeds and feeds for taps, drills, and end mills on the phone, and has a Feeds calculator with editable starting values for common materials. It does not use the network.

Version 1.0 (build 1). Bundle id `com.happyhaa.mastermachinist`. iOS 17 or later. iPhone only.

## Formulas

Lengths are stored in inches. Surface speed is stored in feet per minute. The screen can show metric without rewriting those values.

- RPM = SFM × 12 / (π × diameter). The 12/π quotient is exact. The app then rounds RPM to a whole number, and feed is calculated from that whole RPM.
- End mill feed: IPM = RPM × flutes × chip load per tooth.
- Drill feed: IPM = RPM × IPR.
- Rigid tapping feed: IPM = pitch × RPM. For an inch thread, pitch is 1/TPI.
- Cut tap drill: major − (% × pitch / 76.98).
- Form tap drill: major − (0.0068 × % × pitch).

Metric views use 25.4 mm per inch and 0.3048 m per foot. The Tap tab shows the tap drill chart: cut taps at 75% thread. Swipe a row to add it to the Library. A material on a tap can use its own drill from the drill list, and its thread % is worked out for that drill. The Drills tab lists number, letter, fraction, and metric drills with inch and mm sizes. See `CHART_SOURCES.md` for the tap drill chart and where published charts disagree.

## Feeds calculator

The Feeds tab works out RPM, feed, chip load, metal removal, and power for end mills, ball end mills, face mills, drills, taps, and lathe inserts.

- Each material (`FeedsSpeeds.swift`, `CutMaterialLibrary`) carries carbide and HSS speeds for milling, drilling, and turning, a tap speed, a chip load and a drill feed for a 1/2 inch tool, a turning feed, a unit power, and tips. All are general starting points. Every value can be edited, each changed value can be put back on its own, and Restore defaults puts back a whole material. Custom materials start as a copy of another and restore to how they were made. Edits are stored as JSON in UserDefaults, apart from the SwiftData library.
- Chip load and drill feed scale with diameter: in proportion below 1/2 inch, then by (D / 0.5)^0.75.
- Chip thinning below half-diameter width: chip × D / (2·√(WOC·D − WOC²)), capped at 5×.
- Ball end mill cutting diameter at depth ap: 2·√(D·ap − ap²).
- Turning removal: 12 × SFM × feed × depth. Power = removal × unit power.
- Conservative, Normal, and Aggressive apply 0.8, 1.0, and 1.2 to speed and chip load. A machine's max RPM holds the RPM and scales the feed to keep the chip load.

## Build without a Mac (TestFlight)

GitHub Actions builds and uploads the app. Either:

- GitHub > Actions > **Build and upload to TestFlight** > **Run workflow**, then type the version (for example 1.1). The build number is the run number unless you type one. This button only shows once `.github/workflows/testflight.yml` is on the default branch (`main`).
- Or push a tag such as `v1.1`. The version is taken from the tag. This works from any branch.

## Saved data versions

The library is stored with SwiftData under a versioned schema (`App/MasterMachinist/SchemaVersions.swift`). Before changing any `@Model` class, add a new schema version and a migration stage there. If the store still cannot be opened, the app moves the old file aside, starts empty, and says so, instead of crashing.

## Build on a Mac

Install Xcode 27 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
xcodegen generate --spec project.yml
open MasterMachinist.xcodeproj
```

Run the MasterMachinist scheme on an iPhone simulator. The core package also tests without Xcode:

```bash
swift test --package-path Packages/MachinistCore
```

Archive for a later TestFlight upload (do not upload from this repo's scripts):

```bash
xcodebuild archive \
  -project MasterMachinist.xcodeproj \
  -scheme MasterMachinist \
  -destination 'generic/platform=iOS' \
  -archivePath build/MasterMachinist.xcarchive \
  DEVELOPMENT_TEAM=YOUR_TEAM_ID \
  CODE_SIGN_STYLE=Automatic
```

`DEVELOPMENT_TEAM` is intentionally unset. Signing is automatic. `ITSAppUsesNonExemptEncryption` is not in the project. Answer Apple's encryption question yourself.

The app does not collect data. `PrivacyInfo.xcprivacy` declares no tracking, no collected data, and no required-reason API calls. Settings, the library, and chart edits are stored with SwiftData. Export writes a file you share yourself.

## Backup

Settings > Import & Export, or the ⋯ menu on a list, moves data by category: My Tools, Materials, Machines, Manufacturers, each machine's CNC code files, and NX Shortcuts. JSON (`mastermachinist.library`, version 5) holds every picked category in one file. CSV is one file per category. Import lists the same categories as Export, each with its own file, or one backup for all of them. It checks that the file holds that category, and shows what is new, different, or the same before anything changes. The last import can be undone. Older JSON and CSV backups still read.
