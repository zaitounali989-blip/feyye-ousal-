-- Database "Feyye Ousal". Ma 7ada bye2ra aw byektob 3al tables deghre, bas 3abr l functions.
create extension if not exists pg_cron;
create extension if not exists pg_net;

create table public.reports (
  id bigint generated always as identity primary key,
  lat double precision not null check (lat between 33.0 and 34.75),
  lng double precision not null check (lng between 35.0 and 36.7),
  reason text not null check (reason in ('protest','accident','snow','works','other')),
  road jsonb not null default '[]',
  created_at timestamptz not null default now()
);
create index reports_created_at on public.reports (created_at);
create table public.votes (
  report_id bigint not null references public.reports(id) on delete cascade,
  device_id uuid not null,
  closed boolean not null,
  voted_at timestamptz not null default now(),
  primary key (report_id, device_id)
);
create index votes_device on public.votes (device_id, voted_at);
create table public.news (
  id int primary key check (id = 1),
  data jsonb not null
);
alter table public.reports enable row level security;
alter table public.votes enable row level security;
alter table public.news enable row level security;
revoke all on public.reports, public.votes, public.news from anon, authenticated;

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
create table private.cron_secret (id int primary key check (id = 1), secret text not null);
insert into private.cron_secret values (1, gen_random_uuid()::text || gen_random_uuid()::text);

-- Khat l tari2: noqat 2aribe men l report bas, w 2add ma32oul.
create function public.clean_road(p_road jsonb, p_lat double precision, p_lng double precision)
returns jsonb language plpgsql immutable set search_path = '' as $$
begin
  if p_road is null or jsonb_typeof(p_road) <> 'array' or length(p_road::text) > 8000 or exists (
    select 1 from jsonb_array_elements(p_road) l, jsonb_array_elements(l) p
    where jsonb_array_length(p) <> 2
       or abs((p->>0)::double precision - p_lat) > 0.006
       or abs((p->>1)::double precision - p_lng) > 0.007
  ) then return '[]'; end if;
  return p_road;
exception when others then return '[]';
end $$;

create function public.active_reports()
returns table (id bigint, lat double precision, lng double precision, reason text, road jsonb, confirmations int, last_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select r.id, r.lat, r.lng, r.reason, r.road,
         (count(*) filter (where v.closed))::int,
         max(v.voted_at) filter (where v.closed)
  from public.reports r join public.votes v on v.report_id = r.id
  where v.voted_at > now() - interval '3 hours'
  group by r.id
  -- Byekhtefe iza 2 aw aktar 2alo "fat7et" w hene 3al 2alile 2add li 2alo "msakkra".
  having count(*) filter (where v.closed) > 0
     and not (count(*) filter (where not v.closed) >= 2
              and count(*) filter (where not v.closed) >= count(*) filter (where v.closed))
$$;

create function public.vote_report(p_report bigint, p_device uuid, p_closed boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.active_reports() a where a.id = p_report) then
    raise exception 'report is not active';
  end if;
  if (select count(*) from public.votes where device_id = p_device and voted_at > now() - interval '1 hour') >= 20 then
    raise exception 'too many votes';
  end if;
  insert into public.votes (report_id, device_id, closed) values (p_report, p_device, p_closed)
  on conflict (report_id, device_id) do update set closed = excluded.closed, voted_at = now();
end $$;

create function public.submit_report(p_lat double precision, p_lng double precision, p_reason text, p_device uuid, p_road jsonb default '[]')
returns bigint language plpgsql security definer set search_path = '' as $$
declare rid bigint;
begin
  -- Report wara l tene, la ma yotla3o tnen la nafs l mawke3.
  perform pg_advisory_xact_lock(7201720);
  if (select count(*) from public.votes where device_id = p_device and voted_at > now() - interval '1 hour') >= 10
     or (select count(*) from public.reports where created_at > now() - interval '1 hour') >= 500 then
    raise exception 'too many reports';
  end if;
  -- Report 2arib (~200m) mawjoud? E3tebro ta2kid, mesh report jdid.
  select a.id into rid from public.active_reports() a
  where abs(a.lat - p_lat) < 0.0018 and abs(a.lng - p_lng) < 0.0022
  order by abs(a.lat - p_lat) + abs(a.lng - p_lng) limit 1;
  if rid is null then
    insert into public.reports (lat, lng, reason, road)
    values (p_lat, p_lng, p_reason, public.clean_road(p_road, p_lat, p_lng)) returning reports.id into rid;
  end if;
  insert into public.votes (report_id, device_id, closed) values (rid, p_device, true)
  on conflict (report_id, device_id) do update set closed = true, voted_at = now();
  return rid;
end $$;

create function public.get_news() returns jsonb
language sql stable security definer set search_path = '' as $$ select data from public.news where id = 1 $$;

-- La function l akhbar bas (service_role).
create function public.check_cron_secret(p_secret text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from private.cron_secret where secret = p_secret) $$;
create function public.save_news(p_data jsonb) returns void
language sql security definer set search_path = '' as $$
  insert into public.news values (1, p_data) on conflict (id) do update set data = excluded.data $$;

revoke execute on function public.clean_road(jsonb, double precision, double precision), public.active_reports(),
  public.vote_report(bigint, uuid, boolean), public.submit_report(double precision, double precision, text, uuid, jsonb),
  public.get_news(), public.check_cron_secret(text), public.save_news(jsonb) from public, anon, authenticated;
grant execute on function public.active_reports(), public.vote_report(bigint, uuid, boolean),
  public.submit_report(double precision, double precision, text, uuid, jsonb), public.get_news() to anon;
grant execute on function public.get_news(), public.check_cron_secret(text), public.save_news(jsonb) to service_role;

-- L reports l 2adime btenma7a ba3d 7 iyyem.
select cron.schedule('delete-old-reports', '17 3 * * *', $$delete from public.reports where created_at < now() - interval '7 days'$$);

-- Check l akhbar kel 10 d2aye2.
select cron.schedule('fetch-news', '*/10 * * * *', $$
  select net.http_post(
    url := 'https://vvnnizqzldcgqsammyej.supabase.co/functions/v1/fetch-news',
    headers := jsonb_build_object('content-type', 'application/json', 'x-cron-secret', (select secret from private.cron_secret where id = 1)),
    body := '{}'::jsonb,
    timeout_milliseconds := 60000
  )$$);

-- L archive: shuf migration "closure_archive" b Supabase (closure_log, private.log_point, save_news, get_history).
