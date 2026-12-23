-- Admin dashboard: bans, and chats people chose to send to support.
-- (Messages themselves are end-to-end encrypted and never readable here.)

begin;

create table naaksu.bans (
    user_id  text primary key,
    reason   text not null default '' check (length(reason) <= 300),
    at       timestamptz not null default now()
);

create table naaksu.support (
    id          bigint generated always as identity primary key,
    user_id     text not null,
    note        text not null default '' check (length(note) <= 1000),
    messages    jsonb not null default '[]'::jsonb,  -- the part of a chat the person chose to send
    created_at  timestamptz not null default now()
);
create index support_user_idx on naaksu.support (user_id);

do $$
declare t text;
begin
    foreach t in array array['bans', 'support'] loop
        execute format('alter table naaksu.%I enable row level security', t);
        execute format('alter table naaksu.%I force row level security', t);
        execute format('revoke all on naaksu.%I from public, anon, authenticated', t);
        execute format('create policy server_all on naaksu.%I for all to naaksu_server using (true) with check (true)', t);
        execute format('grant select, insert, update, delete on naaksu.%I to naaksu_server', t);
    end loop;
end $$;
grant usage, select on all sequences in schema naaksu to naaksu_server;

commit;
