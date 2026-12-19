-- AIEnglish initial schema. Mirrors the app's local drift tables (snake_case) plus user_id.
-- Row ids are UUIDs made on the phone, so sync can upsert by id. All times are timestamptz (UTC).

-- Positions the user can train for. Readable by every signed-in user.
create table public.positions (
  id text primary key,
  title_uk text not null,
  title_en text not null,
  sort_order int not null
);
alter table public.positions enable row level security;
create policy "positions are readable by signed-in users"
  on public.positions for select to authenticated using (true);

-- One profile per user, created automatically on sign-up.
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.profiles enable row level security;
create policy "own profile: select" on public.profiles
  for select to authenticated using ((select auth.uid()) = id);
create policy "own profile: update" on public.profiles
  for update to authenticated using ((select auth.uid()) = id) with check ((select auth.uid()) = id);

create function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id) values (new.id);
  return new;
end;
$$;
revoke execute on function public.handle_new_user() from public, anon, authenticated;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Interviews.
create table public.interviews (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  position_id text not null references public.positions (id),
  level text not null check (level in ('A2', 'B1', 'B2', 'C1')),
  status text not null check (status in ('inProgress', 'finished', 'abandoned')),
  started_at timestamptz not null,
  finished_at timestamptz,
  score int,
  updated_at timestamptz not null
);

-- One question of the interviewer and the user's answer.
create table public.interview_turns (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  interview_id uuid not null references public.interviews (id) on delete cascade,
  order_index int not null,
  question text not null,
  answer text,
  updated_at timestamptz not null,
  unique (interview_id, order_index)
);

-- A phrase with a mistake, its better version and why.
create table public.mistakes (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  interview_id uuid not null references public.interviews (id) on delete cascade,
  turn_id uuid not null references public.interview_turns (id) on delete cascade,
  original text not null,
  corrected text not null,
  explanation text not null,
  learned boolean not null default false,
  updated_at timestamptz not null
);

-- New words to learn.
create table public.vocabulary_items (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  interview_id uuid references public.interviews (id) on delete set null,
  word text not null,
  translation text not null,
  example text not null,
  learned boolean not null default false,
  updated_at timestamptz not null
);

-- The user's own data: full access to own rows only.
do $$
declare
  t text;
begin
  foreach t in array array['interviews', 'interview_turns', 'mistakes', 'vocabulary_items'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy "own rows: select" on public.%I for select to authenticated using ((select auth.uid()) = user_id)', t);
    execute format('create policy "own rows: insert" on public.%I for insert to authenticated with check ((select auth.uid()) = user_id)', t);
    execute format('create policy "own rows: update" on public.%I for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id)', t);
    execute format('create policy "own rows: delete" on public.%I for delete to authenticated using ((select auth.uid()) = user_id)', t);
    -- For sync: "my rows changed since X".
    execute format('create index %I on public.%I (user_id, updated_at)', t || '_user_updated_idx', t);
  end loop;
end $$;

create index interview_turns_interview_idx on public.interview_turns (interview_id);
create index interviews_position_idx on public.interviews (position_id);
create index mistakes_interview_idx on public.mistakes (interview_id);
create index mistakes_turn_idx on public.mistakes (turn_id);
create index vocabulary_items_interview_idx on public.vocabulary_items (interview_id);

-- Daily interview counter. Users may only read their own; only server code
-- (Edge Function with the service role, plan 4) writes it.
create table public.usage_daily (
  user_id uuid not null references auth.users (id) on delete cascade,
  day date not null,
  interviews_started int not null default 0,
  primary key (user_id, day)
);
alter table public.usage_daily enable row level security;
create policy "own usage: select" on public.usage_daily
  for select to authenticated using ((select auth.uid()) = user_id);
revoke insert, update, delete on public.usage_daily from anon, authenticated;
