# Wonder Junction

*Puzzles that lead you to peace today and deeper wonder over time.*  
**Designed by ALIVE-NG**

Wonder Junction (`com.alive.wonderjunction`) is an offline-first, calm puzzle and reflection game built with Flutter. Players arrive without labels or pressure, explore short puzzle experiences shaped around everyday life, and optionally unlock deeper reflections, daily rhythms, and voluntary connection at their own pace.

---

## Core Experience

- **First Journey Onboarding (6 Scenes):** Shapes the initial journey around what matters to the player (peace, purpose, hope, relationships) without asking religious labels.
- **5 Progressive Station Lines:** `Arrivals` (20 handcrafted levels), `Crossroads`, `Lantern Line`, `Bridge Line`, and `Home Station` (with optional handoff to *Keepers of the Kingdom — Standing Strong in Today's Battle for Truth* via `KEEPERS_OF_KINGDOM_URL`).
- **3 Calm Puzzle Engines:**
  - **Path Matching** (`PathPuzzleEngine`)
  - **Word Assembly** (`WordAssemblyEngine`)
  - **Everyday Choice Scenarios** (`ScenarioChoiceEngine`)
- **Progressive Attribution & Reflection:** Early discovery stages (`Arrivals` & `Crossroads`) share thoughtful reflections with calm attribution (`A wise saying` / `The Good Book says`) without confronting players with chapter/translation labels; explicit references unlock naturally from `Lantern Line` onward.
- **Daily Devotionals & Grace Days:** Short daily check-ins protected by earned grace days (`Welcome back`, never punitive streak loss) and neutral local reminder prompts.
- **Privacy & Explicit Consent First:**
  - All progress stays local on-device (`SharedPreferences`) by default.
  - Optional **Save Your Journey** Appwrite account sync (`player_profiles`).
  - Optional follow-up contact (`ConsentSheet` on `Home Station`) with a **10-minute team response target**, triggered only when the user enters contact details, ticks explicit consent, and submits. Alerts notify the ALIVE-NG team via email and Appwrite Push (`followup_alert`).
  - One-tap **Stop contacting me** and **Delete my data** in Settings.
- **Voluntary Project Support:** Optional **Support this project** screen (`SupportProjectScreen`) with preset amounts (₦500, ₦1,000, ₦5,000) and custom amounts, persisted locally and synced to Appwrite (`donations`) via Paystack checkout (`WONDER_DONATION_URL`).
- **Accessibility:** `Quiet mode` (music/SFX mute) and `Reduce motion` toggles.

---

## Tech Stack

- **App:** Flutter + Dart (`flutter_riverpod`, `go_router`, `shared_preferences`, `audioplayers`, `flutter_svg`, `appwrite`, `url_launcher`)
- **Backend (`appwrite.config.json`):** Self-hosted Appwrite (`https://api.alivenigeria.org/v1`)
  - **TablesDB (`wonder_junction_db`):** `player_profiles`, `followup_requests`, `donations` (row-level security enabled)
  - **Appwrite Function (`followup_alert`):** Sends Resend email alerts and Appwrite Push notifications (`admins`, `directors`, `director_amtc`) when consented requests arrive.

---

## Local Setup & Scripts

### 1. Environment Variables
Copy `.env.example` to `.env` (never commit `.env`) and fill in your values:
```powershell
Copy-Item .env.example .env
```

### 2. Provision Appwrite Tables & Function
```powershell
node scripts/setup_appwrite.mjs
```

### 3. Run Analysis & Tests
```powershell
flutter pub get
flutter analyze
flutter test
```

### 4. Build Hardened Release Bundle (`.aab` / `.apk` / `web`)
Builds with R8 shrinking, Android `allowBackup="false"`, Dart symbol obfuscation (`--obfuscate --split-debug-info=build/symbols`), and an explicit allowlist of **public-only** `--dart-define` variables (never embedding API or Resend secret keys into client binaries):
```powershell
node scripts/build_release.mjs appbundle
```

> Release signing expects `android/key.properties` (gitignored) or `ANDROID_STORE_*` environment variables.

### 5. Upload to Google Play Console
Uses Google Play Android Publisher API v3 with `android/play-store-service-account.json` (gitignored) or `PLAY_STORE_SERVICE_ACCOUNT_PATH`:
```powershell
# Check track status
node scripts/upload_play_store_release.mjs beta --check

# Update Play Store listing details
node scripts/upload_play_store_release.mjs beta --update-listing

# Upload latest AAB to internal or beta track
node scripts/upload_play_store_release.mjs internal
node scripts/upload_play_store_release.mjs beta
```

---

## Project Layout

- `lib/app/` — Theme & `GoRouter` navigation
- `lib/core/` — Audio, haptics, local storage, reminders, Appwrite config & cloud sync
- `lib/features/` — Splash, First Journey onboarding, Junction map, Puzzle engines, Levels, Reflection cards, Daily devotionals, Settings, Follow-up consent, Home Station, and Project Support
- `assets/content/` — Stages config, onboarding scenes, daily devotionals, scripture corpus, and 20 `Arrivals` level specs
- `appwrite_functions/followupAlert/` — Appwrite Node 20 alert function
- `scripts/` — Appwrite provisioner, obfuscated release builder, and Google Play Console publisher
- `test/` — Widget & unit test suite

---

*Built by ALIVE-NG (`app@alivenigeria.org`)*
