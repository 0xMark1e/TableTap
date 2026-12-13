-- TableTap: shema baze za Supabase (PostgreSQL).
-- Zaženi enkrat v SQL Editorju novega projekta. Navodila za račune so na koncu datoteke.

-- ---------- Tabele ----------

create table public.menu_items (
  id          bigint generated always as identity primary key,
  name        text        not null check (char_length(btrim(name)) between 1 and 60),
  description text        not null default '' check (char_length(description) <= 200),
  category    text        not null check (category in ('predjedi', 'juhe', 'sushi', 'glavne_jedi', 'priloge', 'sladice')),
  available   boolean     not null default true,
  created_at  timestamptz not null default now()
);

create table public.table_sessions (
  id           uuid        primary key default gen_random_uuid(),
  table_number int         not null check (table_number between 1 and 50),
  guests       int         not null check (guests between 1 and 12),
  started_at   timestamptz not null default now(),
  ended_at     timestamptz
);

-- Miza ima največ en odprt obisk.
create unique index table_sessions_one_open
  on public.table_sessions (table_number) where ended_at is null;

create table public.orders (
  id         bigint generated always as identity primary key,
  session_id uuid        not null references public.table_sessions (id),
  status     text        not null default 'received'
             check (status in ('received', 'preparing', 'served', 'cancelled')),
  created_at timestamptz not null default now()
);

create index orders_session_id on public.orders (session_id);

create table public.order_items (
  id           bigint generated always as identity primary key,
  order_id     bigint not null references public.orders (id) on delete cascade,
  -- Jed se sme izbrisati iz menija; krog obdrži kopijo imena.
  menu_item_id bigint references public.menu_items (id) on delete set null,
  name         text   not null,
  quantity     int    not null check (quantity between 1 and 20)
);

create index order_items_order_id on public.order_items (order_id);

-- ---------- Vloge ----------

-- Zaposleni je račun z app_metadata.role = 'staff'. Vsak drug prijavljen račun je račun mize.
create function public.is_staff() returns boolean
language sql stable
as $$ select coalesce(auth.jwt() -> 'app_metadata' ->> 'role', '') = 'staff' $$;

-- ---------- Pravice ----------

revoke all on public.menu_items, public.table_sessions, public.orders, public.order_items
  from anon, authenticated;

grant select, insert, update, delete on public.menu_items to authenticated;
grant select, insert (table_number, guests), update (ended_at) on public.table_sessions to authenticated;
grant select, update (status) on public.orders to authenticated;
grant select on public.order_items to authenticated;

alter table public.menu_items     enable row level security;
alter table public.table_sessions enable row level security;
alter table public.orders         enable row level security;
alter table public.order_items    enable row level security;

-- Meni: berejo vsi prijavljeni, spreminja samo zaposleni.
create policy menu_read   on public.menu_items for select to authenticated using (true);
create policy menu_insert on public.menu_items for insert to authenticated with check (public.is_staff());
create policy menu_update on public.menu_items for update to authenticated
  using (public.is_staff()) with check (public.is_staff());
create policy menu_delete on public.menu_items for delete to authenticated using (public.is_staff());

-- Obiski: bere in odpre jih vsak prijavljen, zaključi samo zaposleni.
create policy sessions_read   on public.table_sessions for select to authenticated using (true);
create policy sessions_insert on public.table_sessions for insert to authenticated with check (ended_at is null);
create policy sessions_update on public.table_sessions for update to authenticated
  using (public.is_staff()) with check (public.is_staff());

-- Naročila: berejo vsi prijavljeni, status spreminja samo zaposleni.
-- Vstavlja jih samo funkcija place_order.
create policy orders_read   on public.orders for select to authenticated using (true);
create policy orders_update on public.orders for update to authenticated
  using (public.is_staff()) with check (public.is_staff());
create policy order_items_read on public.order_items for select to authenticated using (true);

-- ---------- Oddaja kroga ----------

-- Krog in postavke shrani v eni transakciji in preveri pravila kroga.
-- p_items: [{"menu_item_id": 12, "quantity": 2}, ...]
-- Napake (message / detail): SESSION_CLOSED, EMPTY_ORDER, BAD_QUANTITY,
-- ITEM_UNAVAILABLE / ime jedi, ROUND_LIMIT / največ kosov, COOLDOWN / preostale sekunde.
create function public.place_order(p_session_id uuid, p_items jsonb)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  c_max_per_guest constant int      := 5;
  c_cooldown      constant interval := interval '10 minutes';
  v_guests   int;
  v_total    int;
  v_last     timestamptz;
  v_missing  text;
  v_order_id bigint;
begin
  if auth.uid() is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;

  -- Zaklene obisk, da se dva hkratna kroga iste mize ne izogneta premoru.
  select guests into v_guests
  from public.table_sessions
  where id = p_session_id and ended_at is null
  for update;
  if not found then
    raise exception 'SESSION_CLOSED';
  end if;

  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'EMPTY_ORDER';
  end if;

  if exists (
    select 1
    from jsonb_to_recordset(p_items) as i (menu_item_id bigint, quantity int)
    where i.menu_item_id is null or i.quantity is null or i.quantity < 1
  ) or exists (
    select 1
    from jsonb_to_recordset(p_items) as i (menu_item_id bigint, quantity int)
    group by i.menu_item_id
    having sum(i.quantity) > 20
  ) then
    raise exception 'BAD_QUANTITY';
  end if;

  select coalesce(m.name, '#' || i.menu_item_id) into v_missing
  from jsonb_to_recordset(p_items) as i (menu_item_id bigint, quantity int)
  left join public.menu_items m on m.id = i.menu_item_id
  where m.id is null or not m.available
  limit 1;
  if found then
    raise exception 'ITEM_UNAVAILABLE' using detail = v_missing;
  end if;

  select sum(i.quantity) into v_total
  from jsonb_to_recordset(p_items) as i (menu_item_id bigint, quantity int);
  if v_total > v_guests * c_max_per_guest then
    raise exception 'ROUND_LIMIT' using detail = (v_guests * c_max_per_guest)::text;
  end if;

  select max(created_at) into v_last
  from public.orders
  where session_id = p_session_id and status <> 'cancelled';
  if v_last is not null and now() - v_last < c_cooldown then
    raise exception 'COOLDOWN'
      using detail = ceil(extract(epoch from (c_cooldown - (now() - v_last))))::int::text;
  end if;

  insert into public.orders (session_id) values (p_session_id) returning id into v_order_id;

  insert into public.order_items (order_id, menu_item_id, name, quantity)
  select v_order_id, m.id, m.name, sum(i.quantity)
  from jsonb_to_recordset(p_items) as i (menu_item_id bigint, quantity int)
  join public.menu_items m on m.id = i.menu_item_id
  group by m.id, m.name;

  return v_order_id;
end;
$$;

revoke execute on function public.place_order(uuid, jsonb) from public, anon;
grant execute on function public.place_order(uuid, jsonb) to authenticated;
grant execute on function public.is_staff() to authenticated;

-- ---------- Sprotno obveščanje ----------

alter publication supabase_realtime add table public.menu_items, public.table_sessions, public.orders;

-- ---------- Začetni meni ----------

insert into public.menu_items (name, description, category) values
  ('Pomladni zavitek',      'Ocvrt zavitek z zelenjavo, 2 kosa',          'predjedi'),
  ('Gyoza',                 'Cmočki s svinjino in zeljem, 4 kosi',        'predjedi'),
  ('Edamame',               'Soljeni sojini stroki',                      'predjedi'),
  ('Miso juha',             'Tofu, alge wakame, mlada čebula',            'juhe'),
  ('Pekoče-kisla juha',     'Piščanec, bambus, gobe',                     'juhe'),
  ('Sushi losos',           'Nigiri z lososom, 2 kosa',                   'sushi'),
  ('Maki kumara',           'Zvitki s kumaro, 6 kosov',                   'sushi'),
  ('California roll',       'Surimi, avokado, kumara, 4 kosi',            'sushi'),
  ('Piščanec sladko-kislo', 'Ocvrt piščanec z ananasom in papriko',       'glavne_jedi'),
  ('Govedina s čebulo',     'Rezine govedine v sojini omaki',             'glavne_jedi'),
  ('Ocvrti rezanci',        'Jajčni rezanci z zelenjavo',                 'glavne_jedi'),
  ('Riž',                   'Kuhan jasminov riž',                         'priloge'),
  ('Ocvrt riž z jajcem',    'Riž z jajcem, grahom in korenjem',           'priloge'),
  ('Ocvrta banana',         'Z medom in sezamom',                         'sladice'),
  ('Sezamove kroglice',     'Ocvrte kroglice iz riževe moke, 3 kosi',     'sladice');

-- ---------- Računi ----------
--
-- 1. Authentication -> Users -> Add user: ustvari račun zaposlenega in račun za tablice.
-- 2. Zaposlenemu dodeli vlogo (zamenjaj e-pošto) in zaženi:
--
--    update auth.users
--    set raw_app_meta_data = raw_app_meta_data || '{"role": "staff"}'::jsonb
--    where email = 'osebje@example.com';
--
-- 3. Authentication -> Sign In / Providers: izklopi "Allow new users to sign up".
