# Recall Privacy Policy

Effective: August 8, 2026

Recall is an offline-first flashcard app. Some optional features send data to
services you choose to use. This policy describes the behavior implemented in
the app source.

> Release blocker: before this policy is hosted for App Store submission, add
> the owner-approved public privacy/support contact. No public support address
> or URL is currently authorized in this repository.

## Data stored on the device

Recall stores decks, cards, study and review history, settings, AI usage
counters, and an optional offline profile in the app's local database. The
offline profile can include an email used as a local label, display name,
avatar, color, and biography. Its password is checked for minimum length but is
not stored or sent.

A personal OpenRouter API key is stored in Apple's Keychain. In a build
configured for cloud accounts, access and refresh tokens for the signed-in
account are also stored in Keychain.

Recall does not include an advertising or analytics SDK.

## AI card generation and dictation

AI features are disabled until an OpenRouter credential is available. When you
start card generation, Recall sends your instructions, source text, and the
requested card structure to OpenRouter. When you start dictation, Recall sends
the recorded audio. Recall requests only Zero Data Retention endpoints and
denies routing to providers that collect request data; the request fails if no
compatible endpoint is available. OpenRouter routes requests to model
providers, whose general policies may still differ from the specific endpoint
policy enforced for a request.

Do not submit sensitive personal information. Review generated cards before
relying on them. See the
[OpenRouter Privacy Policy](https://openrouter.ai/privacy/) for OpenRouter's
current practices.

## Reminders

Study reminders are scheduled by iOS on the device. Recall does not send
reminder details to a server.

## File exports

When you export a deck, Recall creates a `.recalldeck` file containing the
selected deck and its cards. The destination selected in Apple's share sheet
receives that file. File exports are not uploaded automatically by Recall.

## Deck codes

In a build connected to the sharing service, creating a short deck code uploads
the selected deck and its cards to the configured Supabase service. Anyone with
the exact code can import a copy. A recipient's imported or redistributed copy
cannot be recalled.

## Optional cloud accounts and community

When valid Supabase configuration is present, Recall uses Supabase for cloud
accounts and community features. Depending on the actions you take, this can
include:

- Account email and authentication data.
- Public display name, avatar, color, and biography.
- Decks and cards that you explicitly publish or upload for a code.
- Ratings, comments, and streak activity that you submit.

Published deck content, profile attribution, ratings, comments, and leaderboard
information are intended to be visible to other community users. Without valid
Supabase configuration, Recall uses the local offline profile and local library
instead.

## Retention and deletion

“Delete local data” in Settings removes Recall's database content, preferences,
personal OpenRouter key, and saved cloud-account session from that device. It
does not delete exported files, operating-system or device backups, or the
cloud account.

When signed in to a cloud account, Profile → Delete account permanently deletes
the account and the associated community rows owned by that account. Deleting
an offline profile removes that profile from the device. Copies another person
already imported or redistributed cannot be deleted by Recall.

OpenRouter and routed model providers process and retain requests under their
own policies. Deleting local Recall data does not delete data already processed
by those providers.

## Policy changes

If Recall's data flows change, this policy and the App Store privacy disclosure
must be updated before the changed build is submitted.
