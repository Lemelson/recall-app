# Recall backend — Supabase / self-hosted Supabase

The deployable database contract lives in
`supabase/migrations/20260808150000_recall_backend.sql`. It supports:

- authenticated profiles and Keychain-backed Supabase Auth sessions;
- exact-code `.recalldeck` sharing without direct deck enumeration;
- a public catalog backed by versioned `payload jsonb`;
- owner-scoped publications, ratings, and comments;
- study activity and a streak leaderboard RPC;
- authenticated account deletion through `delete_own_account()`.

File export/import remains fully offline and does not require this backend.

## Security model

- The client receives only the project URL and the **anon/publishable** key.
- Never put a `service_role`, secret, database password, or JWT signing secret in
  `App/Secrets.local.xcconfig`, an app bundle, logs, or Git.
- Anonymous callers can read published catalog rows and their ratings/comments,
  call the bounded leaderboard, and fetch a shared deck by an exact
  eight-character code. They cannot enumerate the profiles table.
- Every write requires an authenticated Supabase JWT. Database triggers overwrite
  `owner_id`, rating `owner_key`, and comment/publication author names from
  `auth.uid()`; client-supplied identity fields are not trusted.
- Direct listing of `shared_decks` is unavailable to `anon`. Only
  `fetch_shared_deck(p_code)` bypasses RLS, and it returns one versioned payload.
- Payloads are limited to 1 MiB and 5,000 cards. Shared-deck/publication/comment
  creation also has per-user database quotas. Put a reverse proxy, WAF, or
  Supabase Edge Function rate limit in front of public production traffic too.

## 1. Environment checklist

Hosted Supabase:

1. Create a project and enable email/password Auth.
2. Decide whether sign-up requires email confirmation. Configure working SMTP
   before enabling confirmation in production.
3. Record the project ref, HTTPS Project URL, anon/publishable key, and database
   password in your secret manager.
4. Install and authenticate the Supabase CLI.

Self-hosted Supabase on a VPS:

1. Deploy the complete Supabase stack, including Auth/GoTrue, PostgREST, and a
   PostgreSQL database with the `auth`, `anon`, and `authenticated` roles.
2. Terminate TLS at the reverse proxy. Recall rejects HTTP, localhost, and
   loopback backend URLs.
3. Keep the database port private. Allow it only from the deployment host or a
   private administrative network.
4. Back up PostgreSQL before applying migrations and configure automated backups.
5. Keep the database connection string and every service-role secret server-side.

## 2. Apply the migration

For a hosted project, link once:

```bash
supabase login
supabase link --project-ref "$SUPABASE_PROJECT_REF"
```

Then deployment is one command:

```bash
supabase db push
```

For self-hosted Supabase, use the direct PostgreSQL connection string (percent
encode special characters):

```bash
supabase db push --db-url "$SUPABASE_DB_URL"
```

Before a production push, inspect the pending migration without changing the
database:

```bash
supabase db push --dry-run
```

The migration is transaction-wrapped and safe for normal migration replay:
tables/indexes use `if not exists`, functions use `create or replace`, and
policies/triggers are recreated by stable names. Do not paste older schema
snippets from previous versions of this document into the SQL editor.

## 3. Configure the app

Create `App/Secrets.local.xcconfig` from the committed example:

```text
OPENROUTER_API_KEY =
SUPABASE_URL = https:/$()/<project-ref>.supabase.co
SUPABASE_ANON_KEY = <anon-or-publishable-key>
```

For a VPS, use its public HTTPS API origin instead of the hosted Supabase URL.
The `$()` fragment is required because `//` starts a comment in `.xcconfig`.

Regenerate and rebuild:

```bash
xcodegen generate
```

The anon/publishable key identifies the Supabase project; it is not an
authorization bypass. Authenticated writes must send the user's access token as
the Bearer token. A request that still sends the anon key as the Bearer token is
expected to receive `401`/`403` from the secure write policies.

Do not weaken RLS to accommodate an anonymous write. `SupabaseSharingBackend`
uses the same Keychain-backed Supabase session as account/community features,
refreshes once after a 401, and never falls back to the anon key for short-code
publication. Exact-code fetch intentionally remains anonymous.

## 4. Database/API contract

### Shared deck codes

- `POST /rest/v1/shared_decks` is authenticated and accepts
  `code,title,card_count,payload`.
- `POST /rest/v1/rpc/fetch_shared_deck` accepts `{"p_code":"AB23CD4E"}` and
  returns one `SharedDeck` payload or JSON `null`.
- Anonymous direct `select` on `shared_decks` is not granted.

### Public catalog

`published_decks` contains:

`deck_id,title,category,symbol,tint_hex,summary,card_count,author_name,share_code,payload,published_at`

plus server-owned `owner_id`, timestamps, and `is_published`. Anonymous reads
see only rows where `is_published = true`, `published_at <= now()`, and a payload
exists. `summary` is optional; when present it must contain 1–1,000 trimmed
characters. Inserts/updates/deletes are owner-scoped.

### Ratings and comments

- Ratings are unique per `(deck_id, auth.uid())`. The compatibility `owner_key`
  accepted by the current PostgREST upsert is overwritten with `auth.uid()`.
- `deck_rating_summary(p_deck_id)` returns one row:
  `average,count,your_stars`.
- Comment inserts send only `deck_id,text`. The server derives `owner_id` and
  `author_name`. Reads expose `owner_id`, allowing the client to calculate
  `is_mine` against its authenticated user id.

### Streaks and deletion

- `record_study_activity(p_activity_date,p_reviews_count)` accepts today or the
  preceding 31 days and upserts the authenticated user's activity.
- `streak_leaderboard(p_limit)` returns
  `user_id,display_name,avatar_emoji,streak_days`.
- `delete_own_account()` deletes the current row from `auth.users`; foreign-key
  cascades remove the profile and all owned backend content. Call it only after
  an explicit destructive confirmation in the app.

## 5. Staging verification

Run database linting when the CLI/local stack is available:

```bash
supabase db lint --linked
psql "$SUPABASE_DB_URL" -f supabase/tests/backend_contract.sql
```

In the staging SQL editor, confirm RLS and the RPC allow-list:

```sql
select schemaname, tablename, rowsecurity
from pg_tables
where schemaname = 'public'
  and tablename in (
    'profiles', 'shared_decks', 'published_decks',
    'deck_ratings', 'deck_comments', 'streak_activity'
  )
order by tablename;

select routine_name, grantee, privilege_type
from information_schema.routine_privileges
where routine_schema = 'public'
  and routine_name in (
    'fetch_shared_deck', 'deck_rating_summary',
    'record_study_activity', 'streak_leaderboard',
    'delete_own_account'
  )
order by routine_name, grantee;
```

Use a disposable confirmed staging user UUID below. The transaction rolls back
all content changes:

```sql
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '<DISPOSABLE-USER-UUID>', true);
select set_config('request.jwt.claim.role', 'authenticated', true);

insert into public.shared_decks (code, title, card_count, payload)
values (
  'AB23CD4E',
  'Staging shared deck',
  1,
  '{"formatVersion":1,"name":"Staging shared deck","noteTypeID":"basic","schedulerType":"sm2","cards":[{"fields":{"front":"Q","back":"A"},"tags":[]}],"exportedAt":"2026-08-08T00:00:00Z"}'::jsonb
);

select public.fetch_shared_deck('AB23CD4E') ->> 'name' as fetched_name;

insert into public.published_decks (
  deck_id, title, category, symbol, tint_hex, summary,
  card_count, author_name, payload, published_at
)
values (
  'staging-deck', 'Staging deck', 'Languages', 'character.book.closed',
  4877153, 'Temporary verification row', 1, 'ignored-client-name',
  '{"formatVersion":1,"name":"Staging deck","noteTypeID":"basic","schedulerType":"sm2","cards":[{"fields":{"front":"Q","back":"A"},"tags":[]}],"exportedAt":"2026-08-08T00:00:00Z"}'::jsonb,
  now()
);

insert into public.deck_ratings (deck_id, owner_key, stars)
values ('staging-deck', 'ignored-client-owner', 5);

insert into public.deck_comments (deck_id, text)
values ('staging-deck', 'Staging comment');

select * from public.deck_rating_summary('staging-deck');
select owner_id, author_name, text
from public.deck_comments
where deck_id = 'staging-deck';

select public.record_study_activity(current_date, 1);
select * from public.streak_leaderboard(10);

-- Switch to a second disposable user. Expected: UPDATE 0.
select set_config('request.jwt.claim.sub', '<SECOND-DISPOSABLE-USER-UUID>', true);
update public.published_decks
set title = 'must not change'
where deck_id = 'staging-deck'
returning deck_id;

rollback;
```

Verify anonymous boundaries in a separate transaction:

```sql
begin;
set local role anon;

-- Expected: permission denied.
insert into public.shared_decks (code, title, card_count, payload)
values ('CD45EF6G', 'must fail', 1, '{}'::jsonb);

rollback;
```

Also run these HTTP staging flows with real tokens:

1. Sign up, confirm email if enabled, sign in, relaunch, and refresh the session.
2. Publish/fetch a shared code; confirm anonymous shared-deck and profile
   listing are denied.
3. Publish/search/install a catalog payload.
4. Rate twice and confirm `count` stays one for that user.
5. Add a comment and confirm the server, not the request body, chose its author.
6. Try to update/delete another staging user's rows and confirm no rows change.
7. With a disposable account only, call `delete_own_account()` and confirm the
   Auth user plus owned rows are gone.

## Runtime proof boundary

The migration and verification plan are source artifacts. They are not proof of
a live backend until `supabase db push` succeeds against the target environment,
database lint passes, and the authenticated HTTP/RLS checks above pass there.
The authenticated-token wiring for every client write is part of that gate.
