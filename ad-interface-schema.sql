begin;
create function public.attach_ad_artwork(campaign uuid,object_path text) returns void language plpgsql security definer set search_path='' as $$ begin
if not exists(select 1 from storage.objects where bucket_id='ad-artwork' and name=object_path) or split_part(object_path,'/',1)<>auth.uid()::text or split_part(object_path,'/',2)<>campaign::text then raise exception 'Invalid artwork'; end if;
update public.ad_campaigns set artwork_path=object_path where id=campaign and user_id=auth.uid() and status='Pending'; if not found then raise exception 'Campaign not editable'; end if; end; $$;
revoke all on function public.attach_ad_artwork(uuid,text) from public;
grant execute on function public.attach_ad_artwork(uuid,text) to authenticated;
create function public.active_ad_cards() returns table(id uuid,business_name text,destination_url text,description text,package text,artwork_path text) language sql stable security definer set search_path='' as $$ select a.id,a.business_name,a.destination_url,a.description,a.package,a.artwork_path from public.ad_campaigns a where a.status='Approved' and a.payment_status='Paid' and now()>=a.starts_at and now()<a.ends_at $$;
revoke all on function public.active_ad_cards() from public;
grant execute on function public.active_ad_cards() to anon,authenticated;
commit;