# Tabcut

Tabcut is a private, iPhone-first expense tracker for UPI payments. It catches a bank text through Shortcuts, asks about unfamiliar payees, and learns cautious monthly patterns from previous classifications.

## Run it on your iPhone

1. Install Xcode 26 or later. On macOS 26.5, download Xcode 26.6 from [Apple Developer Downloads](https://developer.apple.com/download/all/?q=Xcode%2026.6). Use a version compatible with both your Mac and the iPhone’s iOS version. The app requires iOS 18 or later.
2. Open `PaisaTide.xcodeproj`. In **Xcode → Settings → Accounts**, add your Apple Account.
3. Under **Signing & Capabilities**, select your team on both the **PaisaTide** and **TideWidget** targets. A Personal Team is sufficient for local testing. If your team needs different bundle IDs, keep the extension ID prefixed by the app ID.
4. Connect your unlocked iPhone, approve **Trust This Computer**, and enable **Settings → Privacy & Security → Developer Mode** if prompted. Select your iPhone with the `PaisaTide` scheme and press **⌘R**.
5. Tap **+ → SMS setup → Try the Rahul demo**. Pick **Rent** and check that the transaction appears in Today. Classify two matching monthly payments to establish a recurring pattern. Demo entries live separately from real entries.
6. Follow **SMS setup** on the device to create the personal Message automation. Send a ₹1 UPI payment and verify the parsed amount, source, and last-caught time. Test with the phone locked and unlocked and check the expanded Dynamic Island on an iPhone that has one.

Apple setup references: [Run on a physical device](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices), [Xcode compatibility](https://developer.apple.com/support/xcode/), [Shortcuts Message triggers](https://support.apple.com/guide/shortcuts/communication-triggers-apdd711f9dff/ios).

## How it works

- Rules recognize common Indian bank text patterns. On a supported iOS 26 device with Apple Intelligence available, the on-device model can help extract a missing payee or classify unfamiliar wording. Unknown formats can still require manual review.
- A bank reference takes precedence for deduplication. Without a reference, imports remain separate to avoid merging legitimate payments.
- Two consecutive matching monthly payments with the same amount, recipient and category establish a pattern. Different amounts, directions, timing or conflicting categories go to review. Incoming transfers are reviewed.
- The daily estimate uses the balance you enter, subsequent tracked transactions, upcoming bills before payday, and the savings you reserve.
- Transactions and learned categories are stored in the app’s local sandbox. There is no account, analytics integration, payment connection, or remote model.
- Apple requires you to create your own Message automation. The built-in App Shortcut exposes **Import Bank Message** and the in-app guide shows how to wire its input.

## Build and test

```sh
swift test
xcodebuild -project PaisaTide.xcodeproj -scheme PaisaTide -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

The Xcode project is checked in. Run `xcodegen generate` after changing `project.yml`.
