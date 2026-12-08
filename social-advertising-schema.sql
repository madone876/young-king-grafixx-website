begin;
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
commit;
