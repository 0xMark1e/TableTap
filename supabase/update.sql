-- TableTap: posodobitev baze, ustvarjene s starejšo različico schema.sql.
-- Doda kvoto s premorom (quota_state), novo place_order, zaključek obiska (close_session)
-- in fotografije jedi (stolpec image_path, shramba dish-photos).
-- Zaženi enkrat v SQL Editorju, nato zaženi test.sql. Ponovni zagon ne škodi.
-- Nova baza te datoteke ne potrebuje: schema.sql že vsebuje vse.

-- Obisk odslej zaključi samo funkcija close_session.
drop policy if exists sessions_update on public.table_sessions;
revoke update on public.table_sessions from authenticated;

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

-- ---------- Fotografije jedi ----------

alter table public.menu_items add column if not exists image_path text check (image_path <> '');

-- Zasebna shramba: fotografijo vidi vsak prijavljen, naloži in izbriše jo samo zaposleni.
-- Datoteka ima največ 2 MB in je slika JPG ali PNG.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('dish-photos', 'dish-photos', false, 2097152, array['image/jpeg', 'image/png'])
on conflict (id) do nothing;

drop policy if exists dish_photos_read   on storage.objects;
drop policy if exists dish_photos_insert on storage.objects;
drop policy if exists dish_photos_delete on storage.objects;
create policy dish_photos_read   on storage.objects for select to authenticated
  using (bucket_id = 'dish-photos');
create policy dish_photos_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'dish-photos' and public.is_staff());
create policy dish_photos_delete on storage.objects for delete to authenticated
  using (bucket_id = 'dish-photos' and public.is_staff());

select 'TableTap: baza je posodobljena' as rezultat;
