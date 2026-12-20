-- Daily interview limit and per-interview AI call cap.
-- Only the server decides: the phone can read its own numbers but never write them.
-- Limit: 3 interviews per UTC day. An interview counts once, when it starts;
-- resuming it does not count again; an abandoned one still counts.
-- AI calls: at most 12 per interview (start + up to 8 answers + a few retries).

create table public.interview_starts (
  interview_id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  day date not null,
  ai_calls int not null default 0,
  created_at timestamptz not null default now()
);
alter table public.interview_starts enable row level security;
create policy "own interview starts: select" on public.interview_starts
  for select to authenticated using ((select auth.uid()) = user_id);
revoke all on public.interview_starts from anon, authenticated;
grant select on public.interview_starts to authenticated;
create index interview_starts_user_idx on public.interview_starts (user_id);

-- Starts (or resumes) an interview. Returns how many starts are left today.
-- Errors: not_signed_in, not_your_interview, daily_limit_reached.
create function public.begin_interview(p_interview_id uuid)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  today date := (now() at time zone 'utc')::date;
  started int;
  owner uuid;
begin
  if uid is null then
    raise exception 'not_signed_in';
  end if;

  -- Lock today's counter row so two starts at the same moment cannot both pass.
  insert into public.usage_daily (user_id, day) values (uid, today)
    on conflict (user_id, day) do nothing;
  select interviews_started into started from public.usage_daily
    where user_id = uid and day = today
    for update;

  select user_id into owner from public.interview_starts
    where interview_id = p_interview_id;
  if owner is not null then
    if owner <> uid then
      raise exception 'not_your_interview';
    end if;
    return greatest(3 - started, 0);
  end if;

  if started >= 3 then
    raise exception 'daily_limit_reached';
  end if;

  insert into public.interview_starts (interview_id, user_id, day)
    values (p_interview_id, uid, today);
  update public.usage_daily set interviews_started = started + 1
    where user_id = uid and day = today;
  return 3 - (started + 1);
end $$;

-- Counts one AI call for a started interview.
-- Errors: not_signed_in, not_started, too_many_calls.
create function public.count_ai_call(p_interview_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  calls int;
begin
  if uid is null then
    raise exception 'not_signed_in';
  end if;

  select ai_calls into calls from public.interview_starts
    where interview_id = p_interview_id and user_id = uid
    for update;
  if not found then
    raise exception 'not_started';
  end if;
  if calls >= 12 then
    raise exception 'too_many_calls';
  end if;

  update public.interview_starts set ai_calls = calls + 1
    where interview_id = p_interview_id;
end $$;

revoke execute on function public.begin_interview(uuid) from public, anon;
revoke execute on function public.count_ai_call(uuid) from public, anon;
grant execute on function public.begin_interview(uuid) to authenticated;
grant execute on function public.count_ai_call(uuid) to authenticated;
