-- Daily interview limit check. Run as the database owner (Supabase SQL editor or MCP execute_sql).
-- Every failed check raises an exception; ends with rollback, so nothing stays behind.
begin;

insert into auth.users (id, email, aud, role)
values ('00000000-0000-0000-0000-00000000000a', 'quota-a@test.local', 'authenticated', 'authenticated'),
       ('00000000-0000-0000-0000-00000000000b', 'quota-b@test.local', 'authenticated', 'authenticated');

-- Yesterday's (UTC) counter is full: it must not block today.
insert into public.usage_daily (user_id, day, interviews_started)
values ('00000000-0000-0000-0000-00000000000a', (now() at time zone 'utc')::date - 1, 3);

-- Expects `sql` to fail with exactly `expected` as the message.
create function pg_temp.expect_error(sql text, expected text) returns void
language plpgsql as $$
begin
  execute sql;
  raise exception 'expected error "%", but "%" succeeded', expected, sql;
exception when others then
  if sqlerrm <> expected then
    raise exception 'expected error "%", got "%" from "%"', expected, sqlerrm, sql;
  end if;
end $$;

set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-00000000000a","role":"authenticated"}', true);

do $$
begin
  if public.begin_interview('00000000-0000-0000-0000-0000000000a1') <> 2 then
    raise exception 'quota: first start must leave 2';
  end if;
  -- Resuming the same interview does not count again.
  if public.begin_interview('00000000-0000-0000-0000-0000000000a1') <> 2 then
    raise exception 'quota: resuming must not count again';
  end if;
  if public.begin_interview('00000000-0000-0000-0000-0000000000a2') <> 1 then
    raise exception 'quota: second start must leave 1';
  end if;
  if public.begin_interview('00000000-0000-0000-0000-0000000000a3') <> 0 then
    raise exception 'quota: third start must leave 0';
  end if;
  if (select interviews_started from public.usage_daily
      where day = (now() at time zone 'utc')::date) <> 3 then
    raise exception 'quota: today''s counter must be 3';
  end if;
end $$;

select pg_temp.expect_error(
  $$select public.begin_interview('00000000-0000-0000-0000-0000000000a4')$$,
  'daily_limit_reached');

-- AI calls: only for a started interview, at most 12 per interview.
select pg_temp.expect_error(
  $$select public.count_ai_call('00000000-0000-0000-0000-0000000000a9')$$,
  'not_started');

do $$
begin
  for i in 1..12 loop
    perform public.count_ai_call('00000000-0000-0000-0000-0000000000a1');
  end loop;
end $$;

select pg_temp.expect_error(
  $$select public.count_ai_call('00000000-0000-0000-0000-0000000000a1')$$,
  'too_many_calls');

-- A refunded call (AI was busy) can be used again, once.
select public.refund_ai_call('00000000-0000-0000-0000-0000000000a1');
select public.count_ai_call('00000000-0000-0000-0000-0000000000a1');
select pg_temp.expect_error(
  $$select public.count_ai_call('00000000-0000-0000-0000-0000000000a1')$$,
  'too_many_calls');
-- Never below zero.
do $$
begin
  for i in 1..15 loop
    perform public.refund_ai_call('00000000-0000-0000-0000-0000000000a2');
  end loop;
  if (select ai_calls from public.interview_starts
      where interview_id = '00000000-0000-0000-0000-0000000000a2') <> 0 then
    raise exception 'quota: ai_calls must not go below zero';
  end if;
end $$;

-- The phone cannot write the bookkeeping tables directly.
select pg_temp.expect_error(
  $$update public.interview_starts set ai_calls = 0$$,
  'permission denied for table interview_starts');

-- User B: sees nothing of A's, cannot use or take over A's interview.
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-00000000000b","role":"authenticated"}', true);

do $$
begin
  if (select count(*) from public.interview_starts) <> 0 then
    raise exception 'RLS: B must not see A''s interview starts';
  end if;
end $$;

select pg_temp.expect_error(
  $$select public.count_ai_call('00000000-0000-0000-0000-0000000000a2')$$,
  'not_started');
select pg_temp.expect_error(
  $$select public.refund_ai_call('00000000-0000-0000-0000-0000000000a2')$$,
  'not_started');
select pg_temp.expect_error(
  $$select public.begin_interview('00000000-0000-0000-0000-0000000000a2')$$,
  'not_your_interview');

-- Nobody signed in: refused.
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
select pg_temp.expect_error(
  $$select public.begin_interview('00000000-0000-0000-0000-0000000000b1')$$,
  'not_signed_in');

select 'quota_check passed' as result;
rollback;
