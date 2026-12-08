create table public.order_email_queue (id bigint generated always as identity primary key,event_id bigint not null unique references public.order_events(id) on delete cascade,created_at timestamptz not null default now(),sent_at timestamptz,attempts integer not null default 0,last_error text);
alter table public.order_email_queue enable row level security;
revoke all on public.order_email_queue from public,anon,authenticated;
create function public.enqueue_order_email() returns trigger language plpgsql security definer set search_path='' as $body$ begin insert into public.order_email_queue(event_id) values(new.id) on conflict(event_id) do nothing; return new; end; $body$;
revoke all on function public.enqueue_order_email() from public,anon,authenticated;
create trigger enqueue_order_email after insert on public.order_events for each row execute function public.enqueue_order_email();