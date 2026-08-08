begin;

create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

-- Profiles mirror the public, non-sensitive subset of auth.users metadata.
create table if not exists public.profiles (
  user_id       uuid primary key references auth.users(id) on delete cascade,
  display_name  text not null,
  avatar_emoji  text,
  avatar_color  text,
  bio           text,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  constraint profiles_display_name_length check (char_length(btrim(display_name)) between 1 and 80),
  constraint profiles_avatar_emoji_length check (avatar_emoji is null or char_length(avatar_emoji) <= 16),
  constraint profiles_avatar_color_length check (avatar_color is null or char_length(avatar_color) <= 32),
  constraint profiles_bio_length check (bio is null or char_length(bio) <= 500)
);

create table if not exists public.shared_decks (
  id          uuid primary key default gen_random_uuid(),
  owner_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  code        text not null unique,
  title       text not null,
  card_count  integer not null,
  payload     jsonb not null,
  created_at  timestamptz not null default now(),
  constraint shared_decks_code_format check (code ~ '^[23456789ABCDEFGHJKMNPQRSTUVWXYZ]{8}$'),
  constraint shared_decks_title_length check (char_length(btrim(title)) between 1 and 200),
  constraint shared_decks_card_count check (card_count between 1 and 5000),
  constraint shared_decks_payload_size check (pg_column_size(payload) <= 1048576),
  constraint shared_decks_payload_shape check (
    jsonb_typeof(payload) = 'object'
    and jsonb_typeof(payload -> 'cards') = 'array'
    and jsonb_array_length(payload -> 'cards') = card_count
    and (payload ->> 'formatVersion') ~ '^[0-9]+$'
  )
);

-- Upgrade the former manual shared_decks snippet without deleting existing
-- exact-code payloads. Legacy rows remain ownerless/readable only by exact RPC;
-- every new row is forced to auth.uid() by the trigger and RLS below.
alter table public.shared_decks
  add column if not exists owner_id uuid default auth.uid();

create table if not exists public.published_decks (
  deck_id       text primary key,
  owner_id      uuid not null default auth.uid() references auth.users(id) on delete cascade,
  title         text not null,
  category      text not null,
  symbol        text not null,
  tint_hex      bigint not null,
  summary       text,
  card_count    integer not null,
  author_name   text not null,
  share_code    text,
  payload       jsonb not null,
  is_published  boolean not null default true,
  published_at  timestamptz not null default now(),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  constraint published_decks_id_length check (char_length(deck_id) between 1 and 128),
  constraint published_decks_title_length check (char_length(btrim(title)) between 1 and 200),
  constraint published_decks_category_length check (char_length(btrim(category)) between 1 and 80),
  constraint published_decks_symbol_length check (char_length(symbol) between 1 and 80),
  constraint published_decks_tint_hex_range check (tint_hex between 0 and 4294967295),
  constraint published_decks_summary_length check (
    summary is null or char_length(btrim(summary)) between 1 and 1000
  ),
  constraint published_decks_card_count check (card_count between 1 and 5000),
  constraint published_decks_author_length check (char_length(btrim(author_name)) between 1 and 80),
  constraint published_decks_share_code_format check (
    share_code is null or share_code ~ '^[23456789ABCDEFGHJKMNPQRSTUVWXYZ]{8}$'
  ),
  constraint published_decks_payload_size check (pg_column_size(payload) <= 1048576),
  constraint published_decks_payload_shape check (
    jsonb_typeof(payload) = 'object'
    and jsonb_typeof(payload -> 'cards') = 'array'
    and jsonb_array_length(payload -> 'cards') = card_count
    and (payload ->> 'formatVersion') ~ '^[0-9]+$'
  )
);

-- Upgrade the former future-skeleton table in place. Old rows had UUID deck_id
-- and no rich payload; converting UUID to text preserves their identifiers.
do $upgrade_published_deck_id$
begin
  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'published_decks'
      and column_name = 'deck_id'
      and data_type = 'uuid'
  ) then
    alter table public.published_decks
      alter column deck_id type text using deck_id::text;
  end if;
end;
$upgrade_published_deck_id$;

alter table public.published_decks
  add column if not exists owner_id uuid default auth.uid(),
  add column if not exists category text,
  add column if not exists symbol text,
  add column if not exists tint_hex bigint,
  add column if not exists summary text,
  add column if not exists payload jsonb,
  add column if not exists is_published boolean not null default true,
  add column if not exists created_at timestamptz not null default now(),
  add column if not exists updated_at timestamptz not null default now();

create table if not exists public.deck_ratings (
  deck_id     text not null references public.published_decks(deck_id) on delete cascade,
  owner_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  -- Kept for the current PostgREST on_conflict shape; the trigger overwrites it
  -- with auth.uid(), so the client cannot choose another identity.
  owner_key   text not null default (auth.uid())::text,
  stars       integer not null,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  primary key (deck_id, owner_id),
  constraint deck_ratings_owner_key_unique unique (deck_id, owner_key),
  constraint deck_ratings_stars check (stars between 1 and 5)
);

alter table public.deck_ratings
  add column if not exists owner_id uuid default auth.uid(),
  add column if not exists updated_at timestamptz not null default now();

create table if not exists public.deck_comments (
  id           uuid primary key default gen_random_uuid(),
  deck_id      text not null references public.published_decks(deck_id) on delete cascade,
  owner_id     uuid not null default auth.uid() references auth.users(id) on delete cascade,
  author_name  text not null,
  text         text not null,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  constraint deck_comments_text_length check (char_length(btrim(text)) between 1 and 2000),
  constraint deck_comments_author_length check (char_length(btrim(author_name)) between 1 and 80)
);

alter table public.deck_comments
  add column if not exists owner_id uuid default auth.uid(),
  add column if not exists updated_at timestamptz not null default now();

create table if not exists public.streak_activity (
  user_id        uuid not null default auth.uid() references auth.users(id) on delete cascade,
  activity_date  date not null,
  reviews_count  integer not null default 1,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  primary key (user_id, activity_date),
  constraint streak_activity_reviews check (reviews_count between 1 and 10000)
);

-- `not valid` preserves any rows created from the old documentation while
-- enforcing ownership/references for all new writes. Fresh installs already
-- have equivalent validated constraints from CREATE TABLE.
do $upgrade_foreign_keys$
begin
  if not exists (
    select 1 from pg_catalog.pg_constraint
    where conname = 'shared_decks_owner_id_fkey'
      and conrelid = 'public.shared_decks'::regclass
  ) then
    alter table public.shared_decks
      add constraint shared_decks_owner_id_fkey
      foreign key (owner_id) references auth.users(id) on delete cascade not valid;
  end if;

  if not exists (
    select 1 from pg_catalog.pg_constraint
    where conname = 'published_decks_owner_id_fkey'
      and conrelid = 'public.published_decks'::regclass
  ) then
    alter table public.published_decks
      add constraint published_decks_owner_id_fkey
      foreign key (owner_id) references auth.users(id) on delete cascade not valid;
  end if;

  if not exists (
    select 1 from pg_catalog.pg_constraint
    where conname = 'deck_ratings_owner_id_fkey'
      and conrelid = 'public.deck_ratings'::regclass
  ) then
    alter table public.deck_ratings
      add constraint deck_ratings_owner_id_fkey
      foreign key (owner_id) references auth.users(id) on delete cascade not valid;
  end if;

  if not exists (
    select 1 from pg_catalog.pg_constraint
    where conname = 'deck_ratings_deck_id_fkey'
      and conrelid = 'public.deck_ratings'::regclass
  ) then
    alter table public.deck_ratings
      add constraint deck_ratings_deck_id_fkey
      foreign key (deck_id) references public.published_decks(deck_id) on delete cascade not valid;
  end if;

  if not exists (
    select 1 from pg_catalog.pg_constraint
    where conname = 'deck_comments_owner_id_fkey'
      and conrelid = 'public.deck_comments'::regclass
  ) then
    alter table public.deck_comments
      add constraint deck_comments_owner_id_fkey
      foreign key (owner_id) references auth.users(id) on delete cascade not valid;
  end if;

  if not exists (
    select 1 from pg_catalog.pg_constraint
    where conname = 'deck_comments_deck_id_fkey'
      and conrelid = 'public.deck_comments'::regclass
  ) then
    alter table public.deck_comments
      add constraint deck_comments_deck_id_fkey
      foreign key (deck_id) references public.published_decks(deck_id) on delete cascade not valid;
  end if;
end;
$upgrade_foreign_keys$;

create index if not exists shared_decks_owner_created_idx
  on public.shared_decks (owner_id, created_at desc);
create index if not exists published_decks_public_catalog_idx
  on public.published_decks (is_published, published_at desc);
create index if not exists published_decks_category_idx
  on public.published_decks (category, published_at desc)
  where is_published;
create index if not exists deck_ratings_deck_idx
  on public.deck_ratings (deck_id);
create index if not exists deck_comments_deck_created_idx
  on public.deck_comments (deck_id, created_at desc);
create index if not exists deck_comments_owner_created_idx
  on public.deck_comments (owner_id, created_at desc);
create index if not exists streak_activity_date_idx
  on public.streak_activity (activity_date desc, user_id);

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := statement_timestamp();
  return new;
end;
$$;

create or replace function public.sync_auth_user_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text;
begin
  v_name := left(
    coalesce(
      nullif(btrim(new.raw_user_meta_data ->> 'display_name'), ''),
      nullif(split_part(coalesce(new.email, ''), '@', 1), ''),
      'Learner'
    ),
    80
  );

  insert into public.profiles (
    user_id,
    display_name,
    avatar_emoji,
    avatar_color,
    bio
  )
  values (
    new.id,
    v_name,
    nullif(left(new.raw_user_meta_data ->> 'avatar_emoji', 16), ''),
    nullif(left(new.raw_user_meta_data ->> 'avatar_color', 32), ''),
    nullif(left(new.raw_user_meta_data ->> 'bio', 500), '')
  )
  on conflict (user_id) do update
  set display_name = excluded.display_name,
      avatar_emoji = excluded.avatar_emoji,
      avatar_color = excluded.avatar_color,
      bio = excluded.bio,
      updated_at = statement_timestamp();
  return new;
end;
$$;

drop trigger if exists recall_sync_auth_user_profile on auth.users;
drop trigger if exists recall_sync_auth_user_profile_insert on auth.users;
drop trigger if exists recall_sync_auth_user_profile_update on auth.users;
create trigger recall_sync_auth_user_profile_insert
after insert on auth.users
for each row execute function public.sync_auth_user_profile();
create trigger recall_sync_auth_user_profile_update
after update of raw_user_meta_data, email on auth.users
for each row execute function public.sync_auth_user_profile();

-- Existing Auth users predate this migration on some installations.
insert into public.profiles (user_id, display_name, avatar_emoji, avatar_color, bio)
select
  users.id,
  left(
    coalesce(
      nullif(btrim(users.raw_user_meta_data ->> 'display_name'), ''),
      nullif(split_part(coalesce(users.email, ''), '@', 1), ''),
      'Learner'
    ),
    80
  ),
  nullif(left(users.raw_user_meta_data ->> 'avatar_emoji', 16), ''),
  nullif(left(users.raw_user_meta_data ->> 'avatar_color', 32), ''),
  nullif(left(users.raw_user_meta_data ->> 'bio', 500), '')
from auth.users as users
on conflict (user_id) do nothing;

create or replace function public.force_shared_deck_owner()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if (select auth.uid()) is null then
    raise exception 'Authentication is required' using errcode = '42501';
  end if;
  new.owner_id := (select auth.uid());
  new.code := upper(btrim(new.code));
  return new;
end;
$$;

create or replace function public.force_publication_owner_and_author()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
begin
  if v_user_id is null then
    raise exception 'Authentication is required' using errcode = '42501';
  end if;
  new.owner_id := v_user_id;
  new.author_name := coalesce(
    (select profiles.display_name from public.profiles as profiles where profiles.user_id = v_user_id),
    'Learner'
  );
  new.share_code := nullif(upper(btrim(new.share_code)), '');
  return new;
end;
$$;

create or replace function public.force_rating_owner()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
begin
  if v_user_id is null then
    raise exception 'Authentication is required' using errcode = '42501';
  end if;
  new.owner_id := v_user_id;
  new.owner_key := v_user_id::text;
  return new;
end;
$$;

create or replace function public.force_comment_owner_and_author()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
begin
  if v_user_id is null then
    raise exception 'Authentication is required' using errcode = '42501';
  end if;
  new.owner_id := v_user_id;
  new.author_name := coalesce(
    (select profiles.display_name from public.profiles as profiles where profiles.user_id = v_user_id),
    'Learner'
  );
  return new;
end;
$$;

create or replace function public.force_streak_activity_owner()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
begin
  if v_user_id is null then
    raise exception 'Authentication is required' using errcode = '42501';
  end if;
  if new.activity_date < current_date - 31 or new.activity_date > current_date then
    raise exception 'Activity date is outside the accepted sync window' using errcode = '22023';
  end if;
  new.user_id := v_user_id;
  return new;
end;
$$;

-- Database quotas complement, but do not replace, an API gateway/WAF limit.
create or replace function public.enforce_shared_deck_quota()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_count integer;
begin
  if v_user_id is null then
    raise exception 'Authentication is required' using errcode = '42501';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_user_id::text || ':shared_decks', 0)
  );
  select count(*) into v_count
  from public.shared_decks
  where owner_id = v_user_id
    and created_at >= statement_timestamp() - interval '1 hour';
  if v_count >= 20 then
    raise exception 'Shared deck hourly quota exceeded' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

create or replace function public.enforce_publication_quota()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_count integer;
begin
  if v_user_id is null then
    raise exception 'Authentication is required' using errcode = '42501';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_user_id::text || ':published_decks', 0)
  );
  select count(*) into v_count
  from public.published_decks
  where owner_id = v_user_id
    and created_at >= statement_timestamp() - interval '1 hour';
  if tg_op = 'INSERT' and v_count >= 30 then
    raise exception 'Publication hourly quota exceeded' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

create or replace function public.enforce_comment_quota()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_count integer;
begin
  if v_user_id is null then
    raise exception 'Authentication is required' using errcode = '42501';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_user_id::text || ':deck_comments', 0)
  );
  select count(*) into v_count
  from public.deck_comments
  where owner_id = v_user_id
    and created_at >= statement_timestamp() - interval '1 hour';
  if v_count >= 30 then
    raise exception 'Comment hourly quota exceeded' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

drop trigger if exists recall_shared_deck_owner on public.shared_decks;
create trigger recall_shared_deck_owner
before insert or update on public.shared_decks
for each row execute function public.force_shared_deck_owner();

drop trigger if exists recall_shared_deck_quota on public.shared_decks;
create trigger recall_shared_deck_quota
before insert on public.shared_decks
for each row execute function public.enforce_shared_deck_quota();

drop trigger if exists recall_publication_owner on public.published_decks;
create trigger recall_publication_owner
before insert or update on public.published_decks
for each row execute function public.force_publication_owner_and_author();

drop trigger if exists recall_publication_quota on public.published_decks;
create trigger recall_publication_quota
before insert on public.published_decks
for each row execute function public.enforce_publication_quota();

drop trigger if exists recall_publication_updated_at on public.published_decks;
create trigger recall_publication_updated_at
before update on public.published_decks
for each row execute function public.set_updated_at();

drop trigger if exists recall_rating_owner on public.deck_ratings;
create trigger recall_rating_owner
before insert or update on public.deck_ratings
for each row execute function public.force_rating_owner();

drop trigger if exists recall_rating_updated_at on public.deck_ratings;
create trigger recall_rating_updated_at
before update on public.deck_ratings
for each row execute function public.set_updated_at();

drop trigger if exists recall_comment_owner on public.deck_comments;
create trigger recall_comment_owner
before insert or update on public.deck_comments
for each row execute function public.force_comment_owner_and_author();

drop trigger if exists recall_comment_quota on public.deck_comments;
create trigger recall_comment_quota
before insert on public.deck_comments
for each row execute function public.enforce_comment_quota();

drop trigger if exists recall_comment_updated_at on public.deck_comments;
create trigger recall_comment_updated_at
before update on public.deck_comments
for each row execute function public.set_updated_at();

drop trigger if exists recall_streak_updated_at on public.streak_activity;
create trigger recall_streak_updated_at
before update on public.streak_activity
for each row execute function public.set_updated_at();

drop trigger if exists recall_streak_owner on public.streak_activity;
create trigger recall_streak_owner
before insert or update on public.streak_activity
for each row execute function public.force_streak_activity_owner();

create or replace function public.fetch_shared_deck(p_code text)
returns jsonb
language sql
security definer
set search_path = ''
stable
as $$
  select decks.payload
  from public.shared_decks as decks
  where decks.code = upper(btrim(p_code))
    and upper(btrim(p_code)) ~ '^[23456789ABCDEFGHJKMNPQRSTUVWXYZ]{8}$'
  limit 1
$$;

create or replace function public.deck_rating_summary(p_deck_id text)
returns table (
  average double precision,
  count bigint,
  your_stars integer
)
language sql
set search_path = ''
stable
as $$
  select
    coalesce(avg(ratings.stars)::double precision, 0),
    count(ratings.stars),
    max(ratings.stars) filter (where ratings.owner_id = (select auth.uid()))
  from public.deck_ratings as ratings
  where ratings.deck_id = p_deck_id
$$;

create or replace function public.record_study_activity(
  p_activity_date date default current_date,
  p_reviews_count integer default 1
)
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
begin
  if v_user_id is null then
    raise exception 'Authentication is required' using errcode = '42501';
  end if;
  if p_activity_date < current_date - 31 or p_activity_date > current_date then
    raise exception 'Activity date is outside the accepted sync window' using errcode = '22023';
  end if;
  if p_reviews_count < 1 or p_reviews_count > 10000 then
    raise exception 'Review count is outside the accepted range' using errcode = '22023';
  end if;

  insert into public.streak_activity (user_id, activity_date, reviews_count)
  values (v_user_id, p_activity_date, p_reviews_count)
  on conflict (user_id, activity_date) do update
  set reviews_count = least(
        10000,
        public.streak_activity.reviews_count + excluded.reviews_count
      ),
      updated_at = statement_timestamp();
end;
$$;

create or replace function public.streak_leaderboard(p_limit integer default 100)
returns table (
  user_id text,
  display_name text,
  avatar_emoji text,
  streak_days integer
)
language sql
security definer
set search_path = ''
stable
as $$
  with ordered_days as (
    select
      activity.user_id,
      activity.activity_date,
      activity.activity_date
        - row_number() over (
            partition by activity.user_id
            order by activity.activity_date
          )::integer as island
    from public.streak_activity as activity
    where activity.activity_date <= current_date
  ),
  streaks as (
    select
      ordered_days.user_id,
      max(ordered_days.activity_date) as last_day,
      count(*)::integer as streak_days
    from ordered_days
    group by ordered_days.user_id, ordered_days.island
  ),
  current_streaks as (
    select distinct on (streaks.user_id)
      streaks.user_id,
      streaks.streak_days
    from streaks
    where streaks.last_day >= current_date - 1
    order by streaks.user_id, streaks.last_day desc
  )
  select
    current_streaks.user_id::text,
    coalesce(profiles.display_name, 'Learner'),
    profiles.avatar_emoji,
    current_streaks.streak_days
  from current_streaks
  left join public.profiles as profiles
    on profiles.user_id = current_streaks.user_id
  order by current_streaks.streak_days desc, profiles.display_name asc nulls last
  limit greatest(1, least(coalesce(p_limit, 100), 100))
$$;

create or replace function public.delete_own_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
begin
  if v_user_id is null then
    raise exception 'Authentication is required' using errcode = '42501';
  end if;
  delete from auth.users where id = v_user_id;
  if not found then
    raise exception 'Authenticated user no longer exists' using errcode = 'P0002';
  end if;
end;
$$;

alter table public.profiles enable row level security;
alter table public.shared_decks enable row level security;
alter table public.published_decks enable row level security;
alter table public.deck_ratings enable row level security;
alter table public.deck_comments enable row level security;
alter table public.streak_activity enable row level security;

-- Remove the insecure policy from the previous manual setup, if it was used.
drop policy if exists "anon can publish" on public.shared_decks;

drop policy if exists profiles_public_read on public.profiles;
drop policy if exists profiles_read_own on public.profiles;
create policy profiles_read_own
on public.profiles for select
to authenticated
using ((select auth.uid()) = user_id);

drop policy if exists profiles_update_own on public.profiles;
create policy profiles_update_own
on public.profiles for update
to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

drop policy if exists shared_decks_read_own on public.shared_decks;
create policy shared_decks_read_own
on public.shared_decks for select
to authenticated
using ((select auth.uid()) = owner_id);

drop policy if exists shared_decks_insert_own on public.shared_decks;
create policy shared_decks_insert_own
on public.shared_decks for insert
to authenticated
with check ((select auth.uid()) = owner_id);

drop policy if exists shared_decks_delete_own on public.shared_decks;
create policy shared_decks_delete_own
on public.shared_decks for delete
to authenticated
using ((select auth.uid()) = owner_id);

drop policy if exists published_decks_public_read on public.published_decks;
create policy published_decks_public_read
on public.published_decks for select
to anon, authenticated
using (
  is_published
  and published_at <= statement_timestamp()
  and payload is not null
);

drop policy if exists published_decks_owner_read on public.published_decks;
create policy published_decks_owner_read
on public.published_decks for select
to authenticated
using ((select auth.uid()) = owner_id);

drop policy if exists published_decks_insert_own on public.published_decks;
create policy published_decks_insert_own
on public.published_decks for insert
to authenticated
with check (
  (select auth.uid()) = owner_id
  and category is not null
  and symbol is not null
  and tint_hex is not null
  and payload is not null
  and jsonb_typeof(payload) = 'object'
  and jsonb_typeof(payload -> 'cards') = 'array'
  and jsonb_array_length(payload -> 'cards') = card_count
  and (payload ->> 'formatVersion') ~ '^[0-9]+$'
  and pg_column_size(payload) <= 1048576
);

drop policy if exists published_decks_update_own on public.published_decks;
create policy published_decks_update_own
on public.published_decks for update
to authenticated
using ((select auth.uid()) = owner_id)
with check (
  (select auth.uid()) = owner_id
  and category is not null
  and symbol is not null
  and tint_hex is not null
  and payload is not null
  and jsonb_typeof(payload) = 'object'
  and jsonb_typeof(payload -> 'cards') = 'array'
  and jsonb_array_length(payload -> 'cards') = card_count
  and (payload ->> 'formatVersion') ~ '^[0-9]+$'
  and pg_column_size(payload) <= 1048576
);

drop policy if exists published_decks_delete_own on public.published_decks;
create policy published_decks_delete_own
on public.published_decks for delete
to authenticated
using ((select auth.uid()) = owner_id);

drop policy if exists deck_ratings_public_read on public.deck_ratings;
create policy deck_ratings_public_read
on public.deck_ratings for select
to anon, authenticated
using (
  exists (
    select 1
    from public.published_decks as decks
    where decks.deck_id = deck_ratings.deck_id
      and decks.is_published
      and decks.published_at <= statement_timestamp()
      and decks.payload is not null
  )
);

drop policy if exists deck_ratings_insert_own on public.deck_ratings;
create policy deck_ratings_insert_own
on public.deck_ratings for insert
to authenticated
with check (
  (select auth.uid()) = owner_id
  and exists (
    select 1
    from public.published_decks as decks
    where decks.deck_id = deck_ratings.deck_id
      and decks.is_published
      and decks.published_at <= statement_timestamp()
      and decks.payload is not null
  )
);

drop policy if exists deck_ratings_update_own on public.deck_ratings;
create policy deck_ratings_update_own
on public.deck_ratings for update
to authenticated
using ((select auth.uid()) = owner_id)
with check ((select auth.uid()) = owner_id);

drop policy if exists deck_ratings_delete_own on public.deck_ratings;
create policy deck_ratings_delete_own
on public.deck_ratings for delete
to authenticated
using ((select auth.uid()) = owner_id);

drop policy if exists deck_comments_public_read on public.deck_comments;
create policy deck_comments_public_read
on public.deck_comments for select
to anon, authenticated
using (
  exists (
    select 1
    from public.published_decks as decks
    where decks.deck_id = deck_comments.deck_id
      and decks.is_published
      and decks.published_at <= statement_timestamp()
      and decks.payload is not null
  )
);

drop policy if exists deck_comments_insert_own on public.deck_comments;
create policy deck_comments_insert_own
on public.deck_comments for insert
to authenticated
with check (
  (select auth.uid()) = owner_id
  and exists (
    select 1
    from public.published_decks as decks
    where decks.deck_id = deck_comments.deck_id
      and decks.is_published
      and decks.published_at <= statement_timestamp()
      and decks.payload is not null
  )
);

drop policy if exists deck_comments_update_own on public.deck_comments;
create policy deck_comments_update_own
on public.deck_comments for update
to authenticated
using ((select auth.uid()) = owner_id)
with check ((select auth.uid()) = owner_id);

drop policy if exists deck_comments_delete_own on public.deck_comments;
create policy deck_comments_delete_own
on public.deck_comments for delete
to authenticated
using ((select auth.uid()) = owner_id);

drop policy if exists streak_activity_read_own on public.streak_activity;
create policy streak_activity_read_own
on public.streak_activity for select
to authenticated
using ((select auth.uid()) = user_id);

drop policy if exists streak_activity_insert_own on public.streak_activity;
create policy streak_activity_insert_own
on public.streak_activity for insert
to authenticated
with check ((select auth.uid()) = user_id);

drop policy if exists streak_activity_update_own on public.streak_activity;
create policy streak_activity_update_own
on public.streak_activity for update
to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

drop policy if exists streak_activity_delete_own on public.streak_activity;
create policy streak_activity_delete_own
on public.streak_activity for delete
to authenticated
using ((select auth.uid()) = user_id);

revoke all on table public.profiles from anon, authenticated;
revoke all on table public.shared_decks from anon, authenticated;
revoke all on table public.published_decks from anon, authenticated;
revoke all on table public.deck_ratings from anon, authenticated;
revoke all on table public.deck_comments from anon, authenticated;
revoke all on table public.streak_activity from anon, authenticated;

grant select on table public.profiles to authenticated;
grant update (display_name, avatar_emoji, avatar_color, bio) on table public.profiles to authenticated;

grant select, insert, delete on table public.shared_decks to authenticated;
grant select on table public.published_decks to anon, authenticated;
grant insert, update, delete on table public.published_decks to authenticated;
grant select on table public.deck_ratings to anon, authenticated;
grant insert, update, delete on table public.deck_ratings to authenticated;
grant select on table public.deck_comments to anon, authenticated;
grant insert, update, delete on table public.deck_comments to authenticated;
grant select, insert, update, delete on table public.streak_activity to authenticated;

revoke execute on function public.fetch_shared_deck(text) from public;
revoke execute on function public.deck_rating_summary(text) from public;
revoke execute on function public.record_study_activity(date, integer) from public;
revoke execute on function public.streak_leaderboard(integer) from public;
revoke execute on function public.delete_own_account() from public;

grant execute on function public.fetch_shared_deck(text) to anon, authenticated;
grant execute on function public.deck_rating_summary(text) to anon, authenticated;
grant execute on function public.record_study_activity(date, integer) to authenticated;
grant execute on function public.streak_leaderboard(integer) to anon, authenticated;
grant execute on function public.delete_own_account() to authenticated;

-- Trigger-only helpers must never be callable as PostgREST RPCs.
revoke execute on function public.set_updated_at() from public, anon, authenticated;
revoke execute on function public.sync_auth_user_profile() from public, anon, authenticated;
revoke execute on function public.force_shared_deck_owner() from public, anon, authenticated;
revoke execute on function public.force_publication_owner_and_author() from public, anon, authenticated;
revoke execute on function public.force_rating_owner() from public, anon, authenticated;
revoke execute on function public.force_comment_owner_and_author() from public, anon, authenticated;
revoke execute on function public.force_streak_activity_owner() from public, anon, authenticated;
revoke execute on function public.enforce_shared_deck_quota() from public, anon, authenticated;
revoke execute on function public.enforce_publication_quota() from public, anon, authenticated;
revoke execute on function public.enforce_comment_quota() from public, anon, authenticated;

commit;
