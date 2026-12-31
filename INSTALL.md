# Putting Pip on your iPhone

No Xcode needed. GitHub builds the app; a small program on your computer installs it.

## 1. Build it

1. Open the repository on GitHub, then **Actions → iPhone app → Run workflow**.
2. When the run finishes, download **pulseband-iphone** from the bottom of its page and unzip it. You get `Pip.ipa`.

## 2. Install it

1. Install [Sideloadly](https://sideloadly.io) on your Mac or PC.
2. Connect the iPhone with a cable, open Sideloadly and drag `Pip.ipa` in.
3. Enter your Apple ID when it asks, and press Start.
4. On the iPhone: **Settings → General → VPN & Device Management → your Apple ID → Trust**.
5. If the app won't open, turn on **Settings → Privacy & Security → Developer Mode**, then restart the phone.

With a free Apple ID the app stops opening after 7 days. Install the same file again over the top, without deleting the app, so your data stays. [AltStore Classic](https://altstore.io) can renew it over Wi-Fi instead.

## 3. Connect the band

1. Close the WHOOP app, or turn off its Bluetooth permission: the band talks to one app at a time.
2. Open Pip and follow the pairing steps.
3. Don't update the band's firmware from the WHOOP app. A new version could stop this app from reading it.

## 4. The five body signals

They are on the **Health** page, under **Body signals**.

| Signal | What makes it work |
|---|---|
| Steps | A WHOOP 4.0 counts all day while it is connected to the iPhone. Keep Bluetooth on and don't force-quit the app; steps taken out of range can't be recovered. This uses more band battery; **All-day band steps** in Settings turns it off. For the gaps, turn on **Steps** in Settings and allow Motion access, and the iPhone fills them in. |
| Skin temperature | Wear the band overnight. After enough nights it shows how far you are from your own normal, not an absolute temperature. |
| Body age (estimate) | Add your age and sex, then record a few outdoor runs. It is a fitness-based estimate, not WHOOP Age. |
| Blood oxygen | Needs an oximeter or watch that saves to Apple Health, or a value you add there by hand. Then import it. |
| Blood pressure | Needs a cuff. Save the reading in Apple Health, by hand if the cuff can't, then import it. |

If the app can't see Apple Health after installing, the sideloading tool did not pass that permission on. Steps, skin temperature and body age don't need it.

---

Based on [OpenStrap Edge](https://github.com/OpenStrap/edge) (AGPL-3.0). Unofficial, not made or endorsed by OpenStrap or WHOOP, and not a medical device.

## Updates on the phone, without a computer

[SideStore](https://docs.sidestore.io/docs/installation/prerequisites) can show
each new version on the iPhone and install it with a tap. It needs a computer
once, to put SideStore itself on the phone.

1. Back up first: SideStore may install Pip as a second app, with its own
   empty data. Keep the old one until the new one has your data.
2. Set up SideStore as its own guide describes, with its VPN switched on.
3. In SideStore, open Sources, tap +, and add
   `https://raw.githubusercontent.com/k6ndgwhm5m-bit/pulseband/main/updates/source.json`
4. Install Pip from there. New versions then appear under My Apps.

For each release: upload the `.ipa` to a GitHub release whose tag does not start
with `v`, then run `tool/make_update_source.py` and push `updates/source.json`.

## Android

1. Download `Pip.apk` (with the band) or `PipTrainer.apk` (only the buddy) on the phone, from the repository's **Releases** page. They need Android 8 or newer and a 64-bit phone.
2. Open the file. Android asks once to allow installing apps from your browser; allow it, then press Install.

You can also build them: **Actions → Android app → Run workflow**. Without your own signing key each build is signed with a throwaway one, so Android refuses to install it over an older one. Make a backup in the app before you remove the old one.

## Pip Trainer on iPhone

The same steps as in part 2, with `PipTrainer.ipa`. It installs next to Pip. A free Apple ID allows three sideloaded apps at a time, and each has to be renewed after 7 days.

Chatting and talking need an AI model: choose one the first time you open the chat. The rest works without one.
