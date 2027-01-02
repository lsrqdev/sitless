# Sitless

Sitless shows one number: how long you've been sitting. It's on your watch face, in the Watch app
and on your iPhone, and it reminds you to get up after the time you choose. There's no account, no
cloud backend, and no analytics — everything runs on your iPhone and Apple Watch, reading directly
from Apple Health.

The number counts from the latest of: your last stand, the end of your last sleep, and the last time
you put your watch back on after 45 minutes or more. It is an estimate: Apple Health records
standing, not sitting.

To add it to your watch face, touch and hold the face, tap Edit, go to Complications, and choose
Sitless. watchOS limits how often a complication may reload, so after you stand up it can show the
old count for 15 minutes or more. Opening the Watch app updates it.

## Requirements

- Xcode with the current public iOS and watchOS SDKs (built and verified against Xcode 26).
- A physical iPhone, ideally paired with an Apple Watch, signed into an Apple ID with Health
  data. Real Apple-Watch-synced HealthKit data cannot be exercised on the iOS Simulator — the
  Simulator's HealthKit store only accepts manually entered samples.
- An Apple Developer account (free or paid) to install the app on-device.

## Building and running

1. Open `Sitless.xcodeproj` in Xcode.
2. Set your development team. Copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig`
   and replace `<YOUR_TEAM_ID>` with your own Apple Developer team ID (your Personal Team is
   enough). All targets inherit it automatically — there is no need to open **Signing &
   Capabilities**, and you should avoid touching the team dropdown there, because doing so writes
   your team ID into the shared project file. `Config/Local.xcconfig` is git-ignored, so your
   choice stays on your machine. The file is only needed for device builds; simulator builds and
   `xcodebuild test` work on a fresh clone without it.
3. Select the `Sitless` scheme (or `Sitless Watch App` for the Watch companion) with your
   physical device as the run destination.
4. Build and run. On first launch, Sitless explains what it reads from Apple Health before the
   system permission prompt appears.

### One-time cleanup after pulling this change

If you previously picked your team in **Signing & Capabilities**, your working copy still holds
local edits to `Sitless.xcodeproj/project.pbxproj` (and possibly
`Sitless/Resources/Localizable.xcstrings`) that will block the next `git pull` or sync. Clean them
up once, in this order:

1. Copy your team ID out of the project file first:
   `grep -m1 DEVELOPMENT_TEAM Sitless.xcodeproj/project.pbxproj`
2. Put it into your local config: copy `Config/Local.xcconfig.example` to
   `Config/Local.xcconfig` and set `DEVELOPMENT_TEAM` to that value.
3. Discard the leftover edits:
   `git checkout -- Sitless.xcodeproj/project.pbxproj Sitless/Resources/Localizable.xcstrings`

Step 3 is safe precisely because step 2 already moved your team ID into the untracked local file
— the build still picks it up, and the shared project file goes back to carrying no team at all.

### Free vs. paid Apple Developer account

Installing with a **free** Apple Developer account signs the app with a 7-day provisioning
profile — after 7 days the app stops launching on your device until you rebuild and reinstall
from Xcode. A **paid** Apple Developer Program membership issues a 1-year profile instead. This
is an Apple platform limitation, not something Sitless works around.

## Running tests

```
cd Packages/SitlessKit
xcodebuild test -scheme SitlessKit -destination "platform=iOS Simulator,name=iPhone 17 Pro"
```

or, from the repository root:

```
xcodebuild test -scheme Sitless -destination "platform=iOS Simulator,name=iPhone 17 Pro"
```

## Privacy

- No account, no cloud backend, no third-party analytics, no advertising.
- Standing, activity, sleep, and motion data are read directly from Apple Health and Core Motion
  on-device and are never uploaded anywhere.
- The iPhone and Watch apps exchange no data with each other. Each reads Apple Health on its own.

## Off-wrist time — how it's inferred

A gap in the data doesn't always mean you were sitting still: your watch may simply have been on
the charger, in the shower, or left on a nightstand. Sitless infers those stretches from gaps
between consecutive heart-rate samples — the one signal an Apple Watch records continuously while
it's worn and stops recording entirely when it comes off — and shows them on the timeline as
"Asleep or unknown" rather than counting them as estimated sitting time.

This is best-effort, and deliberately conservative in one direction:

- Only stretches *between* two heart-rate samples are considered — never the time before the
  first sample or after the last one of a day. Using Sitless without an Apple Watch means there
  are no heart-rate samples at all, so nothing is ever inferred and your day is classified exactly
  as it was before.
- The watch samples heart rate opportunistically, widening its cadence in Low Power Mode and
  through long stretches of stillness, so the silence threshold is set generously. The effect is
  that some genuinely off-wrist time is still counted as estimated sitting time, rather than
  worn-but-still time being wrongly written off as unmeasured.
- Sitless only ever knows that the watch wasn't being worn, never why. Charging, showering and
  simply forgetting it all look the same.

## Inactivity reminders — known limitation

Sitless can remind you to stand up after a period of sitting (Settings → Inactivity reminder). It's
implemented as a single rescheduling local notification: every time HealthKit reports new standing
activity, Sitless cancels the pending reminder and schedules a new one `interval` minutes after you
sat down. If you're currently asleep, in a workout, likely driving, or your watch
isn't on your wrist (inferred from heart-rate recency, using a more generous silence threshold
than the one above, because data reaching the iPhone from the watch can lag by minutes), the
reminder is delayed by a further 30 minutes. One that would land in quiet hours (22:00–08:00 by
default) moves to one interval after they end.

iOS and watchOS give apps no supported way to run code continuously in the background to re-check
these conditions in the final seconds before a notification fires, and HealthKit's background
delivery is itself best-effort — timing can be affected by Low Power Mode, Background App
Refresh settings, and general system state. Conditions are evaluated at the moment the reminder
is (re)scheduled, not at the moment it's about to appear, so:

- A reminder can occasionally appear later than its configured interval, since delivery of the
  triggering HealthKit update depends on the OS's background-delivery scheduler rather than a
  continuous timer.
- If you fall asleep, start a workout, or start driving between the last reschedule and the
  reminder's fire time, the reminder can still appear — Sitless re-evaluates these conditions on
  every new signal it receives, but it cannot guarantee a check happens in the exact instant
  before delivery.
- Workout detection relies on HealthKit's own workout samples, which are committed once a
  session finishes rather than exposed live to other apps; Sitless treats a workout as active
  from its recorded start through a short grace period after its recorded end.

This is the most reliable behavior available through Apple's public, supported APIs, without
resorting to unreliable continuous background polling, which Sitless deliberately avoids.
