# TradeMemory

TradeMemory is an iPhone app where field technicians record what fixed a problem, how many technicians confirmed it, and what wasted their time. It starts in the United States with appliance repair.

**Status: development build with sample data.** There is no server yet, so nothing leaves the phone. All brands, models, people and repairs in the app are fictional.

## Open it

You need Xcode 27.2 on macOS Tahoe 26.6 or later. The app supports iOS 18 and later. There are no third-party packages.

1. Open `TradeMemory.xcodeproj`.
2. Select the TradeMemory scheme and an iPhone simulator, then run.
3. Choose email sign-in, type any address, and use the development code `000000`. No email is sent.

To run on your own iPhone, set your team and a bundle identifier of your own under Signing & Capabilities. Sign in with Apple needs a paid developer account.

A Release build stops on purpose with a compile error in `App/CompositionRoot.swift`. The development sign-in accepts a fixed code and must never ship.

## Test it

```sh
# Rules, search, sync and app logic. Works on macOS and Linux.
swift test --package-path Packages/TradeMemoryKit

# Everything, including UI tests, on a simulator. Use a device name you have installed.
xcodebuild test -project TradeMemory.xcodeproj -scheme TradeMemory \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'
```

## What has been checked

| Part | Checked | Not checked yet |
| --- | --- | --- |
| `Packages/TradeMemoryKit` | Compiled in Swift 6 mode with Swift 6.4.4 on Linux; 78 tests pass | Running on iOS |
| `App/Screens`, `App/Design` | Type-checked against hand-written stand-ins for the Apple frameworks | Compiling with Apple's SDK; appearance on a device |
| `App/Platform`, `App/CompositionRoot.swift` | Syntax only | Camera, microphone, Keychain, SwiftData, StoreKit |
| `UITests` | Syntax only | Never run |
| `TradeMemory.xcodeproj` | Opens in the `xcodeproj` library with both targets present | Never opened in Xcode |
| Spanish text | Every English string has an entry with matching placeholders | Review by a Spanish-speaking technician |

Expect to fix some compile errors on the first Xcode build.

## Structure

```
App/                      SwiftUI app: screens, design, device features
  CompositionRoot.swift   The only place that chooses real or mock services
  Design/                 Colors, type, tally marks, machine tags
  Platform/               SwiftData, Keychain, camera, speech, StoreKit
  Resources/              Assets, English and Spanish text, privacy manifest
  Screens/
Packages/TradeMemoryKit/
  TradeMemoryCore/        Models, evidence, permissions, search, sync, sample data
  TradeMemoryFeatures/    View models, no SwiftUI
UITests/                  Main journey, isolation, accessibility audit, screenshots
Docs/                     Product, architecture, privacy, store and policy documents
Design/preview.html       Drawn design preview, not screenshots
Scripts/extract_strings.py  Lists interface text to compare with the translations
```

## Documents

- [Product requirements](Docs/PRD.md)
- [Architecture, data model and navigation](Docs/Architecture.md)
- [Security and privacy checklist](Docs/SecurityPrivacyChecklist.md)
- [Data retention](Docs/DataRetention.md)
- [Privacy policy outline](Docs/PrivacyPolicyOutline.md) and [terms outline](Docs/TermsOutline.md)
- [App Store listing, screenshots and privacy answers](Docs/AppStore.md)

## Known limits

- Photos and recordings stay on the phone. They are not uploaded, synced or included in the export.
- Blocks, follows, equipment, playbook runs and senior approvals stay on the phone.
- There is no moderator screen, so a card sent for expert review cannot be approved in the app.
- There is no video capture, automatic translation or server-side AI. Answers are quoted from cards on the phone.
- Paid plans are coded, but no products exist in App Store Connect. The app says they are not available, and no screen enforces paid limits yet.
