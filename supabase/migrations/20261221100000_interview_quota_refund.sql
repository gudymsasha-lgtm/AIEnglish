-- Gives back one AI call of an interview when the AI could not serve it
-- (provider rate limit), so a busy AI does not use up the 12 calls.
-- Never goes below zero; only the interview's owner can call it.

create function public.refund_ai_call(p_interview_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'not_signed_in';
  end if;
  update public.interview_starts set ai_calls = greatest(ai_calls - 1, 0)
    where interview_id = p_interview_id and user_id = uid;
  if not found then
    raise exception 'not_started';
  end if;
end $$;

revoke execute on function public.refund_ai_call(uuid) from public, anon;
grant execute on function public.refund_ai_call(uuid) to authenticated;
