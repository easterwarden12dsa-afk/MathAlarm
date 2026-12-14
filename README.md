# Screen Helper

A personal Android app for a Galaxy Tab. A long press on the side key hands the screen to the app
(as the digital assistant), which asks Gemini what the question needs:

- Multiple choice: a red box around the correct option. Taps go through it.
- Written answer: the answer in red over the input box. One tap fades it so you can write; double tap copies it.
- An optional short "why" under the answer.

GitHub Actions builds the APK on every push to `main` and attaches it to a release.
The signing key in `app/` is a fixed key for this personal app, so each new build installs over the old one.
