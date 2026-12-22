# LiveDescribe

An iPhone app that will continuously describe what the camera sees, built for VoiceOver.

Current stage: a test app with one button that speaks.

GitHub Actions tests and builds the app on every push to `main`, then publishes an
unsigned `LiveDescribe.ipa` under Releases. Install it with Sideloadly.
Requires iOS 17 or later.

The Xcode project is generated from `project.yml` with
[XcodeGen](https://github.com/yonaskolb/XcodeGen).
