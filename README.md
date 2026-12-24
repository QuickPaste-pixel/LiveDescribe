# LiveDescribe

An iPhone app that continuously describes what the camera sees, built for VoiceOver.

- Takes a fresh picture for each spoken description, and prepares the next one while the current one is being spoken.
- Says only what is new, and says when something is unclear.
- Uses vision models through [OpenRouter](https://openrouter.ai). You enter your own key in the app, and it stays in the iPhone's Keychain.
- Notices a real turn of the phone, stops talking, and describes the new view once the phone is steady.
- **Ask a question** listens to a spoken English question and answers it from a new, detailed picture.
- **Read text** reads signs, labels and pages aloud.
- A two-finger double tap with VoiceOver starts and stops the descriptions.
- Waits when the internet drops, says so, and carries on when it is back.
- **Settings** lets you change the prompt sent to the model, the voice and its speed, the model, and how far
  a turn must be. It can also skip the model while nothing moves, to save credit.
  The app itself also gives the model its last descriptions and tells it to answer only with what is new.
- **Speeds and cost** lists every model you have used, how long it takes from taking the picture to the full answer,
  and what OpenRouter charged.

Descriptions can be wrong. Do not rely on them for walking or for avoiding obstacles. Pictures go to OpenRouter and the
provider of the model you choose, and spoken questions may go to Apple's speech recognition.

GitHub Actions tests and builds the app on every push. A push to `main` also publishes an
unsigned `LiveDescribe.ipa` under Releases. Install it with AltStore.
Requires iOS 17 or later.

The Xcode project is generated from `project.yml` with
[XcodeGen](https://github.com/yonaskolb/XcodeGen).
