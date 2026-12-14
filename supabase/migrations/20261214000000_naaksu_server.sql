-- Naaksu server database for Supabase (Postgres 15+).
--
-- What lives here: accounts, sign-in codes, sessions, public encryption keys,
-- the short-lived queue of ENCRYPTED messages waiting for an offline phone,
-- and the index of encrypted attachments. Chats and message history never
-- come here: they stay on each phone (end-to-end encryption). The server
-- cannot read any message body, voice note or photo.
--
-- Everything is in its own schema "naaksu", not "public", so Supabase's
-- auto-generated REST/GraphQL APIs do not expose it. Only the Go server
-- (as the "naaksu_server" login role) uses these tables. RLS is enabled
-- and only that role has a policy, as a second lock: anon/authenticated get nothing.
--
-- Times are timestamptz (UTC). Secrets (sign-in codes, session tokens) are
-- stored only as SHA-256 hashes, so a database leak does not log anyone in.
--
-- Run once: Supabase -> SQL Editor -> paste -> Run (or `supabase db push`).

begin;

create schema if not exists naaksu;
revoke all on schema naaksu from public;
revoke all on schema naaksu from anon, authenticated;

-- ---------------------------------------------------------------------------
-- Accounts
-- ---------------------------------------------------------------------------

create table naaksu.users (
    id          text primary key
                check (id ~ '^[0-9a-f]{24}$'),                    -- randomHex(12)
    phone       text unique
                check (phone ~ '^\+[1-9][0-9]{6,14}$'),            -- E.164, e.g. +923001234567
    email       text unique
                check (email = lower(email)
                       and length(email) <= 254
                       and email ~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$'),
    name        text not null default '' check (length(name)  <= 64),
    about       text not null default '' check (length(about) <= 140),
    photo       text check (photo ~ '^[0-9a-f]{32}$'),            -- blob id of the public avatar
    last_seen   timestamptz,
    created_at  timestamptz not null default now(),
    constraint users_has_handle check (phone is not null or email is not null)
);

comment on table naaksu.users is 'One row per account. Sign-in is by phone or email (at least one).';

-- Sign-in codes. One live code per handle (phone or email).
create table naaksu.otp_codes (
    handle      text primary key check (length(handle) between 5 and 254),
    code_hash   bytea not null check (length(code_hash) = 32),   -- sha256(code)
    sent_at     timestamptz not null default now(),              -- for the 30 s resend wait
    expires_at  timestamptz not null,
    attempts    smallint not null default 0 check (attempts between 0 and 10),
    check (expires_at > sent_at)
);

create index otp_codes_expires_idx on naaksu.otp_codes (expires_at);

-- Logged-in devices. The app holds the token; the server keeps only its hash.
create table naaksu.sessions (
    token_hash    bytea primary key check (length(token_hash) = 32),  -- sha256(token)
    user_id       text not null references naaksu.users(id) on delete cascade,
    created_at    timestamptz not null default now(),
    last_used_at  timestamptz not null default now()
);

create index sessions_user_idx on naaksu.sessions (user_id);

-- ---------------------------------------------------------------------------
-- End-to-end encryption keys (public halves only; Signal protocol)
-- ---------------------------------------------------------------------------

create table naaksu.identity_keys (
    user_id            text primary key references naaksu.users(id) on delete cascade,
    registration_id    integer  not null check (registration_id between 1 and 16380),
    identity_key       bytea    not null check (length(identity_key) = 33),
    signed_prekey_id   integer  not null check (signed_prekey_id >= 0),
    signed_prekey      bytea    not null check (length(signed_prekey) = 33),
    signed_prekey_sig  bytea    not null check (length(signed_prekey_sig) = 64),
    updated_at         timestamptz not null default now()
);

-- Each one-time prekey is handed out once, then deleted.
create table naaksu.one_time_prekeys (
    user_id     text    not null references naaksu.users(id) on delete cascade,
    key_id      integer not null check (key_id >= 1),
    public_key  bytea   not null check (length(public_key) = 33),
    created_at  timestamptz not null default now(),
    primary key (user_id, key_id)
);

-- Hands out one prekey atomically. SKIP LOCKED lets two people who message
-- the same user at the same moment get different keys instead of waiting.
create function naaksu.take_prekey(p_user text)
returns table (key_id integer, public_key bytea)
language sql
set search_path = ''
as $$
    delete from naaksu.one_time_prekeys k
    where (k.user_id, k.key_id) = (
        select o.user_id, o.key_id
        from naaksu.one_time_prekeys o
        where o.user_id = p_user
        order by o.key_id
        limit 1
        for update skip locked
    )
    returning k.key_id, k.public_key;
$$;

-- ---------------------------------------------------------------------------
-- Offline delivery queue (ciphertext only; deleted as soon as it is delivered)
-- ---------------------------------------------------------------------------

create table naaksu.pending_messages (
    recipient   text not null references naaksu.users(id) on delete cascade,
    id          text not null check (length(id) between 1 and 128),   -- client id; group copies are "<msgId>~<memberId>"
    sender      text not null references naaksu.users(id) on delete cascade,
    kind        text not null check (kind in ('prekey', 'whisper')),   -- Signal message types only: never plaintext
    body        text not null check (length(body) <= 262144),          -- base64 ciphertext
    client_ts   timestamptz not null,
    server_ts   timestamptz not null default now(),
    expires_at  timestamptz not null default now() + interval '30 days',
    primary key (recipient, id)          -- per recipient, so one user cannot block another's ids
);

create index pending_messages_delivery_idx on naaksu.pending_messages (recipient, server_ts);
create index pending_messages_expires_idx  on naaksu.pending_messages (expires_at);

-- Delivered / read ticks waiting for an offline sender.
create table naaksu.pending_receipts (
    seq         bigint generated always as identity primary key,
    recipient   text not null references naaksu.users(id) on delete cascade,  -- who gets the tick (the original sender)
    sender      text not null references naaksu.users(id) on delete cascade,  -- who delivered/read
    message_id  text not null check (length(message_id) between 1 and 128),
    status      text not null check (status in ('delivered', 'read')),
    ts          timestamptz not null default now()
);

create index pending_receipts_delivery_idx on naaksu.pending_receipts (recipient, seq);
create index pending_receipts_ts_idx       on naaksu.pending_receipts (ts);

-- ---------------------------------------------------------------------------
-- Attachments (voice notes, photos, avatars)
-- ---------------------------------------------------------------------------
-- The bytes go to a PRIVATE Supabase Storage bucket "naaksu-blobs" (or disk);
-- this table is the index. Chat attachments are encrypted on the phone with a
-- key the server never sees. Avatars are public by design and never expire.

create table naaksu.blobs (
    id          text primary key check (id ~ '^[0-9a-f]{32}$'),
    owner       text references naaksu.users(id) on delete set null,
    purpose     text not null default 'attachment' check (purpose in ('attachment', 'avatar')),
    size_bytes  integer not null check (size_bytes between 1 and 16777216),   -- 16 MB
    created_at  timestamptz not null default now(),
    expires_at  timestamptz,                                                  -- null = keep (avatars)
    check ((purpose = 'avatar') = (expires_at is null))
);

create index blobs_expires_idx on naaksu.blobs (expires_at) where expires_at is not null;
create index blobs_owner_idx   on naaksu.blobs (owner);

-- ---------------------------------------------------------------------------
-- AI agent usage (rate limits that survive restarts and work across servers)
-- ---------------------------------------------------------------------------

create table naaksu.agent_calls (
    user_id  text not null references naaksu.users(id) on delete cascade,
    at       timestamptz not null default now()
);

create index agent_calls_user_at_idx on naaksu.agent_calls (user_id, at);

-- ---------------------------------------------------------------------------
-- Housekeeping: drop what has expired. Returns blob ids whose files the
-- server must also delete from Storage.
-- ---------------------------------------------------------------------------

create function naaksu.cleanup()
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
    return query
        with gone as (delete from naaksu.blobs where expires_at < now() returning id)
        select gone.id from gone;
end;
$$;

-- ---------------------------------------------------------------------------
-- Lock-down: RLS on and forced; Supabase's API roles get no rights at all.
-- ---------------------------------------------------------------------------

do $$
declare t text;
begin
    foreach t in array array['users','otp_codes','sessions','identity_keys','one_time_prekeys',
                             'pending_messages','pending_receipts','blobs','agent_calls']
    loop
        execute format('alter table naaksu.%I enable row level security', t);
        execute format('alter table naaksu.%I force row level security', t);
        execute format('revoke all on naaksu.%I from public, anon, authenticated', t);
    end loop;
end $$;

revoke all on function naaksu.take_prekey(text) from public, anon, authenticated;
revoke all on function naaksu.cleanup()         from public, anon, authenticated;

-- The Go server connects as its own login role "naaksu_server". It gets
-- table rights plus an allow-all policy per table; every other role still
-- sees nothing. Set its password afterwards:
--   alter role naaksu_server with password '<long random password>';
do $$
declare t text;
begin
    if not exists (select 1 from pg_roles where rolname = 'naaksu_server') then
        create role naaksu_server login;
    end if;
    foreach t in array array['users','otp_codes','sessions','identity_keys','one_time_prekeys',
                             'pending_messages','pending_receipts','blobs','agent_calls']
    loop
        execute format('create policy server_all on naaksu.%I for all to naaksu_server using (true) with check (true)', t);
    end loop;
end $$;

grant usage on schema naaksu to naaksu_server;
grant select, insert, update, delete on all tables in schema naaksu to naaksu_server;
grant usage, select on all sequences in schema naaksu to naaksu_server;
grant execute on function naaksu.take_prekey(text), naaksu.cleanup() to naaksu_server;
alter default privileges in schema naaksu grant select, insert, update, delete on tables to naaksu_server;

commit;

-- ---------------------------------------------------------------------------
-- Optional: run cleanup every hour inside Supabase (Database -> Extensions ->
-- enable pg_cron first). Otherwise the Go server's hourly sweep calls it.
-- ---------------------------------------------------------------------------
-- select cron.schedule('naaksu-cleanup', '17 * * * *', $$select naaksu.cleanup()$$);
