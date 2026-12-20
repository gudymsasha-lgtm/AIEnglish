-- Sync cursor: the time the SERVER received the latest version of a row.
-- The app pulls "rows with synced_at after my cursor". A row's updated_at comes
-- from the phone's clock, so a change uploaded late from another device could
-- carry an old updated_at and be skipped; synced_at cannot, because only this
-- trigger sets it (any value the client sends is overwritten).

create function public.set_synced_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.synced_at := clock_timestamp();
  return new;
end;
$$;
revoke execute on function public.set_synced_at() from public, anon, authenticated;

do $$
declare
  t text;
begin
  foreach t in array array['interviews', 'interview_turns', 'mistakes', 'vocabulary_items'] loop
    execute format('alter table public.%I add column synced_at timestamptz not null default clock_timestamp()', t);
    execute format('create trigger set_synced_at before insert or update on public.%I for each row execute function public.set_synced_at()', t);
    execute format('create index %I on public.%I (user_id, synced_at)', t || '_user_synced_idx', t);
  end loop;
end $$;
