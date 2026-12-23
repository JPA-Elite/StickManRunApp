# StickManRunApp — Stickman Run (Flutter)

A custom-built 2D endless-runner game for Android, iOS, desktop, and web, built with Flutter. You play a stickman sprinting through themed levels, jumping/crawling/smashing through obstacles, collecting coins, chaining combos, and unlocking skills. All progress (coins, skills, scores, streaks, settings) persists locally on-device via `SharedPreferences` — no account, no server.

> Note: this repository also contains a legacy local-first note-taking module under `lib/screens/`, `lib/models/`, `lib/data/`, `lib/services/`, `lib/state/`, `lib/widgets/`. It is **not** launched by the current entry point — `lib/main.dart` launches the game (`StickmanRunApp`) exclusively.

- **Repo:** https://github.com/JPA-Elite/StickManRunApp
- **App ID (Android):** `com.stickmanrun.app`
- **Package name (Dart):** `flutter_app`
- **Orientation:** landscape-only, immersive full-screen

---

## Table of Contents

- [Gameplay Overview](#gameplay-overview)
- [Features](#features)
- [Levels](#levels)
- [Obstacles](#obstacles)
- [Pickups & Power-Ups](#pickups--power-ups)
- [Controls](#controls)
- [Skills (Upgradeable)](#skills-upgradeable)
- [Legendary Skills](#legendary-skills)
- [Economy, Shop & Progression](#economy-shop--progression)
- [Daily Streak & Daily Missions](#daily-streak--daily-missions)
- [Ranks & Score History](#ranks--score-history)
- [Settings & Customization](#settings--customization)
- [Audio](#audio)
- [Tech Stack](#tech-stack)
- [Project Structure](#project-structure)
- [Architecture](#architecture)
- [Persistence / Storage Model](#persistence--storage-model)
- [Getting Started](#getting-started)
- [Running Tests](#running-tests)
- [Building a Release APK](#building-a-release-apk)
- [Troubleshooting](#troubleshooting)
- [Contributing](#contributing)
- [License](#license)
- [Acknowledgements](#acknowledgements)

---

## Gameplay Overview

- Auto-scrolling runner: the world scrolls left; the stickman holds a fixed screen-x position.
- Survive as long as possible: each hit drains life (0–100). At 0 life the run ends (`GameStatus.gameOver`).
- Score by covering distance, collecting coins, grabbing power-ups, and smashing obstacles (combo multipliers apply).
- Speed ramps up as you collect coins (`speedMultiplierPerCoin`), so runs get progressively harder.
- Pause anytime mid-run (pause card with resume / restart / quit). Quitting records the run to score history.

Core run loop (`StickmanRunEngine` → `StickmanRunSnapshot` → `StickmanRunPainter`):

1. `StickmanRunEngine.step(dt)` advances physics, scrolling, spawning, collisions, skills, and timers.
2. It emits an immutable `StickmanRunSnapshot` each tick.
3. `StickmanRunScreen` (60fps `AnimationController`) feeds the snapshot to `StickmanRunPainter` (`CustomPainter`) for rendering.

---

## Features

- **6 levels:** 5 hand-tuned themed levels + 1 endless RANDOM mixer (see [Levels](#levels)).
- **10 obstacle types** with distinct art + behavior: spikes, cacti, rolling rocks, drones, lasers, bats, stalagmites, fire jets, fireballs, pendulum mines.
- **4 pickup types:** coins, shield, magnet, heals (+25 / +50).
- **3 core actions:** Jump, Crawl, Smash (attack) — via on-screen buttons or swipe/tap gestures.
- **Combo system:** consecutive smashes without taking a hit build a score multiplier (with SFX + UI feedback).
- **12 upgradeable skills** (5 tiers each), always active once owned — magnet range, heal efficiency, smash cooldown, coin value, stamina, combo ramp, perfect landing, rebound, shield charge, overdrive, coin streak, iron fist (attack power).
- **5 legendary skills** triggered by input combos / holds: Auto-Strike, Time Rewind, Road Sweep, Tempest, Gold Rush — each upgradeable over 5 tiers.
- **Coin economy + shop:** earn coins in runs, claim a one-time 20,000-coin welcome bonus, browse coin packs (peso-priced packs are currently placeholder / "coming soon").
- **Daily streak + daily missions** with persistent progress and rewards.
- **Ranks:** ROOKIE → LEGEND across lifetime score, with a cinematic LEVEL UP celebration + fanfare on tier-up. Each rank adds +50 attack power (ROOKIE 150, RUNNER 200, SPRINTER 250, DASHER 300, ACROBAT 350, LEGEND 400).
- **Score history:** per-level bests + run log, lifetime accumulated score.
- **Profile page:** avatar, rank, progress bar, lifetime stats, current attack power and rank bonus.
- **Full settings:** Easy/Normal/Hard difficulty, stickman color, coin size, high-contrast mode, buttons vs. gestures, vibration, music/SFX toggles + volumes, draggable + resizable on-screen buttons.
- **Rich audio:** per-level looping music themes + menu theme (MP3 with OGG fallback), 22 one-shot SFX via in-memory SoLoud voices, web-autoplay-safe (starts after first user interaction), lifecycle-aware pause/resume.
- **Haptics:** vibration on smash and on damage (when enabled in settings).
- **Custom art:** sprite-frame stickman (run / attack / crawl cycles), themed parallax backgrounds, cinematic menu backdrop, theme-transition cinematics in endless mode.
- **How-to-play guide** built into the app (`StickmanGuideScreen`): obstacle health, legendary combos, and a REPLAY TUTORIAL button that returns to the guide when the tutorial is closed or done (a paused run underneath resumes when the guide closes).

---

## Levels

Defined in `lib/game/engine/level_config.dart` (`LevelConfig.all()`). Each level sets scroll speed, gravity, jump velocity, spawn cadence, coin/power-up chances, obstacle mix, and color theme.

| # | Name | Speed | Gravity | Jump | Spawn every | Coin / Power-up chance | Feel |
|---|------|------:|--------:|-----:|------------:|------------------------|------|
| 1 | FOREST | 280 | 2600 | −760 | 1.05s | 75% / 8% | Casual intro: spikes, cacti, stalagmites; occasional bats/drones, rolling rocks |
| 2 | DESERT | 330 | 2700 | −780 | 0.98s | 70% / 10% | Faster; cacti/spikes/pendulum mines + rolling rocks, lasers appear |
| 3 | NIGHT CITY | 370 | 2800 | −800 | 0.92s | 78% / 11% | Aerial threats: drones, lasers, bats + fire jets |
| 4 | DARK CAVE | 410 | 2920 | −820 | 0.86s | 72% / 12% | Tight gaps: stalagmites, pendulum mines + fireballs |
| 5 | VOLCANO | 460 | 3050 | −840 | 0.80s | 74% / 13% | Extreme: fire jets, fireballs, spikes, rolling rocks |
| 6 | RANDOM (endless) | 500 | 3150 | −860 | 0.72s | 80% / 15% | Nightmare mixer: **all 10 obstacle types**, theme palette rotates every 500m with a cinematic transition |

Difficulty labels shown on the level carousel: CASUAL / EASY / MEDIUM / HARD / EXTREME / NIGHTMARE.

Global difficulty (`GameDifficulty` in `lib/game/settings/game_settings.dart`) scales every level:

| Preset | Speed | Spawn gap | Power-ups | Coins |
|--------|------:|----------:|----------:|------:|
| EASY | ×0.85 | ×1.25 (wider) | ×1.30 | ×1.10 |
| NORMAL | ×1.00 | ×1.00 | ×1.00 | ×1.00 |
| HARD | ×1.15 | ×0.80 (tighter) | ×0.75 | ×0.90 |

---

## Obstacles

Declared in `lib/game/engine/entities.dart` (`ObstacleType`). All are immutable value objects with `collisionRect()` (slightly inset to feel fair) and `copyWith()` for per-tick movement.

| Obstacle | Health | Typical levels | Notes |
|----------|-------:|----------------|-------|
| Rolling rock | 360 | 1, 2, 5, 6 | Large ground boulder |
| Pendulum mine | 330 | 2, 4, 5, 6 | Swinging (animated `rotation`) hazard |
| Stalagmite | 300 | 1, 4, 6 | Cave ground spike |
| Cactus | 270 | 1, 2, 3, 6 | Desert/forest ground hazard |
| Laser | 230 | 2, 3, 5, 6 | Tech barrier (often aerial) |
| Fireball | 200 | 4, 5, 6 | Bobbing (`phase`-animated) fire projectile |
| Drone | 170 | 1, 3, 4, 5, 6 | Flying; time your jump or crawl |
| Bat | 150 | 1, 3, 4, 6 | Flying cave/city pest |
| Fire jet | 120 | 3, 5, 6 | Volcano flame vent |
| Spike | 100 | 1, 2, 3, 4, 5, 6 | Ground hazard; jump over it |

**Obstacle health:** every obstacle has HP. A hit deals the player's attack power (base 150 + rank bonus + skill bonuses). If HP reaches 0 the obstacle breaks with the smash debris effect. If HP remains, the obstacle is knocked back to the far right edge while tumbling realistically, lands off screen upright and comes in again from the right (so it must be hit again), shows cracks and a health bar (the bar only appears after the obstacle takes damage), and a damage number pops at the impact point. Hits add a short camera shake and (for legendary hits) a short slow motion, without a pause or freeze. The Stickman Guide lists the health of every obstacle.

Spawn logic: weighted `ObstacleSpawnRule`s per level with a `ruleOrder` rotation; gaps get slight random variation so patterns never feel robotic.

---

## Pickups & Power-Ups

| Pickup | Effect |
|--------|--------|
| Coin | +score (base 10 × `coinValueMult` × combo), +1 coin to wallet; streaks trigger effects with Coin Streak skill |
| Shield (`PowerUpType.shield`) | Absorbs the next hit while active (timed, `shieldRemainingSec`) |
| Magnet (`PowerUpType.magnet`) | Pulls nearby coins to the player (range/duration boosted by Coin Magnet skill) |
| Heal +25 / +50 | Restores life (boosted by Heal Efficiency skill); green heal-flash overlay plays |

Coins also feed the speed ramp — every coin slightly increases scroll speed, so greed = danger.

---

## Controls

Two schemes (`ControlScheme` in settings; switch anytime in Settings). Fresh installs start in **GESTURES**; a previously saved BUTTONS choice is kept:

| Scheme | Jump | Crawl | Smash / Attack | Notes |
|--------|------|-------|----------------|-------|
| **GESTURES** (default) | Swipe up / tap upper area | Swipe down / hold lower area | Tap attack zone | Includes a touch-trail effect; no buttons on screen |
| **BUTTONS** | JUMP button (bottom-right) | CRAWL button (bottom-right) | SMASH button (bottom-left) | Buttons are draggable to any position and individually resizable (0.5×–2.05×) via the Button Customize screen |

Legendary skills reuse the same inputs as combos (e.g. jump·jump·attack) or a screen-hold (Time Rewind). Keyboard Enter / pointer taps also count as "user interaction" to unlock web audio autoplay.

Other run controls: pause button (top corner), mute shortcut, restart confirmation, quit-to-menu (records score).

---

## Skills (Upgradeable)

Defined in `lib/game/settings/skill_defs.dart`. One-time coin purchases per tier, 5 tiers each (50 / 150 / 350 / 700 / 1200 coins). **All owned skills are always active — no loadout step.**

| Skill | What it does | Scaling |
|-------|--------------|---------|
| COIN MAGNET ◆ | Bigger magnet pull range + longer duration | +15% range / +20% duration per tier |
| HEAL EFFICIENCY ✚ | Stronger heals + higher starting HP | +5 HP per heal per tier; start life 90 → 100 |
| SMASH MASTERY ☊ | Shorter smash cooldown + attack power | 0.50s → ~0.30s at max; +25 attack/tier |
| IRON FIST ⚔ | Raises attack power | +25 attack per tier (max +125) |
| COIN BARON ◈ | Every coin/score worth more | +10% coin value, +6% score per tier |
| ENDLESS STAMINA ∞ | Slower endless speed ramp + start grace | −10% ramp per tier; +1s grace per tier |
| COMBO RAMP ✖ | Higher combo cap, longer window, bigger max multiplier + attack power | Cap 2→7; window 2.0s +0.6s/tier; +15 attack/tier |
| PERFECT LANDING ⇓ | Clean-jump landing grants a speed burst | +70 px/s per tier, ~0.8–1.3s |
| REBOUND ↻ | Longer post-hit invulnerability + attack power | +0.2s grace per tier (base 0.5s); +10 attack/tier |
| SHIELD CHARGE ◉ | Regenerates shield charge over distance | Every ~300m → ~100m at max; +3.0 charge/tier |
| OVERDRIVE ⚡ | Brief invulnerability after each smash + attack power | 0.5s +0.3s per tier; +15 attack/tier |
| COIN STREAK ♢ | Coin streaks trigger magnet bursts | Every 100 → 25 coins; burst 2.0s +0.4s/tier |

Wallet, owned tiers, and legendary unlocks are owned by `SkillController` (persisted, `ChangeNotifier`).

---

## Legendary Skills

Defined in `lib/game/settings/legendary_defs.dart`. One-time expensive purchases (6000–9000 coins), then 5 upgrade tiers each (100 / 200 / 300 / 400 / 500 coins; pricier skills add +50/step after the first). Triggered by input combos — practice them in the Skills screen / guide.

| Legendary | Cost | Trigger combo | Effect | Base window / cooldown |
|-----------|-----:|---------------|--------|------------------------|
| AUTO-STRIKE ★ | 9000 | jump · jump · attack | Stickman auto-smashes oncoming obstacles | 5s (+1.0s/tier) / 20s (−2s/tier) |
| TIME REWIND ⟲ | 9000 | hold ⟲ to rewind | World scrolls backward (culled obstacles/coins/power-ups are restored); on release a temporal shockwave blasts nearby obstacles | 3s (+0.5s/tier) / 20s (−2s/tier) |
| ROAD SWEEP ☄ | 8000 | attack · jump · jump | Fireballs rain from the sky, wiping obstacles off the road (explosion rings + screen shake) | 3s (+0.5s/tier) / 20s (−2s/tier) |
| TEMPEST ⚡ | 7000 | jump · attack · jump | Invincible + world slows; lightning strikes nearby obstacles | 4s (+0.5s/tier) / 20s (−2s/tier) |
| GOLD RUSH ◈ | 6000 | attack · attack · jump | Converts on-screen obstacles into bursts of coins | 5s (+0.5s/tier) / 20s (−2s/tier) |

Cooldowns never drop below 8s. Legendary hits deal player attack power × the tier multiplier (`damageMult`): AUTO-STRIKE/TEMPEST ×1.15 per tier, ROAD SWEEP/TIME REWIND ×1.20, GOLD RUSH ×1.25. Survivors are knocked back to the far right edge; obstacles at 0 HP break (GOLD RUSH turns them into coins).

---

## Economy, Shop & Progression

- **Earn:** coins collected in-run go to the persistent wallet (`SkillController.wallet`).
- **Spend:** skills + legendary purchases/upgrades debit the wallet.
- **Welcome bonus:** one-time claimable **20,000 coins** (`ShopController.claimBonus()`, persisted so it can only be claimed once).
- **Coin packs:** 5,000/₱100 up to 1,000,000/₱650 — currently a **placeholder** ("coming soon", not wired to any payment provider).
- **Persistence:** wallet, skill tiers, legendary ownership/tiers, bonus-claimed flag all survive restarts.

---

## Daily Streak & Daily Missions

- **Daily Streak** (`DailyStreakController` + `DailyStreakScreen`): open/play each day to extend the streak; streak state persists across launches; local-fire icon in the home header.
- **Daily Missions** (`DailyMissionController`): rotating objectives (e.g. distance / coins / smashes) with rewards; progress resets daily.
- Both are local-only (no server, no push).

---

## Ranks & Score History

- **Ranks** (`lib/game/settings/rank.dart`): lifetime accumulated score maps to tiers every 10,000 pts: ROOKIE (L1) → RUNNER → SPRINTER → DASHER → ACROBAT → LEGEND (L6 max).
- Home header shows avatar + `RANK LV n` + neon progress bar + `total / nextMilestone`.
- On tier-up (detected when returning to the level-select home), a cinematic **LEVEL UP** overlay plays: gold bloom + confetti + `level_complete` fanfare; tap to dismiss.
- **Score history** (`ScoreHistoryController` + `ScoreHistoryScreen`): per-level bests, run log, and lifetime accumulated score (survives clearing the visible log).

---

## Settings & Customization

`SettingsController` + `lib/game/ui/settings_screen.dart` (+ `button_customize_screen.dart`):

- Difficulty: EASY / NORMAL / HARD
- Stickman color (tints sprites + avatar)
- Coin size: SMALL / MEDIUM / LARGE (visual + collision radius)
- High-contrast mode (readability)
- Control scheme: GESTURES (default) / BUTTONS
- Vibrations on/off (smash + hit haptics via `lib/game/ui/haptics.dart`)
- Music on/off + volume (0–1), SFX on/off + volume (0–1); header speaker button flips both together
- Button layout: drag SMASH / JUMP / CRAWL anywhere; per-button scale sliders
- All settings persist via `SharedPreferences` and apply live (difficulty re-tunes the engine on next run; audio applies instantly).

---

## Audio

`lib/game/audio/` — `AudioController` owns one looping music player (`audioplayers`, good for long streams) + in-memory one-shot SFX voices (`flutter_soloud`: one native call per play, polyphonic).

- **Music** (`assets/audio/music/`): `menu_theme` + per-level `gameplay_forest / desert / nightcity / cave / volcano`. MP3 is primary (universal: Android/iOS/web); OGG kept as fallback. Requests are ref-counted (`requestMenuMusic` / `enterGameplay` / `exitGameplay`) with fade transitions.
- **SFX** (`assets/audio/sfx/`, 22 WAVs): `jump, crawl, smash, smash_ready, coin_collect, coin_streak, powerup_shield, powerup_magnet, heal, hit, game_over, level_complete, theme_transition, combo_increase, legendary_* (×5), button_click, menu_open, menu_close`.
- SFX are preloaded after the first frame so gameplay never hits disk.
- Web-safe: music waits for the first pointer/key interaction (autoplay policy). App pause/hide pauses music; resume restores it (desktop focus-flicker guarded — only mobile/web treat `inactive` as background).

---

## Tech Stack

| Layer | Choice |
|-------|--------|
| Framework | Flutter 3.44.8 / Dart 3.12.2 (SDK constraint `^3.11.5`) |
| Game engine | Hand-rolled 2D engine — no Flame/Forge2D (`lib/game/engine/`) |
| Rendering | `CustomPainter` (`StickmanRunPainter`), `AnimationController` game loop, `LayoutBuilder`-responsive |
| State | `ChangeNotifier` controllers (`Settings`, `Skill`, `Shop`, `ScoreHistory`, `DailyStreak`, `DailyMission`); engine→UI via immutable snapshots |
| Persistence | `shared_preferences ^2.3.0` |
| Music | `audioplayers ^6.1.0` (looping streams) |
| SFX | `flutter_soloud ^4.1.7` (in-memory polyphonic voices) |
| Lint | `flutter_lints ^6.0.0` |
| Test | `flutter_test` (unit + widget + audio-harness tests) |
| Platforms | Android (`com.stickmanrun.app`), iOS, Web, Windows, macOS, Linux |

---

## Project Structure

```
lib/
├── main.dart                    # Entry: landscape lock, immersive mode, load controllers, run StickmanRunApp
├── game/
│   ├── app/
│   │   └── stickman_run_app.dart     # MaterialApp, landing → level carousel, header, rank, celebrations
│   ├── engine/
│   │   ├── entities.dart             # @immutable Obstacle/Coin/PowerUp/Stickman/RectF + effects
│   │   ├── level_config.dart         # LevelVisuals/Tuning/SpawnRule/LevelConfig.all() (6 levels)
│   │   └── stickman_run_engine.dart  # Physics, scrolling, spawning, collisions, skills, combos (~2100 lines)
│   ├── ui/
│   │   ├── stickman_run_screen.dart  # Run screen: loop, input, sprites, HUD, pause, results
│   │   ├── stickman_run_painter.dart # All world/character rendering
│   │   ├── menu_backdrop.dart        # Animated cinematic menu background
│   │   ├── skills_screen.dart        # Skills + legendary store (combos, tiers, prices)
│   │   ├── shop_screen.dart          # Wallet, welcome bonus, coin packs (placeholder)
│   │   ├── settings_screen.dart      # Difficulty, visuals, controls, audio, vibrations
│   │   ├── button_customize_screen.dart # Drag + resize SMASH/JUMP/CRAWL
│   │   ├── score_history_screen.dart # Bests + run log + lifetime total
│   │   ├── daily_streak_screen.dart  # Streak calendar/progress
│   │   ├── profile_screen.dart       # Avatar, rank, lifetime stats
│   │   ├── stickman_guide.dart       # How-to-play
│   │   ├── stickman_avatar.dart      # Header avatar (respects stickman color)
│   │   ├── coin_amount.dart          # Coin formatting helper
│   │   └── haptics.dart              # Vibration helpers
│   ├── settings/
│   │   ├── game_settings.dart        # GameSettings value object + difficulty/coin/control enums
│   │   ├── settings_controller.dart  # Persisted settings (ChangeNotifier)
│   │   ├── skill_defs.dart           # 11 SkillDefs + SkillConfig derived effects
│   │   ├── skill_controller.dart     # Wallet + owned tiers + legendaries (persisted)
│   │   ├── legendary_defs.dart       # 5 LegendaryDefs + combos + tier math
│   │   ├── shop.dart                 # CoinPack list + welcome-bonus controller
│   │   ├── score_history.dart        # Run log + bests + accumulated score
│   │   ├── daily_streak.dart         # Streak controller
│   │   ├── daily_mission.dart        # Mission controller
│   │   └── rank.dart                 # rankForScore() tiers
│   └── audio/
│       ├── audio_controller.dart     # Music+SFX facade, lifecycle, fade, web gating
│       ├── background_music.dart     # Music track definitions
│       ├── sound_effects.dart        # SoundEffect enum → assets/audio/sfx/*.wav
│       ├── sfx_engine.dart           # SoLoud engine wrapper
│       └── audio_player_adapter.dart # audioplayers adapter (+ test fakes)
├── screens/  models/  data/  services/  state/  utils/  widgets/
│   └── Legacy local-first note-taking module (rich text, PIN lock, reminders).
│       Not launched by main.dart. See CONTRIBUTING.md for its conventions.
assets/
├── images/   # 5 level backgrounds + 10 obstacle sprites
├── sprites/  # stickman run/attack/crawl frames + coin/magnet/shield pickups
└── audio/    # music/*.mp3 (+ .ogg fallback) + sfx/*.wav (22 files)
test/
├── widget_test.dart, audio_*_test.dart, legendary_*/skills_*/gold_rush_*/road_sweep_*_test.dart
android/ ios/ web/ windows/ macos/ linux/  # Platform shells
```

See `CONTRIBUTING.md` for code style, engine/UI separation rules, commit/branch conventions, and PR checklist.

---

## Architecture

- **Engine/UI separation (strict):** `lib/game/engine/` is pure logic — no `material.dart` imports (only `foundation.dart` for `@immutable`). `lib/game/ui/` owns all rendering + input. The bridge is `StickmanRunSnapshot`, a single immutable frame-state passed engine → painter each tick.
- **Immutable entities + `copyWith`:** `Obstacle`, `Coin`, `PowerUp`, `Stickman`, and transient FX (`SmashDebris`, `SmashScorePopup`, `SweepFireball/Shockwave`, `TempestZap`) never mutate in place.
- **Controllers:** singletons (`SettingsController.instance`, `SkillController.instance`, …) extending `ChangeNotifier`; UI subscribes via `ListenableBuilder`. Loaded once in `main()` before `runApp`.
- **Audio layering:** `AudioController` facade → `AudioPlayerAdapter` (music stream) + `SfxEngine` (SoLoud voices). Test fakes (`test/fake_audio_players.dart`) let audio tests run without hardware.
- **Persistence:** all controllers read/write `SharedPreferences` (see next section). No network calls anywhere.

---

## Persistence / Storage Model

Local-only. Everything below lives in `SharedPreferences` under controller-owned keys:

| Controller | What persists |
|------------|---------------|
| `SettingsController` | Difficulty, stickman color, coin size, contrast, control scheme, vibrations, music/SFX flags + volumes, button positions + scales |
| `SkillController` | Coin wallet, 11 skill tiers, legendary ownership + tiers |
| `ShopController` | Welcome-bonus claimed flag (`shop_bonus_claimed_v1`) |
| `ScoreHistoryController` | Per-level bests, run log, lifetime accumulated score, last celebrated rank tier |
| `DailyStreakController` / `DailyMissionController` | Streak days, last-open date, mission progress/claims |

Export/share, PIN/biometric lock, and cloud sync do **not** exist in the game path (those belong to the legacy notes module's older README description and no longer apply to the launched app).

---

## Getting Started

### Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) 3.44+ (Dart `^3.11.5` bundled)
- Platform tooling for your target: Android Studio (Android SDK), Xcode (iOS, macOS only), VS Code, Chrome/Edge (web), or desktop toolchains
- Check your setup: `flutter doctor`

### Clone & run

```bash
# Clone
git clone https://github.com/JPA-Elite/StickManRunApp.git
cd StickManRunApp

# Install dependencies (from the project ROOT, where pubspec.yaml lives)
flutter pub get

# Run (picks your default device; game is landscape-only)
flutter run

# Pick a device explicitly
flutter devices
flutter run -d <device-id>
```

> The old README referenced a `flutter_app/` subdirectory — dependencies are now installed from the **repository root**.

### Analyze & format

```bash
flutter analyze
dart format .
```

Note: `analysis_options.yaml` currently **excludes** the legacy notes directories (`lib/screens/**`, `lib/services/**`, `lib/state/**`, `lib/data/**`, `lib/models/**`, `lib/utils/**`, `lib/widgets/**`, `lib/app/**`) from analysis — game code under `lib/game/` **is** analyzed. Don't add new warnings even in excluded paths (see `CONTRIBUTING.md`).

---

## Running Tests

```bash
# All tests
flutter test

# One file
flutter test test/widget_test.dart
flutter test test/audio_controller_test.dart
```

| File | Covers |
|------|--------|
| `widget_test.dart` | App smoke test |
| `audio_*_test.dart` (+ `fake_audio_players.dart`) | Music/SFX controller logic, asset declarations, functional playback without hardware |
| `legendary_upgrade_test.dart`, `road_sweep_wave_test.dart`, `gold_rush_button_mode_test.dart` | Legendary tier math + Road Sweep / Gold Rush behavior |
| `skills_swap_test.dart` | Skill config / tier effects |

---

## Building a Release APK

```bash
# Debug APK
flutter build apk

# Release APK (falls back to debug keys if android/key.properties is absent)
flutter build apk --release
```

- Release signing reads `android/key.properties` (gitignored — never commit it or the `.jks`). Without it, the Gradle config signs with debug keys so `flutter run --release` still works.
- Recent builds also copy the output to a `stickman-run.apk` alias next to `app-release.apk` (see `android/app/build.gradle.kts`).
- Package: `com.stickmanrun.app` · version `1.0.5+5` (see `pubspec.yaml`).

---

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| `flutter pub get` run in the wrong folder | Run it from the repo **root** (where `pubspec.yaml` is), not `flutter_app/` |
| Black screen / no music on web | Click or press any key once — browsers gate audio until first interaction; the app starts music on the first pointer/key event |
| Music keeps playing after alt-tab (desktop) | Expected: only Android/iOS/web treat `inactive` as background; desktop ignores focus flickers |
| Buttons overlap HUD / hard to reach | Open **Settings → Customize Buttons**: drag each button and adjust its scale slider |
| Gestures feel unresponsive | Gestures is the default scheme (also **Settings → Control scheme = GESTURES**); use swipe-up = jump, swipe-down = crawl, tap attack zone = smash |
| No legendary triggers | You must **own** the legendary (Skills screen) and enter its exact combo in-run (e.g. jump·jump·attack) within the combo window; each has a 20s→8s cooldown |
| `flutter analyze` noise in notes folders | Known: those paths are excluded in `analysis_options.yaml`; game code (`lib/game/`) must still be warning-free |
| Release build unsigned warning | Add `android/key.properties` with your keystore details, or accept debug-key signing for local testing |

---

## Contributing

Please read [`CONTRIBUTING.md`](CONTRIBUTING.md) first — it covers setup, project structure, Dart style (`UpperCamelCase` types, `lowerCamelCase` members, `snake_case` files, `@immutable` + `const` + `copyWith`, no `print`), engine/UI separation, naming, commit (`feat:/fix:/…`) and branch (`feature/…`, `fix/…`) conventions, testing expectations, and the PR checklist (`flutter analyze` + `flutter test` clean, screenshots/GIFs for visual changes).

---

## License

No license file is currently present in this repository. All rights reserved by default — add a `LICENSE` (e.g. MIT) if you intend to open-source it.

---

## Acknowledgements

- Flutter team (`flutter`, `shared_preferences`, `flutter_lints`)
- `audioplayers` (streaming music) and `flutter_soloud` (polyphonic SFX)
- All sprite/background/audio assets under `assets/` (see `pubspec.yaml` `flutter/assets` for the full manifest)
