-- Push notification device tokens (Firebase Cloud Messaging).
-- A push only says "Naya message"; message content never leaves the phones.

begin;

create table naaksu.push_tokens (
    token       text primary key check (length(token) between 20 and 4096),
    user_id     text not null references naaksu.users(id) on delete cascade,
    platform    text not null check (platform in ('android', 'ios', 'web')),
    updated_at  timestamptz not null default now()
);

create index push_tokens_user_idx on naaksu.push_tokens (user_id);

alter table naaksu.push_tokens enable row level security;
alter table naaksu.push_tokens force row level security;
revoke all on naaksu.push_tokens from public, anon, authenticated;
create policy server_all on naaksu.push_tokens for all to naaksu_server using (true) with check (true);
grant select, insert, update, delete on naaksu.push_tokens to naaksu_server;

-- Tokens of devices not seen for 60 days are dropped by cleanup.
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
    return query
        with gone as (delete from naaksu.blobs where expires_at < now() returning id)
        select gone.id from gone;
end;
$$;

commit;
