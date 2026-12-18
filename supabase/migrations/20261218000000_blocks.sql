-- Blocking: messages from a blocked person are never delivered and they stop
-- seeing your online status. Deleting either account removes the row.

begin;

create table naaksu.blocks (
    blocker     text not null references naaksu.users(id) on delete cascade,
    blocked     text not null references naaksu.users(id) on delete cascade,
    created_at  timestamptz not null default now(),
    primary key (blocker, blocked),
    check (blocker <> blocked)
);

create index blocks_blocked_idx on naaksu.blocks (blocked);

alter table naaksu.blocks enable row level security;
alter table naaksu.blocks force row level security;
revoke all on naaksu.blocks from public, anon, authenticated;
create policy server_all on naaksu.blocks for all to naaksu_server using (true) with check (true);
grant select, insert, update, delete on naaksu.blocks to naaksu_server;

commit;
