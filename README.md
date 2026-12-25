# TradeMemory

I’m building TradeMemory for appliance repair technicians. The idea is simple: when a fix works in the field, capture what happened so the next technician can find it quickly—and see how often it actually worked.

This repository is an early SwiftUI prototype. It starts with US appliance repair and currently runs entirely on fictional sample data. There is no server and nothing leaves the phone.

## Open it

You need Xcode 27.2 on macOS Tahoe 26.6 or later.

1. Open `TradeMemory.xcodeproj`.
2. Select the TradeMemory scheme and an iPhone simulator.
3. Run the app and choose email sign-in. For this development build, use any address and the code `000000`.

The development sign-in is deliberately fixed and must not ship. A Release build stops in `App/CompositionRoot.swift` until real authentication is connected.

## Test the core package

```sh
swift test --package-path Packages/TradeMemoryKit
```

The core package has 78 tests. The project has not yet had a complete build on Apple’s SDK, so the first Xcode build may need a few fixes.

## What is here

- SwiftUI screens and a design system
- Searchable knowledge cards with evidence and technician reports
- Offline-first models, permissions and sync rules
- Camera, microphone, Keychain, SwiftData and StoreKit seams
- English and Spanish resource structure
- Product, architecture, privacy and App Store notes in `Docs/`

## Honest status

The UI is a prototype, not a finished product. Photos and recordings stay local, the backend and moderation workflow are not connected, and the “expert approval” and paid plans are placeholders. I’m sharing it to show the product thinking and engineering direction, not to pretend those pieces are done.
