<p align="center">
  <img src="assets/icon.png" alt="QWatch" width="76" />
</p>

<h1 align="center">QWatch</h1>

> **Warning:** Flashing custom watch faces and sending Bluetooth commands to your watch carries a risk of soft-bricking or bricking your device. This is an unofficial app not affiliated with QCY or Shenzhen Hele Electronics. Everything is provided as-is — use at your own risk; I am not responsible for any damage to your watch.

Unofficial Android companion app and watch face editor for QCY smartwatches. Free, ad-free, and works locally over Bluetooth LE without an account.

## Download

Install from Google Play or build it from source.

**Google Play (Closed Testing):**
1. Join the tester group: https://groups.google.com/g/ivoapps
2. Opt in here: https://play.google.com/apps/testing/com.grinch.qwatch
3. Download from Google Play: https://play.google.com/store/apps/details?id=com.grinch.qwatch

**Build from source:**
```bash
git clone https://github.com/user-grinch/QWatch.git
cd QWatch
flutter pub get
flutter run
```

## Screenshots

| Gallery | Editor | Search |
| --- | --- | --- |
| ![Gallery](assets/screenshots/01-gallery.png) | ![Editor](assets/screenshots/02-studio.png) | ![Search](assets/screenshots/03-search.png) |

| Health | Workouts | Settings |
| --- | --- | --- |
| ![Health](assets/screenshots/04-health.png) | ![Workouts](assets/screenshots/05-workouts.png) | ![Settings](assets/screenshots/06-settings.png) |

## What it does

- 104+ digital and analog watch faces, plus `.bin` file flashing over Bluetooth LE
- Watch face editor: drag widgets on the preview, custom colors, hand styles, dial rings, backdrops, or your own photo
- Syncs steps, calories, distance, heart rate, SpO2, stress, sleep stages, and 100+ workout modes
- Export health and workout data to CSV, JSON, GPX, or TCX
- Watch settings: time sync, weather, brightness, vibration, AOD, raise-to-wake, DND, Find Watch
- Follows Android Material You colors (light & dark)

## Supported watches

Works with QCY S1–S15 models over Bluetooth LE:
GTC (S1), GTS (S2), GT2 (S3), GTR (S4), GS2 (S5), GS (S6), GT / Active GT (S7), GT S8 / Active GX (S8), Urban GS (S9), Elite (S11), Track S12, and GTS2 (S15).

## Credits & License

- Built on [DhrubaDC1/qcywatch](https://github.com/DhrubaDC1/qcywatch) (MIT) for the initial QCY BLE protocol and watch face format work.
- Licensed under [GPL-3.0](LICENSE).
- Privacy policy: https://ivostudio.pages.dev/privacy.html
