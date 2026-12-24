-- Paying for the AI agent: the admin's prices, credit balances with their
-- history, and how many free questions each person used today.
-- Amounts are micro-dollars (1 USD = 1,000,000).

begin;

create table naaksu.settings (
    key    text primary key,
    value  text not null
);

create table naaksu.credits (
    user_id  text primary key,
    balance  bigint not null default 0
);

create table naaksu.credit_ledger (
    id       bigint generated always as identity primary key,
    user_id  text not null,
    delta    bigint not null,
    cost     bigint not null default 0,          -- what the AI provider charged us
    kind     text not null check (kind in ('grant', 'use')),
    note     text not null default '' check (length(note) <= 200),
    at       timestamptz not null default now()
);
create index credit_ledger_user_idx on naaksu.credit_ledger (user_id, id);

create table naaksu.ai_free (
    user_id  text primary key,
    day      text not null,
    used     integer not null
);

do $$
declare t text;
begin
    foreach t in array array['settings', 'credits', 'credit_ledger', 'ai_free'] loop
        execute format('alter table naaksu.%I enable row level security', t);
        execute format('alter table naaksu.%I force row level security', t);
        execute format('revoke all on naaksu.%I from public, anon, authenticated', t);
        execute format('create policy server_all on naaksu.%I for all to naaksu_server using (true) with check (true)', t);
        execute format('grant select, insert, update, delete on naaksu.%I to naaksu_server', t);
    end loop;
end $$;
grant usage, select on all sequences in schema naaksu to naaksu_server;

commit;
