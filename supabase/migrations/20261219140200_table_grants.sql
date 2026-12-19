-- This project does not grant table privileges to API roles by default,
-- so signed-in users get exactly what the app needs. RLS still limits rows.
grant select on public.positions to authenticated;
grant select, update on public.profiles to authenticated;
grant select, insert, update, delete
  on public.interviews, public.interview_turns, public.mistakes, public.vocabulary_items
  to authenticated;
grant select on public.usage_daily to authenticated;
