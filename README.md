<p align="center">
  <img src="docs/assets/hero.svg" alt="Recall — offline-first spaced-repetition flashcards for iOS and Android" width="100%">
</p>

<p align="center">
  <a href="https://github.com/Lemelson/recall-app"><img alt="iOS 26+" src="https://img.shields.io/badge/iOS-26%2B-000000?logo=apple&logoColor=white"></a>
  <a href="https://github.com/Lemelson/recall-android"><img alt="Android counterpart" src="https://img.shields.io/badge/Android-recall--android-3DDC84?logo=android&logoColor=white"></a>
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white">
  <img alt="SwiftUI + SwiftData" src="https://img.shields.io/badge/SwiftUI-SwiftData-2E75F5">
  <img alt="FSRS-5" src="https://img.shields.io/badge/scheduler-FSRS--5%20%C2%B7%20SM--2-7C3AED">
  <a href="https://github.com/Lemelson/recall-app/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/Lemelson/recall-app/actions/workflows/ci.yml/badge.svg"></a>
  <a href="LICENSE"><img alt="MIT License" src="https://img.shields.io/badge/license-MIT-16A34A"></a>
</p>

<p align="center">
  <b>Recall</b> is an offline-first flashcard app with modern spaced repetition (FSRS-5 and SM-2),<br>
  a Liquid Glass interface, an AI card builder, and Anki / CSV / PDF import.<br>
  It ships as <b>two native apps</b> with the same features — pick your platform:
</p>

<div align="center">

| | Platform | Repository | Stack |
|:-:|---|---|---|
| <img src="https://img.shields.io/badge/-iOS-000000?logo=apple&logoColor=white" alt="iOS"> | **iOS 26+** (iPhone) | **[Lemelson/recall-app](https://github.com/Lemelson/recall-app)** ← you are here | Swift 6 · SwiftUI · SwiftData · Liquid Glass |
| <img src="https://img.shields.io/badge/-Android-3DDC84?logo=android&logoColor=white" alt="Android"> | **Android** | **[Lemelson/recall-android](https://github.com/Lemelson/recall-android)** | Kotlin · Jetpack Compose · AGSL Liquid Glass |

</div>

Both apps follow the same product design, scheduling algorithms and `.recalldeck` sharing format.

---

## Contents

- [Screenshots](#screenshots)
- [Features](#features)
- [How scheduling works](#how-scheduling-works)
- [Architecture](#architecture)
- [Build and run](#build-and-run)
- [Tests and secret scanning](#tests-and-secret-scanning)
- [Adding a plugin](#adding-a-plugin)
- [Backend, privacy and App Store](#backend-privacy-and-app-store)
- [Roadmap](#roadmap)
- [License](#license)

## Screenshots

Captured from the real app on an iPhone Air simulator running iOS 26.5, using the bundled starter decks.

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/01-home.png" width="220" alt="Decks home"><br><sub><b>Decks</b> — today's due cards per deck</sub></td>
    <td align="center"><img src="docs/screenshots/02-deck.png" width="220" alt="Deck detail"><br><sub><b>Deck</b> — scheduler, progress, cards</sub></td>
    <td align="center"><img src="docs/screenshots/03-study-front.png" width="220" alt="Study session, question"><br><sub><b>Study</b> — tap to reveal</sub></td>
    <td align="center"><img src="docs/screenshots/03-study-answer.png" width="220" alt="Study session, answer with rating buttons"><br><sub><b>Rate</b> — live intervals on each button</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/04-ai-builder.png" width="220" alt="AI card builder"><br><sub><b>AI builder</b> — cards from a topic, text or PDF</sub></td>
    <td align="center"><img src="docs/screenshots/05-library.png" width="220" alt="Library"><br><sub><b>Library</b> — starter decks and sharing</sub></td>
    <td align="center"><img src="docs/screenshots/07-progress.png" width="220" alt="Progress statistics"><br><sub><b>Progress</b> — streaks, heatmap, forecast</sub></td>
    <td align="center"><img src="docs/screenshots/08-settings.png" width="220" alt="Settings"><br><sub><b>Settings</b> — profile, theme, reminders, AI key</sub></td>
  </tr>
</table>

<details>
<summary><b>Dark mode</b></summary>
<br>
<table>
  <tr>
    <td align="center"><img src="docs/screenshots/01-home-dark.png" width="220" alt="Decks home, dark"></td>
    <td align="center"><img src="docs/screenshots/03-dark-study-answer.png" width="220" alt="Study session, dark"></td>
    <td align="center"><img src="docs/screenshots/07-progress-dark.png" width="220" alt="Progress, dark"></td>
    <td align="center"><img src="docs/screenshots/05-library-dark.png" width="220" alt="Library, dark"></td>
  </tr>
</table>
</details>

## Features

<p align="center"><img src="docs/assets/features.svg" alt="Recall at a glance: 4 schedulers, 6 import formats, 10 starter decks, 250 tests, 16 modules, 3 schema versions, AI card builder, 2 platforms" width="100%"></p>

| Area | What you get |
|---|---|
| **Scheduling** | SM-2 with learning steps, **FSRS-5** memory model (stability, difficulty, desired retention), presets for languages, medicine and problem-solving, Fast review (cram). Per-deck daily limits and algorithm tuning. Cards on short learning steps come back in the same session, as in Anki. |
| **Study** | Flip cards, typed answers, four ratings with the next interval shown on each button, swipe gestures, undo, in-session re-queue, session summary, haptics. |
| **Cards & decks** | Basic (optionally reversed), language and Serbian six-field templates; Anki cloze notes are converted on import. Tags, search, archive, duplicate, move cards between decks. |
| **Import** | Paste, CSV (RFC 4180), Quizlet, **Anki `.apkg`** (zip + SQLite parsed on device), **PDF** (text extraction → AI cards), `.recalldeck`. Skipped or malformed rows are reported, never dropped silently. |
| **AI** | OpenRouter generation with a strict per-template JSON Schema, zero-data-retention routing, duplicate review, safe inline Markdown, Whisper dictation, usage caps, cancellable requests. Bring your own key (stored in Keychain). |
| **Progress** | Streaks, 16-week activity heatmap, 7-day due forecast, 30-day answer breakdown with retention, per-deck stats, full review-history CSV export. |
| **Library & sharing** | 10 starter decks (395 cards, incl. 165 Serbian), `.recalldeck` export/import via the share sheet, optional short deck codes and community catalog on Supabase. |
| **Profile & social** | Offline-first profile, streak leaderboard, deck ratings and comments. Works fully on-device; switches to remote accounts when a Supabase backend is configured. |
| **Design** | Liquid Glass components, adaptive light/dark palettes, Dynamic Type, VoiceOver labels, onboarding and per-version "What's new". |

## How scheduling works

Every rating goes through the same pipeline, whichever algorithm a deck uses. The scheduler
is a plugin looked up by the deck's `schedulerType`, so the study screen never branches on
"is this SM-2 or FSRS".

```mermaid
flowchart TD
    A["Tap Again / Hard / Good / Easy"] --> C["SchedulingService.grade"]
    C --> D{"SchedulerRegistry<br/>deck.schedulerType"}
    D -->|sm2| E["SM2Scheduler"]
    D -->|fsrs| F["FSRSScheduler<br/>stability · difficulty · R"]
    D -->|preset / cram| G["Preset & FastReview"]
    E & F & G --> H["apply(rating, snapshot, config, now)<br/>→ new ReviewStateSnapshot + ReviewLog"]
    H --> J{"context.save()"}
    J -->|ok| K["DailyQueuePlan<br/>next card or learning re-queue"]
    J -->|error| L["rollback, the tap can be retried safely"]
    K -. previewIntervals on the buttons .-> A
```

FSRS models how likely you are to remember a card after `t` days. Each successful review
raises the card's **stability** `S`; the next review is scheduled when predicted recall drops
to the deck's desired retention (90 % by default), which happens at exactly `t = S`.

<p align="center"><img src="docs/assets/fsrs-curve.svg" alt="FSRS-5 forgetting curves for stability 2, 10, 30 and 120 days, with the 90% desired-retention line" width="100%"></p>

The AI builder runs a similar pipeline: every response is checked before it can become a card.

```mermaid
flowchart LR
    T["Topic, pasted text,<br/>PDF or dictation"] --> P["Prompt for the deck's<br/>note template"]
    P --> O["OpenRouter<br/>strict JSON Schema · ZDR"]
    O -->|transient failure| Y["One bounded retry"] --> O
    O --> V{"Validate against<br/>template rules"}
    V -->|valid| R["Duplicate review<br/>against the deck"]
    V -->|invalid| X["Clear error,<br/>nothing saved"]
    R --> S["Saved as cards<br/>with fresh review state"]
```

## Architecture

<p align="center"><img src="docs/assets/architecture.svg" alt="RecallKit module layers: app target, composition root, six feature modules, eight infrastructure modules, domain core" width="100%"></p>

The app target is a thin shell generated by **XcodeGen**; everything else lives in the local
Swift package `RecallKit` (`Modules/`). Dependencies are declared per module, so a feature
cannot import what it does not list: boundaries are enforced by the compiler.

```mermaid
flowchart TB
    App["Recall.app"] --> AF["RecallAppFeature"]
    AF --> Decks["FeatureDecks"] & Lib["FeatureLibrary"] & Stats["FeatureStats"] & Prefs["FeatureSettings"]
    Decks --> Study["FeatureStudy"] --> Ed["FeatureCardEditor"]
    Decks --> Ed
    Decks & Study & Ed & Lib & Stats & Prefs --> Pers["Persistence"]
    Decks & Study & Lib --> Sched["Scheduling"]
    Ed --> Imp["Importers"] & AI["AI"]
    Prefs --> AI
    Pers --> Social["Social"] --> Sharing["Sharing"]
    Pers & Sched & Imp & AI & Sharing & DS["DesignSystem"] & Svc["Services"] --> Core["RecallCore"]
```

<details>
<summary><b>Module reference</b></summary>

```
RecallCore          domain types, protocols, registries (no UI/SwiftData)
RecallSharing       .recalldeck codec + SharingBackend (Supabase impl)     → Core
RecallSocial        profiles/auth/catalog/ratings protocols + DTOs +
                    Supabase clients (no SwiftData)                        → Core, Sharing
RecallPersistence   SwiftData @Model + repositories + scheduling service
                    + local Auth/Social backends + CSV export             → Core, Sharing, Social
RecallScheduling    SM-2 / FSRS-5 / preset schedulers (plugins)            → Core
RecallImporters     Paste / CSV / Anki .apkg importers (plugins)           → Core
RecallAI            OpenRouter card generation + dictation, usage caps     → Core
RecallDesignSystem  tokens (adaptive color, Dynamic Type fonts) + Liquid
                    Glass components                                       → Core
RecallServices      Haptics, Reminders, Keychain                           → Core
RecallFeatureDecks      Home + deck detail + deck options → Persistence, Scheduling, Study, …
RecallFeatureCardEditor add / edit / move / import / AI    → Persistence, Importers, AI, …
RecallFeatureStudy      study session + tutorial          → Persistence, Scheduling, CardEditor, …
RecallFeatureLibrary    starter decks, sharing, published decks, leaderboard → Social, …
RecallFeatureStats      progress + per-deck stats + CSV export → Persistence, DesignSystem
RecallFeatureSettings   settings, profile, appearance, What's New → Social, AI, …
RecallAppFeature        composition root: container + DI + onboarding + glass TabView
```

The package also lists `.macOS(26)` **only** so domain logic can be unit-tested on the host;
iOS-only code (haptics, a few view modifiers) is guarded by `#if os(iOS)`.

</details>

**Persistence.** SwiftData models (`Deck`, `Card`, `ReviewState`, `StudySession`, `ReviewLog`,
`UserSettings`, plus social records) use a versioned schema V1 → V2 → V3 with frozen snapshots
and on-disk migration tests. Statistics queries are bounded to the visible window; all-time
counters use aggregate fetches.

## Build and run

Requirements: Xcode 26+, an iOS 26 simulator or device, [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen          # once
xcodegen generate              # regenerates Recall.xcodeproj from project.yml
open Recall.xcodeproj          # ⌘R on an iPhone (iOS 26) simulator
```

Or from the command line:

```bash
xcodebuild -project Recall.xcodeproj -scheme Recall \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' build
```

**Optional configuration.** The app runs fully offline with no keys. To enable AI generation
in development, or the Supabase community backend, copy
`App/Secrets.local.xcconfig.example` to `App/Secrets.local.xcconfig` (gitignored) and fill it in.
Release builds never bundle a provider key; users add their own OpenRouter key in
Settings → AI, and it is stored in the Keychain.

## Tests and secret scanning

```bash
swift test --package-path Modules        # 250 tests: schedulers, importers, sharing, social,
                                         # SwiftData integration, migrations, CSV export
python3 scripts/verify_secrets.py tracked   # fails if any tracked file looks like a credential
```

`scripts/verify_secrets.py` detects provider API keys, Supabase server secrets, GitHub/Slack/Stripe
tokens, database URLs with passwords, private keys and service-role JWTs, and reports only the
file and detector, never the matched value. CI runs it on every push, both on the source tree and
on the built Release app bundle.

## Adding a plugin

The layout exists so that new behaviour is a new file behind a protocol, not another `if`.

| To add… | Implement | Register |
|---|---|---|
| A scheduler | `Scheduler` in `RecallScheduling` | one line in `Schedulers.registerBuiltins()` |
| An importer | `CardImporter` in `RecallImporters` | `Importers.registerBuiltins()` |
| A card template | a `NoteTypeBlueprint` | `NoteTypeRegistry.registerBuiltins()` — editor and study render fields generically |

## Backend, privacy and App Store

- **Backend.** The versioned Supabase migration (schema, RLS, Auth profile sync, catalog,
  ratings, comments, streak RPCs, account deletion) lives in `supabase/migrations` and runs on
  hosted or self-hosted Supabase. See [`SUPABASE_SETUP.md`](SUPABASE_SETUP.md). The app writes
  only with the signed-in user's JWT; the service-role key is server-only.
- **Privacy.** Data flows and deletion boundaries: [`PRIVACY_POLICY.md`](PRIVACY_POLICY.md).
- **App Store.** Bundle identifier `com.recall.app`. Owner metadata and live-service checks
  that cannot be done in source are tracked in [`APP_STORE_SUBMISSION.md`](APP_STORE_SUBMISSION.md).

## Roadmap

CloudKit sync · media in cards · FSRS weight optimisation from `ReviewLog` · new-format
`.colpkg` (zstd) · localisation (`.xcstrings`) · verified social accounts · on-device UI-test target.

Looking for the Android version? It lives at **[Lemelson/recall-android](https://github.com/Lemelson/recall-android)**
(Kotlin, Jetpack Compose, FSRS-5/6, AGSL Liquid Glass).

## License

[MIT](LICENSE) © 2026 Lemelson
