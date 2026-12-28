-- TableTap: shema baze za Supabase (PostgreSQL).
-- Zaženi enkrat v SQL Editorju novega projekta. Navodila za račune so na koncu datoteke.

-- ---------- Tabele ----------

create table public.menu_items (
  id          bigint generated always as identity primary key,
  name        text        not null check (char_length(btrim(name)) between 1 and 60),
  description text        not null default '' check (char_length(description) <= 200),
  category    text        not null check (category in ('predjedi', 'juhe', 'sushi', 'glavne_jedi', 'priloge', 'sladice')),
  available   boolean     not null default true,
  -- Ime datoteke v shrambi dish-photos; null pomeni, da jed nima fotografije.
  image_path  text        check (image_path <> ''),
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
grant select, insert (table_number, guests) on public.table_sessions to authenticated;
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

-- Obiski: bere in odpre jih vsak prijavljen. Zaključi jih samo funkcija close_session.
create policy sessions_read   on public.table_sessions for select to authenticated using (true);
create policy sessions_insert on public.table_sessions for insert to authenticated with check (ended_at is null);

-- Naročila: berejo vsi prijavljeni, status spreminja samo zaposleni.
-- Vstavlja jih samo funkcija place_order.
create policy orders_read   on public.orders for select to authenticated using (true);
create policy orders_update on public.orders for update to authenticated
  using (public.is_staff()) with check (public.is_staff());
create policy order_items_read on public.order_items for select to authenticated using (true);

-- ---------- Fotografije jedi ----------

-- Zasebna shramba: fotografijo vidi vsak prijavljen, naloži in izbriše jo samo zaposleni.
-- Datoteka ima največ 2 MB in je slika JPG ali PNG.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('dish-photos', 'dish-photos', false, 2097152, array['image/jpeg', 'image/png']);

create policy dish_photos_read   on storage.objects for select to authenticated
  using (bucket_id = 'dish-photos');
create policy dish_photos_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'dish-photos' and public.is_staff());
create policy dish_photos_delete on storage.objects for delete to authenticated
  using (bucket_id = 'dish-photos' and public.is_staff());

-- ---------- Kvota in premor ----------

-- Miza lahko odda več krogov, dokler skupaj ne naroči 5 kosov na gosta (kvota).
-- Ko kvoto doseže, sledi 10 minut premora, nato se kvota obnovi. Zavrnjeni krogi se ne štejejo.
-- Vrne: used = kosi, naročeni od zadnjega premora; quota = kvota obiska;
-- wait_seconds = preostanek premora v sekundah (0, če premora ni).
create or replace function public.quota_state(p_session_id uuid)
returns table (used int, quota int, wait_seconds int)
language plpgsql
stable
set search_path = ''
as $$
declare
  c_per_guest constant int      := 5;
  c_break     constant interval := interval '10 minutes';
  v_until timestamptz;
  r       record;
begin
  select s.guests * c_per_guest into quota
  from public.table_sessions s
  where s.id = p_session_id;
  if not found then
    return;
  end if;

  used := 0;
  for r in
    select o.created_at, sum(i.quantity)::int as pieces
    from public.orders o
    join public.order_items i on i.order_id = o.id
    where o.session_id = p_session_id and o.status <> 'cancelled'
    group by o.id
    order by o.created_at, o.id
  loop
    -- Krog po koncu premora začne novo kvoto.
    if v_until is not null and r.created_at >= v_until then
      used := 0;
      v_until := null;
    end if;
    used := used + r.pieces;
    if used >= quota then
      v_until := r.created_at + c_break;
    end if;
  end loop;

  if v_until is not null and now() >= v_until then
    used := 0;
    v_until := null;
  end if;
  wait_seconds := coalesce(ceil(extract(epoch from v_until - now()))::int, 0);
  return next;
end;
$$;

-- ---------- Oddaja kroga ----------

-- Krog in postavke shrani v eni transakciji in preveri kvoto in premor.
-- p_items: [{"menu_item_id": 12, "quantity": 2}, ...]
-- Napake (message / detail): SESSION_CLOSED, EMPTY_ORDER, BAD_QUANTITY,
-- ITEM_UNAVAILABLE / ime jedi, COOLDOWN / preostale sekunde premora,
-- ROUND_LIMIT / koliko kosov je do premora še na voljo.
create or replace function public.place_order(p_session_id uuid, p_items jsonb)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_total    int;
  v_state    record;
  v_missing  text;
  v_order_id bigint;
begin
  if auth.uid() is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;

  -- Zaklene obisk, da se dva hkratna kroga iste mize ne izogneta kvoti.
  perform 1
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

  select * into v_state from public.quota_state(p_session_id);
  if v_state.wait_seconds > 0 then
    raise exception 'COOLDOWN' using detail = v_state.wait_seconds::text;
  end if;
  if v_state.used + v_total > v_state.quota then
    raise exception 'ROUND_LIMIT' using detail = (v_state.quota - v_state.used)::text;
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

-- ---------- Zaključek obiska ----------

-- Zaključi obisk. Kliče ga zaposleni (zaslon Mize) ali naprava mize (»Zapri mizo«).
-- Napake (message / detail): SESSION_CLOSED, ACTIVE_ORDERS / število krogov,
-- ki še niso postreženi ali zavrnjeni.
create or replace function public.close_session(p_session_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_active int;
begin
  if auth.uid() is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;

  -- Zaklene obisk, da med preverjanjem ne pride nov krog.
  perform 1
  from public.table_sessions
  where id = p_session_id and ended_at is null
  for update;
  if not found then
    raise exception 'SESSION_CLOSED';
  end if;

  select count(*) into v_active
  from public.orders
  where session_id = p_session_id and status in ('received', 'preparing');
  if v_active > 0 then
    raise exception 'ACTIVE_ORDERS' using detail = v_active::text;
  end if;

  update public.table_sessions set ended_at = now() where id = p_session_id;
end;
$$;

revoke execute on function public.quota_state(uuid), public.place_order(uuid, jsonb), public.close_session(uuid)
  from public, anon;
grant execute on function public.quota_state(uuid), public.place_order(uuid, jsonb), public.close_session(uuid)
  to authenticated;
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
