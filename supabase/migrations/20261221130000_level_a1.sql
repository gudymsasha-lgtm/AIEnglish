-- Beginner level A1 next to A2, B1, B2, C1 (Alex, 2026-12-21).
alter table public.interviews drop constraint interviews_level_check;
alter table public.interviews
  add constraint interviews_level_check check (level in ('A1', 'A2', 'B1', 'B2', 'C1'));
