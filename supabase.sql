create table if not exists public.axs_scan_history (
  id uuid primary key default gen_random_uuid(),
  masked_device_id text not null,
  battery_percent integer not null
    check (battery_percent between 0 and 100),
  actuation_count bigint not null
    check (actuation_count between 0 and 4294967295),
  created_at timestamptz not null default now(),
  last_scanned_at timestamptz not null default now()
);

alter table public.axs_scan_history
  add column if not exists last_scanned_at timestamptz not null default now();

alter table public.axs_scan_history
  drop constraint if exists axs_scan_history_masked_device_id_check;
alter table public.axs_scan_history
  drop constraint if exists axs_scan_history_masked_device_id_format;
alter table public.axs_scan_history
  add constraint axs_scan_history_masked_device_id_format
  check (masked_device_id ~ '^([0-9]{0,16}\*{4}|[0-9]{0,15}\*{5})$');

update public.axs_scan_history
set masked_device_id = left(masked_device_id, length(masked_device_id) - 5) || '*****'
where masked_device_id ~ '^[0-9]+\*{4}$';

do $migration$
declare
  dedupe_order text := 'last_scanned_at desc, id desc';
begin
  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'axs_scan_history'
      and column_name = 'created_at'
  ) then
    dedupe_order := 'last_scanned_at desc, created_at desc, id desc';
  end if;

  execute format(
    'with ranked_scans as (
       select id,
         row_number() over (
           partition by masked_device_id
           order by %s
         ) as row_number
       from public.axs_scan_history
     )
     delete from public.axs_scan_history
     where id in (select id from ranked_scans where row_number > 1)',
    dedupe_order
  );
end;
$migration$;

alter table public.axs_scan_history
  drop column if exists created_at;

create unique index if not exists axs_scan_history_masked_device_id_uidx
  on public.axs_scan_history (masked_device_id);
create index if not exists axs_scan_history_last_scanned_at_idx
  on public.axs_scan_history (last_scanned_at desc);

alter table public.axs_scan_history enable row level security;

revoke all on public.axs_scan_history from anon, authenticated;
grant usage on schema public to anon;
grant select on public.axs_scan_history to anon;

drop policy if exists "Anyone can read shared AXS scans"
  on public.axs_scan_history;
create policy "Anyone can read shared AXS scans"
  on public.axs_scan_history
  for select
  to anon
  using (true);

drop policy if exists "Anyone can add a masked AXS scan"
  on public.axs_scan_history;

create or replace function public.record_axs_scan(
  p_masked_device_id text,
  p_battery_percent integer,
  p_actuation_count bigint
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if p_masked_device_id is null
    or p_masked_device_id !~ '^[0-9]{0,15}\*{5}$' then
    raise exception 'Invalid masked device ID' using errcode = '22023';
  end if;

  if p_battery_percent is null or p_battery_percent not between 0 and 100 then
    raise exception 'Invalid battery percentage' using errcode = '22023';
  end if;

  if p_actuation_count is null or p_actuation_count not between 0 and 4294967295 then
    raise exception 'Invalid actuation count' using errcode = '22023';
  end if;

  insert into public.axs_scan_history (
    masked_device_id,
    battery_percent,
    actuation_count,
    last_scanned_at
  )
  values (
    p_masked_device_id,
    p_battery_percent,
    p_actuation_count,
    pg_catalog.now()
  )
  on conflict (masked_device_id) do update
  set
    battery_percent = excluded.battery_percent,
    actuation_count = excluded.actuation_count,
    last_scanned_at = pg_catalog.now();
end;
$function$;

revoke all on function public.record_axs_scan(text, integer, bigint)
  from public, anon, authenticated;
grant execute on function public.record_axs_scan(text, integer, bigint)
  to anon;

create table if not exists public.axs_site_stats (
  singleton boolean primary key default true check (singleton),
  total_visits bigint not null default 0 check (total_visits >= 0)
);

insert into public.axs_site_stats (singleton, total_visits)
values (true, 0)
on conflict (singleton) do nothing;

alter table public.axs_site_stats enable row level security;
revoke all on public.axs_site_stats from public, anon, authenticated;

create or replace function public.record_site_visit()
returns bigint
language plpgsql
volatile
security definer
set search_path = ''
as $function$
declare
  current_total bigint;
begin
  insert into public.axs_site_stats (singleton, total_visits)
  values (true, 1)
  on conflict (singleton) do update
  set total_visits = public.axs_site_stats.total_visits + 1
  returning total_visits into current_total;

  return current_total;
end;
$function$;

revoke all on function public.record_site_visit()
  from public, anon, authenticated;
grant execute on function public.record_site_visit()
  to anon;

notify pgrst, 'reload schema';
