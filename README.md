# MasterMachinist

MasterMachinist is a free iPhone app from Happyhaa LLC. It keeps a machinist's own speeds and feeds for taps, drills, and end mills on the phone. It does not recommend cutting speeds, and it does not use the network.

Version 1.0 (build 1). Bundle id `com.happyhaa.mastermachinist`. iOS 17 or later. iPhone only.

## Formulas

Lengths are stored in inches. Surface speed is stored in feet per minute. The screen can show metric without rewriting those values.

- RPM = SFM × 12 / (π × diameter). The 12/π quotient is exact. The app then rounds RPM to a whole number, and feed is calculated from that whole RPM.
- End mill feed: IPM = RPM × flutes × chip load per tooth.
- Drill feed: IPM = RPM × IPR.
- Rigid tapping feed: IPM = pitch × RPM. For an inch thread, pitch is 1/TPI.
- Cut tap drill: major − (% × pitch / 76.98).
- Form tap drill: major − (0.0068 × % × pitch).

Metric views use 25.4 mm per inch and 0.3048 m per foot. See `CHART_SOURCES.md` for the tap drill chart and where published charts disagree.

## Build on a Mac

Install Xcode 15 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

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

JSON (`mastermachinist.library`, version 1) is the full backup: tools, material entries, notes, favorites, chart edits, hidden rows, and added sizes. CSV is a flat copy of the same library. Import asks whether to merge or replace.
