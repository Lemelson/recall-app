\set ON_ERROR_STOP on

begin read only;

do $verification$
declare
  v_missing text[];
  v_count integer;
begin
  select array_agg(expected.name order by expected.name)
  into v_missing
  from (
    values
      ('profiles'),
      ('shared_decks'),
      ('published_decks'),
      ('deck_ratings'),
      ('deck_comments'),
      ('streak_activity')
  ) as expected(name)
  where to_regclass('public.' || expected.name) is null;

  if v_missing is not null then
    raise exception 'Missing Recall tables: %', v_missing;
  end if;

  select count(*) into v_count
  from pg_catalog.pg_class as classes
  join pg_catalog.pg_namespace as namespaces
    on namespaces.oid = classes.relnamespace
  where namespaces.nspname = 'public'
    and classes.relname in (
      'profiles', 'shared_decks', 'published_decks',
      'deck_ratings', 'deck_comments', 'streak_activity'
    )
    and classes.relrowsecurity;

  if v_count <> 6 then
    raise exception 'Expected RLS on 6 Recall tables, found %', v_count;
  end if;

  select count(*) into v_count
  from information_schema.columns
  where table_schema = 'public'
    and table_name = 'published_decks'
    and column_name in (
      'deck_id', 'owner_id', 'title', 'category', 'symbol', 'tint_hex',
      'summary', 'card_count', 'author_name', 'share_code', 'payload',
      'is_published', 'published_at'
    );

  if v_count <> 13 then
    raise exception 'published_decks rich payload contract is incomplete';
  end if;

  select count(*) into v_count
  from information_schema.routine_privileges
  where routine_schema = 'public'
    and routine_name in (
      'fetch_shared_deck', 'deck_rating_summary',
      'record_study_activity', 'streak_leaderboard',
      'delete_own_account'
    )
    and grantee in ('anon', 'authenticated');

  if v_count <> 8 then
    raise exception 'Expected 8 explicit Recall RPC grants, found %', v_count;
  end if;

  if exists (
    select 1
    from information_schema.routine_privileges
    where routine_schema = 'public'
      and routine_name = 'delete_own_account'
      and grantee = 'anon'
  ) then
    raise exception 'anon unexpectedly can execute delete_own_account';
  end if;

  if exists (
    select 1
    from information_schema.role_table_grants
    where table_schema = 'public'
      and grantee = 'anon'
      and table_name in (
        'profiles', 'shared_decks', 'published_decks',
        'deck_ratings', 'deck_comments', 'streak_activity'
      )
      and privilege_type in ('INSERT', 'UPDATE', 'DELETE')
  ) then
    raise exception 'anon unexpectedly has a Recall table write grant';
  end if;

  if exists (
    select 1
    from information_schema.role_table_grants
    where table_schema = 'public'
      and table_name = 'shared_decks'
      and grantee = 'anon'
      and privilege_type = 'SELECT'
  ) then
    raise exception 'anon unexpectedly can enumerate shared_decks';
  end if;

  if exists (
    select 1
    from information_schema.role_table_grants
    where table_schema = 'public'
      and table_name = 'profiles'
      and grantee = 'anon'
      and privilege_type = 'SELECT'
  ) then
    raise exception 'anon unexpectedly can enumerate profiles';
  end if;

  if not exists (
    select 1
    from pg_catalog.pg_trigger
    where tgrelid = 'public.deck_comments'::regclass
      and tgname = 'recall_comment_owner'
      and not tgisinternal
  ) then
    raise exception 'Comment owner/author derivation trigger is missing';
  end if;

  if not exists (
    select 1
    from pg_catalog.pg_trigger
    where tgrelid = 'public.deck_ratings'::regclass
      and tgname = 'recall_rating_owner'
      and not tgisinternal
  ) then
    raise exception 'Rating owner derivation trigger is missing';
  end if;
end;
$verification$;

rollback;
