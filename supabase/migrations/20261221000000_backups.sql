-- Encrypted chat backups: one per account. The file is encrypted on the phone
-- with a password the server never sees; it lives in the private Storage
-- bucket and this table only points at it.

begin;

create table naaksu.backups (
    user_id     text primary key references naaksu.users(id) on delete cascade,
    blob_id     text not null unique check (blob_id ~ '^[0-9a-f]{32}$'),
    size_bytes  integer not null check (size_bytes between 1 and 16777216),
    updated_at  timestamptz not null default now()
);

alter table naaksu.backups enable row level security;
alter table naaksu.backups force row level security;
revoke all on naaksu.backups from public, anon, authenticated;
create policy server_all on naaksu.backups for all to naaksu_server using (true) with check (true);
grant select, insert, update, delete on naaksu.backups to naaksu_server;

commit;
