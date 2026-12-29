-- Usernames: an optional handle to be found by instead of a number or email,
-- with an optional key that has to be known as well.

begin;

create table naaksu.usernames (
    user_id     text primary key references naaksu.users(id) on delete cascade,
    name        text not null unique check (name ~ '^[a-z0-9_.]{3,35}$'),
    access_key  text not null default '' check (access_key ~ '^([A-Za-z0-9]{4,12})?$')
);

alter table naaksu.usernames enable row level security;
alter table naaksu.usernames force row level security;
revoke all on naaksu.usernames from public, anon, authenticated;
create policy server_all on naaksu.usernames for all to naaksu_server using (true) with check (true);
grant select, insert, update, delete on naaksu.usernames to naaksu_server;

commit;
