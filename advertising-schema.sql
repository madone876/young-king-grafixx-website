begin;
create table public.ad_campaigns (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 business_name text not null check(char_length(business_name) between 1 and 120),
 destination_url text not null check(destination_url ~ '^https://'),
 description text not null check(char_length(description)<=1000),
 package text not null check(package in ('listing','standard','featured','premium','bundle')),
 price_cents integer generated always as (case package when 'listing' then 500 when 'standard' then 1000 when 'featured' then 2500 when 'premium' then 5000 when 'bundle' then 6000 end) stored,
 duration_days integer generated always as (case when package in ('listing','standard') then 7 else 30 end) stored,
 payment_status text not null default 'Unpaid' check(payment_status in ('Unpaid','Paid','Refunded')),
 payment_reference text,
 status text not null default 'Pending' check(status in ('Pending','Approved','Rejected','Paused')),
 starts_at timestamptz,
 ends_at timestamptz,
 artwork_path text,
 created_at timestamptz not null default now(),
 check(status <> 'Approved' or (payment_status='Paid' and nullif(trim(payment_reference),'') is not null and starts_at is not null and ends_at is not null and ends_at>starts_at))
);
alter table public.ad_campaigns enable row level security;
revoke all on public.ad_campaigns from anon,authenticated;
grant select on public.ad_campaigns to authenticated;
grant insert(user_id,business_name,destination_url,description,package) on public.ad_campaigns to authenticated;
grant update(payment_status,payment_reference,status,starts_at,ends_at,artwork_path) on public.ad_campaigns to authenticated;
create policy ad_owner_read on public.ad_campaigns for select to authenticated using(user_id=auth.uid() or public.is_staff());
create policy ad_owner_insert on public.ad_campaigns for insert to authenticated with check(user_id=auth.uid());
create policy ad_staff_update on public.ad_campaigns for update to authenticated using(public.is_staff()) with check(public.is_staff());
create function public.active_ads() returns table(id uuid,business_name text,destination_url text,description text,package text) language sql stable security definer set search_path='' as $$ select a.id,a.business_name,a.destination_url,a.description,a.package from public.ad_campaigns a where a.status='Approved' and a.payment_status='Paid' and now()>=a.starts_at and now()<a.ends_at $$;
revoke all on function public.active_ads() from public;
grant execute on function public.active_ads() to anon,authenticated;
commit;
