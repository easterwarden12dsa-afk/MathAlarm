# Glance (Android)

Press your phone's assistant button anywhere and Glance reads the screen,
works out what you need (a question to answer, a message to reply to, text
to translate, an error to fix), and writes the answer **on top of the
screen**. You don't type anything. Press the button again to hide it.

It uses Google's Gemini API with **your own free API key**.

## Install

1. On the phone, download the latest build:
   `https://github.com/easterwarden12dsa-afk/MathAlarm/releases/download/glance-android/Glance.apk`
2. Open it. Android asks to allow installing from your browser: allow it,
   then tap **Install**.
3. Open **Glance** and follow its four steps:
   1. paste a free Gemini key from https://aistudio.google.com/apikey and
      tap **Save & test**;
   2. allow **Display over other apps**;
   3. pick Glance under **Default apps → Digital assistant app**, and turn
      on **Use screenshot**;
   4. set your button. On Pixel: hold the power button (Settings → System →
      Gestures). On Samsung: Settings → Advanced features → Side button →
      Press and hold → Digital assistant. Or swipe up diagonally from a
      bottom corner.

New builds install over the old one, and your settings are kept. If the
build's signing key ever changes (it's kept in the GitHub Actions cache,
which expires after 7 days without a build), Android refuses the update.
Uninstall Glance once and install again.

## How it works

- **Trigger and screenshot:** Glance registers as a *digital assistant*
  (`VoiceInteractionService`). When you press the assistant button, Android
  gives it a screenshot of the current screen. There's no screen recording
  and no extra permission prompt.
- **Answer:** the screenshot (resized to 1600 px, JPEG) goes to Gemini's
  `generateContent` with a system prompt: figure out the user's intent from
  the screen alone and answer in under 60 words, plain text, in the
  screen's language.
- **On-screen card:** an overlay window
  (`TYPE_APPLICATION_OVERLAY`, not focusable, not touchable, 80 % opacity so
  Android 12+ passes your taps through to the app below). It stays until the
  next press.
- **Toggle:** if a card is showing (or Glance is still thinking), the next
  press hides it and drops any answer still on its way.

## Limits

- Apps that block screenshots (banking, some video apps) show up black;
  Glance tells you when that happens.
- Free-tier limits: if you press very often, Gemini may say "limit reached"
  for a minute.
- Privacy: each press sends a screenshot to Google. On the free tier Google
  may use it to improve its products, so hide anything private first.

## Code

```
GlanceAndroid/app/src/main/java/com/screenglance/app/
  AssistantServices.kt   assistant service + session (button press, screenshot, toggle)
  Assistant.kt           screenshot → Gemini → card
  Gemini.kt              REST client + the system prompt
  Overlay.kt             the answer card drawn over other apps
  SettingsActivity.kt    setup checklist and options
  Prefs.kt               stored settings
.github/workflows/glance-android.yml   builds the APK and publishes the glance-android release
```
