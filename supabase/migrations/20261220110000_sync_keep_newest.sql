-- Conflict rule "the newer updated_at wins" on the server too.
-- If a phone sends a change older than the version already stored (it was
-- offline while another device changed the same row), the update is skipped.
-- The phone then pulls the newer version on its next sync.
-- Trigger names run in alphabetical order: keep_newest_change runs before
-- set_synced_at, so a skipped update does not move synced_at either.

create function public.keep_newest_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.updated_at < old.updated_at then
    return null;
  end if;
  return new;
end;
$$;
revoke execute on function public.keep_newest_change() from public, anon, authenticated;

do $$
declare
  t text;
begin
  foreach t in array array['interviews', 'interview_turns', 'mistakes', 'vocabulary_items'] loop
    execute format('create trigger keep_newest_change before update on public.%I for each row execute function public.keep_newest_change()', t);
  end loop;
end $$;
