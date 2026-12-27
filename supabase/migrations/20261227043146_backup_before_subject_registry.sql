-- Captures a private, row-for-row snapshot of the app's public data before
-- introducing stable subject IDs. This does not modify the live application tables.
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table if not exists private.subject_registry_pre_migration_snapshots (
  snapshot_id uuid primary key,
  captured_at timestamptz not null default now(),
  profile_rows integer not null,
  workspace_rows integer not null,
  pending_registration_rows integer not null,
  profiles_md5 text not null,
  workspaces_md5 text not null,
  pending_registrations_md5 text not null,
  purpose text not null
);

create table if not exists private.subject_registry_pre_migration_backup (
  snapshot_id uuid not null references private.subject_registry_pre_migration_snapshots(snapshot_id),
  source_table text not null check (source_table in ('profiles','user_workspaces','pending_registrations')),
  row_key text not null,
  row_data jsonb not null,
  primary key (snapshot_id, source_table, row_key)
);

revoke all on all tables in schema private from public, anon, authenticated;
alter default privileges in schema private revoke all on tables from public, anon, authenticated;

do $$
declare
  v_snapshot_id uuid := gen_random_uuid();
begin
  insert into private.subject_registry_pre_migration_snapshots (
    snapshot_id, profile_rows, workspace_rows, pending_registration_rows,
    profiles_md5, workspaces_md5, pending_registrations_md5, purpose
  )
  select
    v_snapshot_id,
    (select count(*) from public.profiles),
    (select count(*) from public.user_workspaces),
    (select count(*) from public.pending_registrations),
    (select md5(coalesce(string_agg(to_jsonb(p)::text, E'\\n' order by p.id::text), '')) from public.profiles p),
    (select md5(coalesce(string_agg(to_jsonb(w)::text, E'\\n' order by w.user_id::text), '')) from public.user_workspaces w),
    (select md5(coalesce(string_agg(to_jsonb(r)::text, E'\\n' order by r.email), '')) from public.pending_registrations r),
    'Pre-subject-registry snapshot of all application public tables';

  insert into private.subject_registry_pre_migration_backup(snapshot_id, source_table, row_key, row_data)
  select v_snapshot_id, 'profiles', p.id::text, to_jsonb(p) from public.profiles p
  union all
  select v_snapshot_id, 'user_workspaces', w.user_id::text, to_jsonb(w) from public.user_workspaces w
  union all
  select v_snapshot_id, 'pending_registrations', r.email, to_jsonb(r) from public.pending_registrations r;
end $$;
