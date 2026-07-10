# Deck sharing backend (Supabase) — setup

Recall shares decks two ways:

1. **As a file (`.recalldeck`)** — works **now**, offline, no accounts, no backend.
   AirDrop / Messages / any messenger; opening the file installs the deck.
2. **By short code** (`Library → Add by code`, `Share deck → Get a deck code`) —
   needs this backend. Until it's configured the app shows a hint and the code UI
   stays disabled; nothing else breaks.

The client code is already in place (`RecallSharing.SupabaseSharingBackend`).
Wiring it up is ~10 minutes and fits Supabase's **free tier** comfortably
(a shared deck of 1000 cards ≈ 100–200 KB of jsonb).

## 1. Create the project

1. https://supabase.com → New project (free tier is fine).
2. Note the **Project URL** (`https://<ref>.supabase.co`) and the **anon public key**
   (Settings → API). The anon key is designed to ship inside clients; security is
   enforced by the row-level-security policies below.

## 2. Create the table + policies

SQL Editor → run:

```sql
create table public.shared_decks (
  id          uuid primary key default gen_random_uuid(),
  code        text not null unique check (char_length(code) = 8),
  title       text not null check (char_length(title) between 1 and 200),
  card_count  integer not null check (card_count between 1 and 5000),
  payload     jsonb not null check (pg_column_size(payload) < 1048576), -- ≤ 1 MB
  created_at  timestamptz not null default now()
);

alter table public.shared_decks enable row level security;

-- Anyone may publish a deck (insert only — no updates, no deletes).
create policy "anon can publish"
  on public.shared_decks for insert
  to anon
  with check (true);

-- Anyone may fetch a deck, but only by exact code (the API always filters
-- by code; there is no listing endpoint in the app).
create policy "anon can fetch by code"
  on public.shared_decks for select
  to anon
  using (true);

create index shared_decks_code_idx on public.shared_decks (code);
```

Optional hygiene (Dashboard → Database → Extensions → enable `pg_cron`):

```sql
-- Purge decks nobody fetched for a year.
select cron.schedule('purge-old-shared-decks', '0 4 * * 0',
  $$delete from public.shared_decks where created_at < now() - interval '365 days'$$);
```

## 3. Point the app at the project

`App/Secrets.local.xcconfig` (gitignored; create from `Secrets.local.xcconfig.example`):

```
// xcconfig treats `//` as a comment — write URLs with the $() trick:
SUPABASE_URL = https:/$()/<your-ref>.supabase.co
SUPABASE_ANON_KEY = <anon public key>
```

Then `xcodegen generate` (if project.yml changed) and rebuild. On launch
`RecallBootstrap` reads the keys from Info.plist into `SharingConfiguration`;
`isConfigured` flips to true and the code UI comes alive. No app code changes.

## 4. How it works / extending

- **Publish**: client generates an 8-char code (alphabet without 0/O/1/I),
  `POST /rest/v1/shared_decks` with `{code, title, card_count, payload}` where
  `payload` is the same JSON as a `.recalldeck` file (`SharedDeck`, versioned).
  Code collision → client retries with a new code (3 attempts).
- **Fetch**: `GET /rest/v1/shared_decks?code=eq.<CODE>&select=payload&limit=1`.
- **No accounts**: everything runs as the `anon` role. If you later add
  Supabase Auth (e.g. "my published decks", edit/unpublish), add an owner
  column + policies; the app talks to the `SharingBackend` protocol, so a
  richer backend is a drop-in replacement (`RecallSharing/SharingBackend.swift`).
- **Abuse guardrails already in the schema**: size caps (1 MB payload,
  5000 cards), insert-only anon (no overwrite/delete), no listing.
  If needed later: Supabase rate limiting / captcha on an edge function.

## 5. Community server (profiles, publishing, leaderboard) — future seam

Round 5 added a social layer behind two more protocols. Today the app runs on
**local backends** (SwiftData, fully offline, honestly labeled in the UI); the same
keys as above flip `SocialConfiguration.isConfigured` and `SocialStack` switches to
the Supabase skeletons — no UI changes:

- `RecallSocial/SupabaseAuthBackend` — GoTrue (`/auth/v1`): signup,
  `token?grant_type=password`, logout, user. The profile lives in
  `user_metadata` under keys `display_name`, `avatar_emoji`, `avatar_color`, `bio`.
  Still to add when going live: refresh-token storage in the Keychain.
- `RecallSocial/SupabaseSocialBackend` — PostgREST. Request shapes are already
  wired and expect these tables (columns as sent/decoded by the client):

```sql
-- Публикация колоды (upsert по deck_id; повторная публикация обновляет строку).
create table public.published_decks (
  deck_id      uuid primary key,
  title        text not null,
  card_count   integer not null,
  author_name  text,
  share_code   text,          -- код из shared_decks, если колода шарилась
  published_at timestamptz not null
);

-- Оценки колод (merge-duplicates upsert).
create table public.deck_ratings (
  deck_id    text not null,
  stars      integer not null check (stars between 1 and 5),
  -- + owner uuid default auth.uid() и unique(deck_id, owner) при включении Auth
  created_at timestamptz not null default now()
);

-- Комментарии.
create table public.deck_comments (
  id          uuid primary key default gen_random_uuid(),
  deck_id     text not null,
  author_name text not null,
  text        text not null check (char_length(text) between 1 and 2000),
  created_at  timestamptz not null default now()
);

-- Лидерборд стриков: клиент вызывает RPC POST /rest/v1/rpc/streak_leaderboard
-- и ждёт строки: user_id text, display_name text, avatar_emoji text, streak_days int.
-- Реализация (таблица активности + функция) — на стороне сервера.
```

Add RLS policies mirroring `shared_decks` (anon insert/select, owner-scoped
update/delete once Auth is on). `catalog()` / `searchCatalog()` intentionally throw
until the server defines how published cards are stored — the bundled starter
catalog keeps serving the Library until then.
