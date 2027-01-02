# Privacy Policy — Edge / OpenStrap

_Last updated: December 29, 2026_

Edge ("the App") is an independent, open-source project. It is not affiliated
with, sponsored by, or endorsed by WHOOP, Inc.

**How the App is distributed**
There is currently one distribution channel: GitHub Releases. There is no App
Store or Play Store build of the App today, and nothing in this policy depends
on which channel you installed from. If that changes, this policy changes with
it.

**We do not collect your health data**
Your health information is processed and stored entirely on your device. We do
not upload it, we do not operate a backend that receives it, and we never see
it — *unless you explicitly switch on health data contribution, or separately
enable AI Coach or Health app integration, described below, which send specific
data to services you configure.*

Health data contribution is **off by default**, and it is off unless you turn
it on yourself in Settings › Privacy › "Contribute my health data". When it is
on, and only then, the App uploads a compressed copy of its **entire local
database** — every derived day and every raw sensor row from the band — at most
once a day, and only while you are on Wi-Fi and charging. It is used to improve
the App's algorithms. Our server keeps only the most recent copy per device.

You can switch it off at any time from the same row, and nothing further is
uploaded from that moment. The App will then tell you the date of the last
upload that did happen, because switching a thing off does not un-send what was
already sent.

Edge is open source, and this feature sits behind a compile-time flag
(`kHealthDataContributionEnabled`, see `lib/telemetry/health_uploader.dart`).
An independent developer can enable it in their *own*, separately-built copy
pointed at a backend of their own choosing. That is their software and their
responsibility; it is not covered by this policy.

**No diagnostics**
This build sends no crash reports, usage counts or performance data anywhere.

**Issue reports**
"Report an issue" builds a ZIP on your phone and hands it to the share sheet.
Nothing is uploaded; it goes only where you send it. The screen lists every
file in it. It holds no health data unless you switch on one of the two
database options, both off every time, or your screenshot shows some. The ZIP
is not encrypted.

**Update checks**
Because the App is distributed outside an app store, it can check our release
server for a newer version and for any urgent notice we need to show you. That
check is a plain request for a small file: it carries no health data, no
account and no identifier, but like any network request it discloses your IP
address (and therefore your approximate location) and the time you opened the
App. It runs when the App starts and when you bring it back to the foreground.
On iPhone the file is this project's public update list on GitHub
(raw.githubusercontent.com). If you tap Update, the App passes the download
link to SideStore, a separate app, which downloads and installs the new version.
Before that it saves a backup of your data in the App's folder on the phone,
visible in Files. The copy is not encrypted and is not sent anywhere.

You can turn it off in Settings › Privacy › "Check for updates", and then the
App makes no network request of its own accord at all, apart from the live
workout map, the share card's map and the weather lookup below if you leave
them on, and the exercise figures if you log
strength sets or open the component gallery. This check is on by default
because a sideloaded app has no store to tell you a security fix exists.

**Exercise figures**
When you log strength sets, the App downloads the 3D figure of those exercises
from exercises.openstrap.org, our file host on Cloudflare, and deletes the
figure of an exercise you have not logged for 30 days. The request names the
file, so it shows which exercise and which of the two bodies (male or female)
is asked for. It carries no account, no identifier, and none of your sets,
weights or dates. Like any network request it discloses your IP address.
Opening the component gallery also downloads its three sample figures, even if
you never logged a set. They stay while the App is running.

**Barcode lookup for food logging**
The food log can read a barcode with the camera and fill in the nutrition
figures for you. Doing that means asking a database, so it is **on by
default**: what leaves is a number the manufacturer printed on the packet, and
nothing about you goes with it. Turn it off and the scan stops asking anybody
anything.

- **What is sent is the barcode.** It goes to openfoodfacts.org, the free and
  open food database. Nothing about you, your meals, your health or your device
  goes with it. Like any network request it discloses your IP address to them.
- **Only when you scan.** There is no background lookup, no batch and no
  pre-fetch. One barcode, one request, and only because you pointed the camera
  at a packet.
- **A barcode you have scanned before is answered from your own phone.** The
  App keeps a local copy of what it has fetched, so re-scanning the same packet
  asks nobody anything.
- **The scanner reads digits and nothing else.** No photo is taken, stored or
  sent. Declining camera access leaves the rest of the food log working.
- **Everything still works with it off.** Typing the numbers off the pack was
  always the way in and still is.

You can turn it off at any time in Settings › Privacy › "Look barcodes up
online", and the App then makes no food-related network request at all.

Their data is contributed by the public, is licensed under the Open Database
License, and their own terms say it must not be used for medical purposes. So a
scanned figure is treated as something you typed rather than something the App
measured: anything that fails a basic plausibility check is left blank instead
of filled in, and every filled box is yours to edit before you save.

**Talking to your buddy (optional)**
You can speak to the AI buddy instead of typing.

- **Speech becomes text on the phone.** The App uses the phone's own speech
  recognition and requires it to work on the device. Where the phone cannot do
  that for your language, the App says so instead of sending the sound to Apple
  or Google. On Android this needs Android 12 or later.
- **When it listens.** Only after you tap Talk or the microphone, and in a spoken
  conversation again after each answer, until you stop it or say nothing. It
  stops when you leave the App.
- **What is kept and sent.** No sound is recorded or sent. The text is treated
  exactly like a question you typed: it is saved in the chat and goes to the
  model you chose for the coach.
- **The answer is read out** by the phone's own voice, on the phone. On Android,
  voices that need the internet are not used.

**Position check (optional)**
The buddy can use the camera to say how a squat or a plank looks.

- **Everything happens on the phone.** The phone finds where your joints are in
  the picture and the App compares their angles. No picture and no joint is sent
  anywhere.
- **On Android, Google's ML Kit does the finding.** Its model is inside the App
  and the pictures stay on the phone. ML Kit itself may contact Google now and
  then with figures about how it is running, such as the device model, the
  App's id and version, speed and errors. The App adds nothing to that and cannot
  switch it off. It is not used on the iPhone.
- **Nothing is kept.** No photo or video is taken, and neither the joints nor the
  repetitions are saved. The camera is on only while that screen is open.

**Body tests (optional)**
Timed balance, strength and flexibility tests use the same camera view.

- **Only the result is kept**, on the phone: which test, when, and one number
  such as 42 seconds. No photo, video or joint is saved, and none is sent.
  The numbers are part of a backup you make yourself, and are erased with the
  rest of the App's data.

**Pab Trainer (the separate trainer app)**
Pab Trainer is the buddy on its own. It has no band, no account and no health
records, and it sends no usage figures or crash reports of its own.

- **Your chat goes only to the model you choose**, when you send a question: the
  last lines of the chat, the buddy's name and personality, and your note. The
  key, or the ChatGPT or OpenRouter sign-in, works as described above.
- **The chat is kept on the phone**, the last 60 lines of it, until you start a
  new chat or remove the app.
- **Talking, the position check and body tests** work as described above,
  including what is said there about ML Kit on Android.

**Voice cues (optional)**
Spoken cues during workouts (rest, rest over and workout done) use a voice
pack that you download yourself. Nothing is bundled with the App and nothing is
downloaded until you ask.

- **What is fetched.** The list of available voices (a small JSON file) from
  voices.openstrap.org, and, when you pick one, that voice's pack (about 2 MB)
  or its short preview clip (about 20 KB). The pack is checked against the
  checksum in the list before it is unpacked.
- **When.** Only when you open the voice settings, refresh the list, preview a
  voice or install one. There is no background download and no check at start-up.
- **What is sent.** Nothing about you. Like any HTTPS request it discloses your
  IP address to the server, which is run on Cloudflare. The App sends no account,
  device or health identifier with it.
- **Where it lives.** An installed pack is stored on the phone and the App plays
  it locally. Removing a voice deletes its files. A preview you played is kept in
  the phone's temporary storage, which the system can clear, and is not deleted
  when you remove a voice. The last list is kept on the phone so the screen
  still opens offline.

**Weather and air**
With "Weather and air" on in Profile › Connections, the AI Coach can
look up the weather, air quality and pollen around your days, to check whether
something outside might explain a rough night or a low HRV. The App also uses it
for a line on outdoor workout summaries, and for a screen in Health that
compares your nights after bad-air days with your nights after clean ones.

- **On by default**, and it needs location permission. The App asks for that the
  first time a lookup needs your current location. Say no and those lookups
  send nothing; a workout with a saved route still uses its own start point.
- **Only three things start a lookup.** The AI Coach, during a conversation you
  are having with it, deciding it needs the weather; opening the summary of an
  outdoor workout that has a route and is less than 92 days old, which adds a
  line when it was hot or high or the air was poor; and opening "Air and your
  nights" in Health, which asks for the air quality of the last 92 days. There
  is no background lookup and no schedule.
- **What is sent is a rounded location.** The App takes one coarse location
  reading on your phone, rounds it to one decimal place (about 11 km) and sends
  only that and a number of past days to Open-Meteo (open-meteo.com), a free
  weather service that needs no account or key. Nothing about you, your health
  or your device goes with it. Like any network request it discloses your IP
  address to them. For the workout line it is the route's start point, rounded
  the same way, and how many days ago the workout was. The route itself, the
  heart rate and everything else stay on the phone. "Air and your nights" sends
  the rounded location and the number of days, and compares the answer with your
  nights on the phone.
- **The coach's answer goes to your AI Coach provider.** The daily weather
  figures are handed to the coach, so they reach the AI provider you configured, like any
  other coach reply. Your coordinates are not included.
- **For the coach, they stay in that conversation.** The figures become part of
  the chat, so they are saved with it on your phone and sent to your AI Coach
  provider again with later messages in the same conversation, like anything
  else said in it.
- **The workout line stays on the summary.** It is not given to the coach and
  not saved: opening that summary again looks it up again.
- **"Air and your nights" stays on its screen.** It is not given to the coach
  and not saved: opening it again looks it up again.

Turn it off in the same place and the App makes no weather request at all.
Weather data by Open-Meteo.com (CC BY 4.0).

**Location and workout routes**
If you record a run, ride or walk, the App uses your device's location to draw
that workout's route. This is the most sensitive permission the App asks for,
so to be specific about it:

- **Only during a workout, or for a weather lookup.** Location
  is read while a run, ride or walk is actively recording, and it stops the
  moment you finish. The one other read is the weather lookup described under
  "Weather and air" above: on by default, one coarse reading, only while you
  are using the AI Coach or when you open "Air and your nights". The heat and
  air line on a workout summary reads no new location, it uses the start point
  already saved in that workout's route. The App never reads your location in the background at any other time.
- **We never ask for "always" access.** The App requests *while-in-use*
  location only. Recording does continue while your screen is locked or you
  switch apps — otherwise a workout would stop being recorded the moment you
  put your phone in your pocket — but that is scoped to the active workout, not
  a standing permission to follow you.
- **It is visible while it happens.** On iOS the system's blue location
  indicator is shown for the whole time the App is reading location in the
  background. On Android the workout runs as a foreground service with a
  visible, persistent notification.
- **The App never sends your routes anywhere.** A route is written to a local
  database table on your phone and nowhere else. One thing taken from it is
  the start point, rounded to about 11 km, which goes to the weather service
  when "Weather and air" is on and you open that workout. The live
  map and the share card's map also ask a tile host for the tiles covering the
  map view, which shows roughly where the route is; the route itself is not
  sent. We do not upload it, it is not
  included in anonymous diagnostics, and it is not sent to your AI Coach
  provider — the coach is technically prevented from reading route data, not
  merely asked not to.
- **The live workout map asks a tile host for tiles.** "Live map" is on by default. While a workout with a
  route is running and it is on in Settings, the live screen asks CARTO
  (a map tile host, using OpenStreetMap data) for the tiles covering
  the map view. Until you pan or zoom, the view fits the whole route as it grows, so it can cover
  the whole route, not only where you are. CARTO sees the tile coordinates, so
  roughly which area the view covers,
  and the details every web request carries: your IP address and the App's
  user-agent. Your route is not sent. Turn off "Live map" and the live screen
  draws the route on its own with no request.
- **The share card's real map asks the same host.** The "Draw
  the real map" option on the share card asks CARTO for the tiles covering the
  route you are sharing, with the same tile coordinates, IP address and
  user-agent visible to it. It is on by default, and the tiles are fetched
  when you open the share screen. Switch it off there and the card draws the
  route on its own with no request. The route itself is not sent. Elsewhere a route is drawn on your phone from your own
  points, against no basemap.
- **The exceptions are the ones you start.** If you tap Share on a workout, the
  image you are shown includes a picture of your route, and whatever you send it
  to receives it. If you are signed in to intervals.icu and tap upload on a
  workout, the TCX file it sends includes the route. Either is your choice, you
  start it, and it goes where you send it — not to us.
- **You can delete it.** Deleting a workout deletes its route with it, and
  uninstalling the App removes all of it immediately.

You can decline or revoke location access at any time in your device settings.
The App still records the workout — heart rate, duration, strain and the rest —
it simply has no map for it.

**Optional, user-initiated integrations**
If you choose to enable them, the App can also send data to services *you*
configure:
- **AI Coach** — if you enable this feature and supply your own API key,
  summaries of your data are sent to the AI provider you configure (by
  default, OpenAI) to generate coaching responses, together with the name and
  personality you gave your AI buddy, if any. Off by default and
  requires your own API key, or signing in with ChatGPT (Plus or Pro), in
  which case the same data goes to OpenAI under your ChatGPT account and your
  ChatGPT data controls, including model-training settings, may apply to it.
  Check them in ChatGPT settings. The sign-in tokens are kept in the device
  keychain/keystore and sent only to OpenAI. If you choose the Messages
  (Anthropic) API, the same coach requests, and the model list when you tap
  List models, go to the Messages endpoint at the address you entered, with
  your key sent to that address only.
- **Health app integration** — if you enable it, the App can write derived
  daily metrics to Apple Health or Google Health Connect, which are controlled
  by your device's own OS-level health app, not by us. The App can also *read*
  from that same health app when you tap an import — your height, weight, date
  of birth and sex, your resting heart rate, blood pressure, blood glucose,
  body temperature and (on iPhone) blood oxygen readings, and your workouts and their routes. On iPhone,
  a separate button reads the history the WHOOP app saved there: sleep, resting
  heart rate, breathing rate, blood oxygen and workouts. Every import
  is something you start by hand, never a background sync, and what it reads
  stays on your device: reading from your health app sends nothing anywhere.
- **OpenRouter sign-in** — you can sign in at openrouter.ai instead of pasting
  an AI Coach key. The sign-in happens in your browser; OpenRouter hands the App
  a key for your own OpenRouter account, which is kept in the device
  keychain/keystore and sent only to OpenRouter. Coach requests then go to
  OpenRouter like any other provider you configure.
- **intervals.icu** — if you sign in (with an API key or the intervals.icu
  sign-in), the App sends your daily resting heart rate, HRV, sleep duration,
  readiness, SpO2, respiration and steps for the last two days to your
  intervals.icu account, after an analysis, about once an hour at most while the App stays open
  (closing and reopening it can send sooner). A figure a
  day doesn't have is left out. This runs on its own once you are signed in;
  "Stop sending automatically" in Profile › Connections turns it off, and
  signing out removes the credential from the device. A single workout is sent
  only when you tap upload on it, as a TCX file with its times, heart rate and,
  if it has one, its route. The credential is kept in the device
  keychain/keystore and sent only to intervals.icu.
- **Philips Hue** — the App talks to your Hue bridge over your local network to
  set wake-up light schedules, with the bridge's certificate pinned the first
  time. No cloud account. To find the bridge the App can ask Philips' discovery
  service (discovery.meethue.com), which sees your IP address and answers with
  the bridge addresses on your network; you can type the bridge address in
  instead.
- **Calendar** — if you switch it on, the AI Coach can read event titles,
  times and the name of the calendar each one is in from the calendars already on your phone, to weigh tomorrow's plans
  against your recovery, and add an event you approve. Those details reach your
  AI Coach provider like any other coach input. The App asks for calendar
  access when you turn it on.
- **Strava** — there is no Strava connection. Sharing a workout to Strava saves
  a GPX file and opens Strava's own upload page in your browser, where you pick
  the file. The App sends nothing to Strava.

**What we don't do**
We do not sell your data. We do not send your health data to WHOOP, Inc. or
any advertising network. We do not require a WHOOP account or credentials to
use the App. We do not operate a backend that stores your health data, except an issue
report you choose to send with your database attached (see Issue reports).

**Your controls**
These are rows in Settings (Live map is under App, the rest are under Privacy)
unless another place is named, and each takes effect the moment you tap it:
- **Crash reports** — off by default; turning it off stops any further
  collection immediately.
- **Contribute my health data** — off by default; turning it off stops any
  further upload immediately, and the App tells you when the last one was.
- **Check for updates** — turning it off stops the update request. The
  live workout map is separate, see "Live map".
- **Live map** (Settings › App) — on by default; turning it off stops the live screen asking
  for map tiles, and it draws the route on its own.
- **Weather and air** (Profile › Connections) — on by default; turning it off
  stops every weather and air request.
- **The share card's map** ("Draw the real map", on the share screen) — on by
  default; turning it off stops the card asking for map tiles.
- **Look barcodes up online** — on by default; turning it off stops any
  further lookup immediately, and the food log keeps working by hand.

You can also disable AI Coach or Health app integration at any time in Settings
if you'd previously turned them on.

**Getting your data out, and deleting it**
Settings › Your data exports everything the App holds: the complete database
(your data and settings) as a single file, optionally locked with a passphrase;
your derived days, workouts, sleep, journal, lab results, meals, medication,
habits, breathing sessions and logged sets as spreadsheets, for all dates or a
range you choose; or your settings alone. Settings never include passwords, AI
keys or band pairing keys. On Android you choose where the file is saved; it is
written there by the system's own file picker. OpenStrap does not upload it; the storage you pick controls where it lives and whether it syncs. The same
screen can take a scheduled local copy, and restore one.

Settings › "Reset all data" deletes everything on the device: every table in
the database, every preference, any AI key you stored, the home-screen widget's
copy of your numbers, and every scheduled reminder. The dialog lists what it
covers. It is not reversible and the band cannot re-send history it has already
handed over, so export first if you want a copy.

On iPhone, if the App and its widgets cannot use their shared storage (this
happens when the App is signed with a free Apple ID), the App keeps the numbers
the widgets show in the iPhone's keychain as well. That copy stays on this
iPhone and is not sent anywhere. iOS can keep keychain items after an app is
uninstalled, so use "Reset all data" first to blank it.

Uninstalling the App deletes all of your locally stored data immediately.
That's the whole picture *unless* you had separately enabled one of the
optional integrations above — in that case, uninstalling stops the App from
sending anything further, but does not reach back and delete data already
sent:
- Data already sent to your configured AI Coach provider (e.g. OpenAI) is
  retained and governed by that provider's own policies, not by us.
- Metrics already written to Apple Health or Google Health Connect are
  retained and governed by that platform's own data controls, not by us —
  manage or delete them from that app directly.

**Children**
This App is not directed to children under 13 (or the relevant age of digital
consent in your jurisdiction) and we do not knowingly collect data from them.

**Changes**
We may update this policy; material changes will be reflected here with an
updated date.

**Contact**
Questions about this policy: abdulsaheel81@gmail.com.
