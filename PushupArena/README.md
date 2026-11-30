# Push-Up Arena

An iPhone game that watches you through the camera, counts your push-ups,
grades your form, and makes you fight for XP: duels, mini-bosses, bosses and
quick 1v1 races against rivals. Swift + SwiftUI, with Apple's on-device
Vision body tracking. Video never leaves the phone, and it works offline.

## Install (free Apple ID + Windows PC, same as Math Alarm)

Every push that touches `PushupArena/` builds a new `.ipa` on GitHub's free
macOS machines and publishes it as the **pushup-arena** release:

`https://github.com/easterwarden12dsa-afk/MathAlarm/releases/download/pushup-arena/PushupArena.ipa`

Install it with iloader (**Import IPA**) or SideStore, exactly like Math
Alarm. It's a separate app, so it doesn't touch your alarms. A free Apple ID
can have 3 sideloaded apps at once and the 7-day rule applies here too.

## Playing

**Set up the camera.** Stand the phone on the floor 1.5–2 m away, at your
side, ideally sideways (landscape). Your whole body should be in the picture.
Get into a plank. When the app sees you with straight arms for about a
second, it counts down 3-2-1 and the round starts. You can also press
**Start now**.

**Tabs**
- **Campaign:** 5 zones (Rookie Yard → Iron Docks → Neon Gym → Frost Peak →
  Titan's Arena). Each zone has 3 duels, a mini-boss and a boss. Beat a stage
  to unlock the next one. Stars: 1 for a win, 2 for winning by 3+ (or with
  half your HP left in boss fights), 3 for an average form of 85 %+.
- **1v1:** pick a rival (Easy, Medium, Hard, Beast, or **Your Shadow**, your
  own best pace + 5 %) and a time limit (30 s – 2 min). Whoever does more
  push-ups wins.
- **Train:** free counting with no timer, plus all the settings.
- **Profile:** level, rank, stats and history.

**Rivals are bots.** Nobody is actually there, but they act like a real
opponent. A rival's counter ticks up on a human-looking rhythm: a fast start,
slowing as they tire, the odd short rest. Their figure does each push-up on
screen. Each rival has a pace (push-ups per minute) and lands within ±1 rep
of it.

**Boss fights.** Your push-ups hit the boss and theirs hit you. A Perfect rep
is a critical hit (1.25 damage), Good does 1 and Sloppy does 0.6. Bosses get
**enraged** at half HP and speed up. Drain their HP first; if time runs out,
whoever has more HP left wins.

**Voice coach.** The phone is on the floor, so the app says it out loud:
every rep count, form tips, who's in the lead, and the 30 s / 10 s / 5-4-3-2-1
warnings.

**XP and levels.** Each rep earns 6–12 XP depending on its form. Wins add a
bonus (duel 40, mini-boss 90, boss 180), doubled on a stage's first clear.
Ranks: Recruit → Grinder → Brawler → Gladiator → Champion → Legend → Titan.

## How reps and form are judged

- **Counting.** The app tracks the distance from your shoulders to your
  wrists, compared with the same distance at straight arms. A rep counts
  when you go down to about 90° at the elbows (28 % shorter) and push back up
  to nearly straight arms. This works from the side or the front, in any
  phone orientation.
- **Half reps.** Dipping partway and coming back up says **"Go lower!"** and
  doesn't count.
- **Form score** (100 points), from a side view:
  - hips sagging or piked: −15, or −35 if bad (shoulder–hip–ankle angle under
    160° or 145°);
  - not reaching about 80° at the bottom: −10;
  - reps faster than 0.5 s: −10.

  Perfect is 90+, Good is 70+, anything lower is Sloppy.
- **Strict form** (Train tab): reps with bad hips don't count at all.
- **Nose tap mode:** if the camera can't see you, lay the phone under your
  chest and tap it with your nose at the bottom of each rep. Form isn't
  checked in this mode.

## Code layout

```
PushupArena/
  project.yml            XcodeGen recipe
  Sources/App/           app entry, settings keys, theme
  Sources/Camera/        camera + Vision body pose, preview, skeleton overlay
  Sources/Pose/          joints/geometry, RepCounter (counting + form score)
  Sources/Game/          campaign data, bot rival, battle logic, XP/profile, voice coach
  Sources/Views/         campaign map, 1v1, training, profile, battle screen
.github/workflows/pushup-arena.yml   builds and publishes the .ipa
```
