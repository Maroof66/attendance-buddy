-- Replace the opt-in directory with a private, authenticated same-year leaderboard.
drop view if exists public.student_directory;

drop policy if exists "Profiles are readable by owner or opted-in directory members" on public.profiles;
create policy "Profiles are readable by owner" on public.profiles
  for select to authenticated
  using ((select auth.uid()) = id);

alter table public.profiles drop column if exists directory_visible;

create or replace function public.community_attendance_leaderboard()
returns table (
  rank_position bigint,
  display_name text,
  overall_percent integer,
  attended_sessions bigint,
  total_sessions bigint,
  is_you boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := auth.uid();
  v_year text;
  v_today date := (now() at time zone 'Asia/Kolkata')::date;
  v_time time := (now() at time zone 'Asia/Kolkata')::time;
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;

  select p.academic_year into v_year
  from public.profiles p where p.id = v_user_id;

  if v_year is null then return; end if;

  return query
  with cohort as (
    select p.id, p.display_name,
      coalesce(w.workspace, '{}'::jsonb) as workspace,
      coalesce(nullif(w.workspace->>'startDate', '')::date, v_today) as start_date,
      coalesce(nullif(w.workspace->>'endDate', '')::date, v_today) as end_date,
      coalesce(w.workspace->>'mode', 'present') as attendance_mode
    from public.profiles p
    left join public.user_workspaces w on w.user_id = p.id
    where p.academic_year = v_year and btrim(p.display_name) <> ''
  ),
  scheduled as (
    select c.id, c.display_name, c.attendance_mode,
      d.session_day::date as session_date,
      s.value as session,
      c.workspace->'records'->to_char(d.session_day, 'YYYY-MM-DD')->>(s.value->>'id') as record_status
    from cohort c
    cross join lateral generate_series(c.start_date::timestamp, least(c.end_date, v_today)::timestamp, interval '1 day') as d(session_day)
    cross join lateral jsonb_array_elements(
      case when jsonb_typeof(c.workspace->'timetable') = 'array' then c.workspace->'timetable' else '[]'::jsonb end
    ) as s(value)
    where extract(dow from d.session_day)::integer = nullif(s.value->>'day', '')::integer
      and not (coalesce(c.workspace->'holidays', '{}'::jsonb) ? to_char(d.session_day, 'YYYY-MM-DD'))
      and (d.session_day::date < v_today
        or coalesce(nullif(s.value->>'endTime', ''), nullif(s.value->>'time', ''))::time <= v_time)
  ),
  totals as (
    select c.id, c.display_name,
      count(s.session_date) filter (where case
        when s.record_status in ('present', 'absent') then true
        when s.record_status = 'blank' then false
        else c.attendance_mode <> 'manual' end)::bigint as held,
      count(s.session_date) filter (where s.record_status = 'present'
        or (s.record_status is null and c.attendance_mode = 'present'))::bigint as attended
    from cohort c left join scheduled s on s.id = c.id
    group by c.id, c.display_name
  ),
  ranked as (
    select t.*, rank() over (order by case when t.held = 0 then 1 else 0 end,
      round(t.attended::numeric * 100 / nullif(t.held, 0)) desc nulls last) as position
    from totals t
  )
  select case when r.held = 0 then null else r.position end,
    r.display_name,
    case when r.held = 0 then null else round(r.attended::numeric * 100 / r.held)::integer end,
    r.attended, r.held, r.id = v_user_id
  from ranked r
  order by case when r.held = 0 then 1 else 0 end,
    round(r.attended::numeric * 100 / nullif(r.held, 0)) desc nulls last,
    r.display_name asc;
end;
$function$;

revoke all on function public.community_attendance_leaderboard() from public, anon;
grant execute on function public.community_attendance_leaderboard() to authenticated;
