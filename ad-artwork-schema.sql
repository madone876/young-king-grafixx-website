begin;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values ('ad-artwork','ad-artwork',false,10485760,array['image/jpeg','image/png','image/webp']);
create policy ad_artwork_upload on storage.objects for insert to authenticated with check(bucket_id='ad-artwork' and (storage.foldername(name))[1]=auth.uid()::text and exists(select 1 from public.ad_campaigns c where c.id::text=(storage.foldername(name))[2] and c.user_id=auth.uid() and c.status='Pending'));
create policy ad_artwork_read on storage.objects for select to authenticated using(bucket_id='ad-artwork' and ((storage.foldername(name))[1]=auth.uid()::text or public.is_staff()));
create function public.is_active_ad_artwork(object_name text) returns boolean language sql stable security definer set search_path='' as $body$ select exists(select 1 from public.ad_campaigns c where c.artwork_path=object_name and c.status='Approved' and c.payment_status='Paid' and now()>=c.starts_at and now()<c.ends_at) $body$;
revoke all on function public.is_active_ad_artwork(text) from public;
grant execute on function public.is_active_ad_artwork(text) to anon,authenticated;
create policy ad_artwork_public_read on storage.objects for select to anon,authenticated using(bucket_id='ad-artwork' and public.is_active_ad_artwork(name));
commit;