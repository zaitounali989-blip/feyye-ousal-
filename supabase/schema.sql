-- Naffez hal file marra we7de b Supabase > SQL Editor.
create table if not exists reports (
  id bigint generated always as identity primary key,
  lat double precision not null check (lat between 33.0 and 34.75),
  lng double precision not null check (lng between 35.0 and 36.7),
  reason text not null check (reason in ('protest','accident','snow','works','other')),
  created_at timestamptz not null default now()
);
create table if not exists votes (
  report_id bigint not null references reports(id) on delete cascade,
  device_id uuid not null,
  closed boolean not null,
  voted_at timestamptz not null default now(),
  primary key (report_id, device_id)
);
-- Ma 7ada bye2ra aw byektob 3al tables deghre, bas 3abr l functions.
alter table reports enable row level security;
alter table votes enable row level security;

create or replace function active_reports()
returns table (id bigint, lat double precision, lng double precision, reason text, confirmations int, last_at timestamptz)
language sql stable security definer set search_path = public as $$
  select r.id, r.lat, r.lng, r.reason,
         (count(*) filter (where v.closed))::int,
         max(v.voted_at) filter (where v.closed)
  from reports r join votes v on v.report_id = r.id
  where v.voted_at > now() - interval '3 hours'
  group by r.id
  -- Byekhtefe iza 2 aw aktar 2alo "fat7et" w hene 3al 2alile 2add li 2alo "msakkra".
  having count(*) filter (where v.closed) > 0
     and not (count(*) filter (where not v.closed) >= 2
              and count(*) filter (where not v.closed) >= count(*) filter (where v.closed))
$$;

create or replace function vote_report(p_report bigint, p_device uuid, p_closed boolean)
returns void language sql security definer set search_path = public as $$
  insert into votes (report_id, device_id, closed) values (p_report, p_device, p_closed)
  on conflict (report_id, device_id) do update set closed = excluded.closed, voted_at = now()
$$;

create or replace function submit_report(p_lat double precision, p_lng double precision, p_reason text, p_device uuid)
returns bigint language plpgsql security definer set search_path = public as $$
declare rid bigint;
begin
  if (select count(*) from votes where device_id = p_device and voted_at > now() - interval '1 hour') >= 10 then
    raise exception 'too many reports';
  end if;
  -- Report 2arib (~200m) mawjoud? E3tebro ta2kid, mesh report jdid.
  select a.id into rid from active_reports() a
  where abs(a.lat - p_lat) < 0.0018 and abs(a.lng - p_lng) < 0.0022
  order by abs(a.lat - p_lat) + abs(a.lng - p_lng) limit 1;
  if rid is null then
    insert into reports (lat, lng, reason) values (p_lat, p_lng, p_reason) returning reports.id into rid;
  end if;
  perform vote_report(rid, p_device, true);
  return rid;
end $$;

grant execute on function active_reports(), vote_report(bigint, uuid, boolean),
  submit_report(double precision, double precision, text, uuid) to anon;
