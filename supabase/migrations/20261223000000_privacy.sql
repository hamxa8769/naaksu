-- Privacy settings ("who can see my last seen / photo / about"), the
-- two-step verification PIN (stored only as a salted PBKDF2 hash), and each
-- user's contacts (ids of the people they chat with) for "My contacts".

begin;

create table naaksu.privacy (
    user_id       text primary key references naaksu.users(id) on delete cascade,
    last_seen     text not null default 'all' check (last_seen in ('all', 'contacts', 'none')),
    photo         text not null default 'all' check (photo in ('all', 'contacts', 'none')),
    about         text not null default 'all' check (about in ('all', 'contacts', 'none')),
    pin_hash      text not null default '' check (length(pin_hash) <= 200),
    pin_fails     integer not null default 0,
    pin_locked    bigint not null default 0,
    pin_reset_at  bigint not null default 0
);

create table naaksu.contacts (
    owner    text not null references naaksu.users(id) on delete cascade,
    contact  text not null check (length(contact) between 1 and 64),
    primary key (owner, contact)
);

-- Last seen shown to or hidden from one person, beating the general setting.
create table naaksu.last_seen_rules (
    owner   text not null references naaksu.users(id) on delete cascade,
    viewer  text not null check (length(viewer) between 1 and 64),
    mode    text not null check (mode in ('show', 'hide')),
    primary key (owner, viewer)
);

do $$
declare t text;
begin
    foreach t in array array['privacy', 'contacts', 'last_seen_rules'] loop
        execute format('alter table naaksu.%I enable row level security', t);
        execute format('alter table naaksu.%I force row level security', t);
        execute format('revoke all on naaksu.%I from public, anon, authenticated', t);
        execute format('create policy server_all on naaksu.%I for all to naaksu_server using (true) with check (true)', t);
        execute format('grant select, insert, update, delete on naaksu.%I to naaksu_server', t);
    end loop;
end $$;

commit;
