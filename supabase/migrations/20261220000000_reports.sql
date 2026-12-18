-- Abuse reports. Ids are plain text (no foreign keys) so a report stays if
-- the reported account is deleted. Reports older than a year are dropped.
-- Review open reports in the Supabase Table Editor (schema naaksu).

begin;

create table naaksu.reports (
    id          bigint generated always as identity primary key,
    reporter    text not null,
    reported    text not null,
    reason      text not null check (reason in ('spam', 'scam', 'harassment', 'inappropriate', 'other')),
    note        text not null default '' check (length(note) <= 500),
    messages    jsonb not null default '[]'::jsonb,   -- up to 5 messages the reporter chose to share
    status      text not null default 'open' check (status in ('open', 'reviewed', 'actioned', 'dismissed')),
    created_at  timestamptz not null default now()
);

create index reports_reported_idx on naaksu.reports (reported);
create index reports_open_idx on naaksu.reports (created_at) where status = 'open';

alter table naaksu.reports enable row level security;
alter table naaksu.reports force row level security;
revoke all on naaksu.reports from public, anon, authenticated;
create policy server_all on naaksu.reports for all to naaksu_server using (true) with check (true);
grant select, insert, update, delete on naaksu.reports to naaksu_server;
grant usage, select on all sequences in schema naaksu to naaksu_server;

create or replace function naaksu.cleanup()
returns setof text
language plpgsql
set search_path = ''
as $$
begin
    delete from naaksu.otp_codes        where expires_at < now() - interval '1 hour';
    delete from naaksu.pending_messages where expires_at < now();
    delete from naaksu.pending_receipts where ts < now() - interval '30 days';
    delete from naaksu.agent_calls      where at < now() - interval '2 days';
    delete from naaksu.sessions         where last_used_at < now() - interval '180 days';
    delete from naaksu.push_tokens      where updated_at < now() - interval '60 days';
    delete from naaksu.reports          where created_at < now() - interval '365 days';
    return query
        with gone as (delete from naaksu.blobs where expires_at < now() returning id)
        select gone.id from gone;
end;
$$;

commit;
