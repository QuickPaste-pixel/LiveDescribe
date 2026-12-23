# LiveDescribe

An iPhone app that continuously describes what the camera sees, built for VoiceOver.

- Takes a fresh picture for each spoken description, and prepares the next one while the current one is being spoken.
- Says only what is new, and says when something is unclear.
- Uses vision models through [OpenRouter](https://openrouter.ai). You enter your own key in the app, and it stays in the iPhone's Keychain.
- **Model speeds** lists every model you have used and how long it takes from taking the picture to the full answer.

GitHub Actions tests and builds the app on every push. A push to `main` also publishes an
unsigned `LiveDescribe.ipa` under Releases. Install it with AltStore.
Requires iOS 17 or later.

The Xcode project is generated from `project.yml` with
[XcodeGen](https://github.com/yonaskolb/XcodeGen).
