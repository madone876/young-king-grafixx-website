-- Run once on the existing YKG database, after schema.sql and staff setup.
-- If any advertising migrations were already applied, do not run this bundle.
begin;
-- advertising-schema.sql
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

-- social-advertising-schema.sql
alter table public.ad_campaigns add column social_promotions integer generated always as (case package when 'listing' then 1 when 'standard' then 2 when 'featured' then 4 else 8 end) stored;
create table public.ad_social_posts (
 id uuid primary key default gen_random_uuid(),
 campaign_id uuid not null references public.ad_campaigns(id) on delete cascade,
 promotion_number integer not null check(promotion_number between 1 and 8),
 platform text not null check(platform in ('Facebook','Instagram','TikTok','YouTube')),
 status text not null default 'Draft' check(status in ('Draft','Scheduled','Published','Failed','Cancelled')),
 scheduled_at timestamptz,
 published_at timestamptz,
 public_url text check(public_url is null or public_url ~ '^https://'),
 provider_post_id text,
 unique(campaign_id,promotion_number,platform),
 check(status <> 'Published' or published_at is not null)
);
alter table public.ad_social_posts enable row level security;
revoke all on public.ad_social_posts from anon,authenticated;
grant select on public.ad_social_posts to authenticated;
grant insert,update on public.ad_social_posts to authenticated;
create policy social_read on public.ad_social_posts for select to authenticated using(public.is_staff() or exists(select 1 from public.ad_campaigns c where c.id=campaign_id and c.user_id=auth.uid()));
create policy social_staff_insert on public.ad_social_posts for insert to authenticated with check(public.is_staff());
create policy social_staff_update on public.ad_social_posts for update to authenticated using(public.is_staff()) with check(public.is_staff());
create function public.validate_social_post() returns trigger language plpgsql set search_path='' as $$ declare c public.ad_campaigns%rowtype; begin select * into c from public.ad_campaigns where id=new.campaign_id; if not found or new.promotion_number>c.social_promotions then raise exception 'Invalid campaign promotion'; end if; if new.status in ('Scheduled','Published') and (c.status<>'Approved' or c.payment_status<>'Paid' or c.ends_at<=now() or (new.status='Scheduled' and (new.scheduled_at is null or new.scheduled_at<greatest(now(),c.starts_at) or new.scheduled_at>=c.ends_at))) then raise exception 'Campaign must be paid, approved and within its promotion period'; end if; return new; end; $$;
create trigger validate_social_post before insert or update on public.ad_social_posts for each row execute function public.validate_social_post();

-- ad-artwork-schema.sql
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values ('ad-artwork','ad-artwork',false,10485760,array['image/jpeg','image/png','image/webp']);
create policy ad_artwork_upload on storage.objects for insert to authenticated with check(bucket_id='ad-artwork' and (storage.foldername(name))[1]=auth.uid()::text and exists(select 1 from public.ad_campaigns c where c.id::text=(storage.foldername(name))[2] and c.user_id=auth.uid() and c.status='Pending'));
create policy ad_artwork_read on storage.objects for select to authenticated using(bucket_id='ad-artwork' and ((storage.foldername(name))[1]=auth.uid()::text or public.is_staff()));
create function public.is_active_ad_artwork(object_name text) returns boolean language sql stable security definer set search_path='' as $body$ select exists(select 1 from public.ad_campaigns c where c.artwork_path=object_name and c.status='Approved' and c.payment_status='Paid' and now()>=c.starts_at and now()<c.ends_at) $body$;
revoke all on function public.is_active_ad_artwork(text) from public;
grant execute on function public.is_active_ad_artwork(text) to anon,authenticated;
create policy ad_artwork_public_read on storage.objects for select to anon,authenticated using(bucket_id='ad-artwork' and public.is_active_ad_artwork(name));

-- ad-interface-schema.sql
create function public.attach_ad_artwork(campaign uuid,object_path text) returns void language plpgsql security definer set search_path='' as $$ begin
if not exists(select 1 from storage.objects where bucket_id='ad-artwork' and name=object_path) or split_part(object_path,'/',1)<>auth.uid()::text or split_part(object_path,'/',2)<>campaign::text then raise exception 'Invalid artwork'; end if;
update public.ad_campaigns set artwork_path=object_path where id=campaign and user_id=auth.uid() and status='Pending'; if not found then raise exception 'Campaign not editable'; end if; end; $$;
revoke all on function public.attach_ad_artwork(uuid,text) from public;
grant execute on function public.attach_ad_artwork(uuid,text) to authenticated;
create function public.active_ad_cards() returns table(id uuid,business_name text,destination_url text,description text,package text,artwork_path text) language sql stable security definer set search_path='' as $$ select a.id,a.business_name,a.destination_url,a.description,a.package,a.artwork_path from public.ad_campaigns a where a.status='Approved' and a.payment_status='Paid' and now()>=a.starts_at and now()<a.ends_at $$;
revoke all on function public.active_ad_cards() from public;
grant execute on function public.active_ad_cards() to anon,authenticated;

-- ad-analytics-schema.sql
create table public.ad_daily_metrics(campaign_id uuid references public.ad_campaigns(id) on delete cascade, day date not null, impressions bigint not null default 0, clicks bigint not null default 0, primary key(campaign_id,day));
alter table public.ad_daily_metrics enable row level security;
revoke all on public.ad_daily_metrics from anon,authenticated;
grant select on public.ad_daily_metrics to authenticated;
create policy ad_metrics_read on public.ad_daily_metrics for select to authenticated using(public.is_staff() or exists(select 1 from public.ad_campaigns c where c.id=campaign_id and c.user_id=auth.uid()));
create function public.record_ad_event(campaign uuid,event_kind text) returns void language plpgsql security definer set search_path='' as $$ begin if event_kind not in ('impression','click') or not exists(select 1 from public.ad_campaigns c where c.id=campaign and c.status='Approved' and c.payment_status='Paid' and now()>=c.starts_at and now()<c.ends_at) then return; end if; insert into public.ad_daily_metrics(campaign_id,day,impressions,clicks) values(campaign,current_date,(event_kind='impression')::int,(event_kind='click')::int) on conflict(campaign_id,day) do update set impressions=public.ad_daily_metrics.impressions+excluded.impressions,clicks=public.ad_daily_metrics.clicks+excluded.clicks; end; $$;
revoke all on function public.record_ad_event(uuid,text) from public;
grant execute on function public.record_ad_event(uuid,text) to anon,authenticated;
commit;
