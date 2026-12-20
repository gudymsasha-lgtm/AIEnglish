-- Row Level Security check. Run as the database owner (Supabase SQL editor or MCP execute_sql).
-- Every failed check raises an exception; ends with rollback, so nothing stays behind.
begin;

insert into auth.users (id, email, aud, role)
values ('00000000-0000-0000-0000-00000000000a', 'rls-a@test.local', 'authenticated', 'authenticated'),
       ('00000000-0000-0000-0000-00000000000b', 'rls-b@test.local', 'authenticated', 'authenticated');

set local role authenticated;

-- User A writes an interview.
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-00000000000a","role":"authenticated"}', true);

insert into public.interviews (id, position_id, level, status, started_at, updated_at)
values ('00000000-0000-0000-0000-0000000000a1', 'flutter_dev', 'B1', 'inProgress', now(), now());

do $$
begin
  if (select count(*) from public.interviews) <> 1 then
    raise exception 'RLS: A must see own interview';
  end if;
  if (select user_id from public.interviews) <> '00000000-0000-0000-0000-00000000000a' then
    raise exception 'RLS: user_id must default to the signed-in user';
  end if;
end $$;

-- Sync cursor: the server sets synced_at itself, the phone cannot.
do $$
declare
  first_synced timestamptz;
begin
  insert into public.vocabulary_items (id, word, translation, example, updated_at, synced_at)
  values ('00000000-0000-0000-0000-0000000000a2', 'deadline', 'термін', 'We met the deadline.',
          now(), '2000-01-01');
  select synced_at into first_synced from public.vocabulary_items
    where id = '00000000-0000-0000-0000-0000000000a2';
  if first_synced < now() - interval '1 minute' then
    raise exception 'sync: synced_at must be set by the server, not the client';
  end if;

  update public.vocabulary_items set learned = true
    where id = '00000000-0000-0000-0000-0000000000a2';
  if (select synced_at from public.vocabulary_items
        where id = '00000000-0000-0000-0000-0000000000a2') <= first_synced then
    raise exception 'sync: synced_at must grow on every update';
  end if;
end $$;

-- Conflict rule: an older change never overwrites a newer one.
do $$
begin
  insert into public.vocabulary_items (id, word, translation, example, updated_at)
  values ('00000000-0000-0000-0000-0000000000a3', 'newest', 't', 'e', '2026-12-20T12:00:00Z');
  insert into public.vocabulary_items (id, word, translation, example, updated_at)
  values ('00000000-0000-0000-0000-0000000000a3', 'older', 't', 'e', '2026-12-20T11:00:00Z')
  on conflict (id) do update set word = excluded.word, updated_at = excluded.updated_at;
  if (select word from public.vocabulary_items
        where id = '00000000-0000-0000-0000-0000000000a3') <> 'newest' then
    raise exception 'sync: an older change must not overwrite a newer one';
  end if;

  insert into public.vocabulary_items (id, word, translation, example, updated_at)
  values ('00000000-0000-0000-0000-0000000000a3', 'newer still', 't', 'e', '2026-12-20T13:00:00Z')
  on conflict (id) do update set word = excluded.word, updated_at = excluded.updated_at;
  if (select word from public.vocabulary_items
        where id = '00000000-0000-0000-0000-0000000000a3') <> 'newer still' then
    raise exception 'sync: a newer change must be stored';
  end if;
end $$;

-- User B must not see or change it.
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-00000000000b","role":"authenticated"}', true);

do $$
declare
  changed int;
begin
  if (select count(*) from public.interviews) <> 0 then
    raise exception 'RLS: B sees rows of A';
  end if;

  update public.interviews set score = 1;
  get diagnostics changed = row_count;
  if changed <> 0 then
    raise exception 'RLS: B changed rows of A';
  end if;

  begin
    insert into public.interviews (id, user_id, position_id, level, status, started_at, updated_at)
    values ('00000000-0000-0000-0000-0000000000b9', '00000000-0000-0000-0000-00000000000a',
            'qa_engineer', 'B1', 'inProgress', now(), now());
    raise exception 'RLS: B inserted a row owned by A';
  exception when insufficient_privilege then null;
  end;

  if (select count(*) from public.positions) <> 10 then
    raise exception 'positions: expected 10 rows';
  end if;

  if (select count(*) from public.profiles) <> 1 then
    raise exception 'RLS: B must see only own profile (created by trigger)';
  end if;

  begin
    insert into public.usage_daily (user_id, day)
    values ('00000000-0000-0000-0000-00000000000b', current_date);
    raise exception 'RLS: user wrote own usage_daily counter';
  exception when insufficient_privilege then null;
  end;
end $$;

rollback;
