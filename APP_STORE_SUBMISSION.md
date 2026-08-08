# App Store submission handoff

This file records release-owner actions that cannot be truthfully completed in
source code. Do not submit until every required item below is resolved against
the exact archive.

## External metadata blockers

- [ ] Approve a public support contact and an HTTPS Support URL that leads to
  real contact information. The GitHub repository is private and is not a
  customer support destination.
- [ ] Host `PRIVACY_POLICY.md` at a stable public HTTPS URL, add the approved
  contact, and enter that URL in App Store Connect.
- [ ] Approve the publisher's legal name/contact and choose Apple's standard
  EULA or provide an owner-approved custom agreement; replace the in-app draft
  terms if a custom agreement is required.
- [ ] Enter the Support URL in App Store Connect and verify it in a signed-out
  browser.
- [ ] Confirm ownership of bundle identifier `com.recall.app`, signing,
  distribution certificates, app name, SKU, age rating, and agreements.

## Exact-build privacy review

- [ ] Keep the Release `OPENROUTER_API_KEY` empty. Users supply their own
  provider credential; development secrets must not enter the archive.
- [ ] Decide whether the submitted build includes Supabase configuration.
  App Store privacy answers must match the submitted build and must cover
  OpenRouter and any configured Supabase service.
- [ ] If Supabase is enabled, apply the checked-in migration, run
  `supabase/tests/backend_contract.sql`, complete every authenticated staging
  flow in `SUPABASE_SETUP.md`, and put rate limiting/WAF protection in front of
  public production traffic.
- [ ] Exercise Profile → Delete account against the deployed backend and verify
  the Auth user and its owned community rows are removed.
- [ ] Exercise Settings → Delete local data and verify local database rows,
  preferences, saved AI key, and account session are removed.
- [ ] Confirm that short-code uploads, published decks, comments, ratings, and
  streak activity match the hosted privacy policy.

## Review evidence

- [ ] Run the full Swift package tests and a clean Release build from the final
  commit.
- [ ] Inspect the archive for secret values and unexpected network/analytics
  SDKs.
- [ ] Complete VoiceOver, Dynamic Type, Reduce Motion, light/dark appearance,
  offline, and signed-in community smoke tests on the final build.
- [ ] Have a native Serbian reviewer spot-check both scripts, usage notes,
  stress/pronunciation hints, and the system voice on the curated decks.
- [ ] Provide App Review with working credentials or clear instructions for any
  account-gated feature.
