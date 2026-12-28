-- TableTap: preverjanje pravil baze.
-- Zaženi v SQL Editorju po schema.sql. Vse se izvede v transakciji, ki se na koncu razveljavi,
-- zato v bazi ne ostane nič. Ob uspehu je rezultat vrstica »TableTap: vsi testi so uspešni«,
-- ob napaki se izvajanje ustavi s sporočilom, kateri test ni uspel.

begin;

do $$
declare
  c_staff constant text := '{"sub": "00000000-0000-0000-0000-000000000001", "role": "authenticated", "app_metadata": {"role": "staff"}}';
  c_table constant text := '{"sub": "00000000-0000-0000-0000-000000000002", "role": "authenticated", "app_metadata": {}}';
  v_item    bigint;
  v_off     bigint;
  v_session uuid;
  v_order   bigint;
  v_full    bigint;
  v_count   int;
  v_detail  text;
  v_state   record;
begin
  set local role authenticated;

  -- Zaposleni doda jedi.
  perform set_config('request.jwt.claims', c_staff, true);
  insert into public.menu_items (name, category) values ('Test jed', 'juhe') returning id into v_item;
  insert into public.menu_items (name, category, available) values ('Test razprodano', 'juhe', false)
    returning id into v_off;

  -- Zaposleni naloži fotografijo in jo pripiše jedi (US-14).
  insert into storage.objects (bucket_id, name) values ('dish-photos', 'tabletap-test.jpg');
  update public.menu_items set image_path = 'tabletap-test.jpg' where id = v_item;

  -- Račun mize ne more spreminjati menija (NFR-05).
  perform set_config('request.jwt.claims', c_table, true);
  begin
    insert into public.menu_items (name, category) values ('Vdor', 'juhe');
    raise exception 'TEST: račun mize je dodal jed';
  exception when insufficient_privilege then null;
  end;

  -- Račun mize fotografijo vidi, naložiti je ne more.
  select count(*) into v_count from storage.objects
    where bucket_id = 'dish-photos' and name = 'tabletap-test.jpg';
  assert v_count = 1, 'TEST: račun mize ne vidi fotografije jedi';
  begin
    insert into storage.objects (bucket_id, name) values ('dish-photos', 'tabletap-vdor.jpg');
    raise exception 'TEST: račun mize je naložil fotografijo';
  exception when insufficient_privilege then null;
  end;
  update public.menu_items set name = 'Vdor' where id = v_item;
  get diagnostics v_count = row_count;
  assert v_count = 0, 'TEST: račun mize je spremenil jed';
  delete from public.menu_items where id = v_item;
  get diagnostics v_count = row_count;
  assert v_count = 0, 'TEST: račun mize je izbrisal jed';

  -- Račun mize odpre obisk; drugi odprt obisk iste mize ni dovoljen.
  insert into public.table_sessions (table_number, guests) values (50, 2) returning id into v_session;
  begin
    insert into public.table_sessions (table_number, guests) values (50, 4);
    raise exception 'TEST: miza ima dva odprta obiska';
  exception when unique_violation then null;
  end;

  -- Uspešna oddaja kroga (US-02); enaki jedi se seštejeta v eno postavko.
  v_order := public.place_order(v_session, jsonb_build_array(
    jsonb_build_object('menu_item_id', v_item, 'quantity', 1),
    jsonb_build_object('menu_item_id', v_item, 'quantity', 1)));
  select count(*) into v_count from public.orders where id = v_order and status = 'received';
  assert v_count = 1, 'TEST: krog ni shranjen s statusom received';
  select count(*) into v_count from public.order_items
    where order_id = v_order and name = 'Test jed' and quantity = 2;
  assert v_count = 1, 'TEST: postavka kroga ni shranjena';

  -- Kvota (US-12): 2 gosta x 5 = 10 kosov. Po 2 naročenih jih je na voljo še 8.
  select * into v_state from public.quota_state(v_session);
  assert v_state.used = 2 and v_state.quota = 10 and v_state.wait_seconds = 0,
    'TEST: napačno stanje kvote po prvem krogu';
  begin
    perform public.place_order(v_session, jsonb_build_array(
      jsonb_build_object('menu_item_id', v_item, 'quantity', 9)));
    raise exception 'TEST: kvota kosov ne velja';
  exception when raise_exception then
    get stacked diagnostics v_detail = pg_exception_detail;
    assert sqlerrm = 'ROUND_LIMIT' and v_detail = '8',
      'TEST: pričakovan ROUND_LIMIT 8, dobljen ' || sqlerrm || ' ' || coalesce(v_detail, '');
  end;

  -- Drugi krog kvoto zapolni, zato se začne premor (US-12).
  perform public.place_order(v_session, jsonb_build_array(
    jsonb_build_object('menu_item_id', v_item, 'quantity', 8)));
  select * into v_state from public.quota_state(v_session);
  assert v_state.used = 10 and v_state.wait_seconds between 1 and 600,
    'TEST: po doseženi kvoti ni premora';
  begin
    perform public.place_order(v_session, jsonb_build_array(
      jsonb_build_object('menu_item_id', v_item, 'quantity', 1)));
    raise exception 'TEST: premor po doseženi kvoti ne velja';
  exception when raise_exception then
    get stacked diagnostics v_detail = pg_exception_detail;
    assert sqlerrm = 'COOLDOWN', 'TEST: pričakovan COOLDOWN, dobljen ' || sqlerrm;
    assert v_detail::int between 1 and 600, 'TEST: COOLDOWN brez preostalih sekund';
  end;

  -- Račun mize ne more spremeniti statusa ali obiska zaključiti mimo close_session (NFR-05).
  update public.orders set status = 'served' where id = v_order;
  get diagnostics v_count = row_count;
  assert v_count = 0, 'TEST: račun mize je spremenil status';
  begin
    update public.table_sessions set ended_at = now() where id = v_session;
    raise exception 'TEST: račun mize je obisk zaključil neposredno';
  exception when insufficient_privilege then null;
  end;

  -- Po 10 minutah premora se kvota obnovi (kroga prestavimo 11 minut v preteklost).
  reset role;
  update public.orders set created_at = created_at - interval '11 minutes' where session_id = v_session;
  set local role authenticated;
  select * into v_state from public.quota_state(v_session);
  assert v_state.used = 0 and v_state.wait_seconds = 0, 'TEST: kvota se po premoru ni obnovila';

  -- Krog z vso kvoto spet sproži premor; ko ga zaposleni zavrne, se ne šteje več.
  v_full := public.place_order(v_session, jsonb_build_array(
    jsonb_build_object('menu_item_id', v_item, 'quantity', 10)));
  select * into v_state from public.quota_state(v_session);
  assert v_state.wait_seconds > 0, 'TEST: krog z vso kvoto ni sprožil premora';
  perform set_config('request.jwt.claims', c_staff, true);
  update public.orders set status = 'cancelled' where id = v_full and status = 'received';
  get diagnostics v_count = row_count;
  assert v_count = 1, 'TEST: zaposleni ni mogel zavrniti kroga';
  select * into v_state from public.quota_state(v_session);
  assert v_state.used = 0 and v_state.wait_seconds = 0, 'TEST: zavrnjen krog se šteje v kvoto';

  -- Jed, ki ni na voljo (US-13).
  perform set_config('request.jwt.claims', c_table, true);
  begin
    perform public.place_order(v_session, jsonb_build_array(
      jsonb_build_object('menu_item_id', v_item, 'quantity', 1),
      jsonb_build_object('menu_item_id', v_off, 'quantity', 1)));
    raise exception 'TEST: naročena je jed, ki ni na voljo';
  exception when raise_exception then
    get stacked diagnostics v_detail = pg_exception_detail;
    assert sqlerrm = 'ITEM_UNAVAILABLE' and v_detail = 'Test razprodano',
      'TEST: pričakovan ITEM_UNAVAILABLE, dobljen ' || sqlerrm;
  end;

  -- Prazen krog in neveljavna količina.
  begin
    perform public.place_order(v_session, '[]'::jsonb);
    raise exception 'TEST: sprejet je prazen krog';
  exception when raise_exception then
    assert sqlerrm = 'EMPTY_ORDER', 'TEST: pričakovan EMPTY_ORDER, dobljen ' || sqlerrm;
  end;
  begin
    perform public.place_order(v_session, jsonb_build_array(
      jsonb_build_object('menu_item_id', v_item, 'quantity', 0)));
    raise exception 'TEST: sprejeta je količina 0';
  exception when raise_exception then
    assert sqlerrm = 'BAD_QUANTITY', 'TEST: pričakovan BAD_QUANTITY, dobljen ' || sqlerrm;
  end;

  -- Zavrnjeni poskusi ne pustijo kroga brez postavk (NFR-10): v bazi so samo trije sprejeti krogi.
  select count(*) into v_count from public.orders where session_id = v_session;
  assert v_count = 3, 'TEST: neuspel poskus je pustil krog v bazi';

  -- Zaključek obiska (US-11): dokler krogi niso končani, ni mogoč.
  begin
    perform public.close_session(v_session);
    raise exception 'TEST: zaključen je obisk z nedokončanimi krogi';
  exception when raise_exception then
    get stacked diagnostics v_detail = pg_exception_detail;
    assert sqlerrm = 'ACTIVE_ORDERS' and v_detail = '2',
      'TEST: pričakovan ACTIVE_ORDERS 2, dobljen ' || sqlerrm || ' ' || coalesce(v_detail, '');
  end;

  -- Zaposleni kroga postreže. Tudi on obiska ne more zaključiti mimo close_session.
  perform set_config('request.jwt.claims', c_staff, true);
  update public.orders set status = 'served' where session_id = v_session and status = 'received';
  get diagnostics v_count = row_count;
  assert v_count = 2, 'TEST: zaposleni ni mogel postreči krogov';
  begin
    update public.table_sessions set ended_at = now() where id = v_session;
    raise exception 'TEST: zaposleni je obisk zaključil neposredno';
  exception when insufficient_privilege then null;
  end;

  -- Naprava mize obisk zaključi (»Zapri mizo«); v zaključen obisk ni mogoče naročiti.
  perform set_config('request.jwt.claims', c_table, true);
  perform public.close_session(v_session);
  select count(*) into v_count from public.table_sessions where id = v_session and ended_at is not null;
  assert v_count = 1, 'TEST: obisk ni zaključen';
  begin
    perform public.place_order(v_session, jsonb_build_array(
      jsonb_build_object('menu_item_id', v_item, 'quantity', 1)));
    raise exception 'TEST: sprejet je krog v zaključen obisk';
  exception when raise_exception then
    assert sqlerrm = 'SESSION_CLOSED', 'TEST: pričakovan SESSION_CLOSED, dobljen ' || sqlerrm;
  end;
  begin
    perform public.close_session(v_session);
    raise exception 'TEST: zaključen obisk je zaključen še enkrat';
  exception when raise_exception then
    assert sqlerrm = 'SESSION_CLOSED', 'TEST: pričakovan SESSION_CLOSED, dobljen ' || sqlerrm;
  end;

  -- Izbrisana jed ostane v starem krogu z imenom (US-10).
  perform set_config('request.jwt.claims', c_staff, true);
  delete from public.menu_items where id = v_item;
  select count(*) into v_count from public.order_items
    where order_id = v_order and name = 'Test jed' and menu_item_id is null;
  assert v_count = 1, 'TEST: postavka je po izbrisu jedi izgubila ime';

  -- Shramba fotografij je zasebna, briše jih samo zaposleni. Supabase neposredno brisanje iz
  -- storage.objects zavrača vsem, zato se pri brisanju preveri zapis pravila.
  reset role;
  select count(*) into v_count from storage.buckets where id = 'dish-photos' and not public;
  assert v_count = 1, 'TEST: shramba fotografij ni zasebna';
  select count(*) into v_count from pg_policies
    where schemaname = 'storage' and tablename = 'objects' and policyname = 'dish_photos_delete'
      and cmd = 'DELETE' and roles = '{authenticated}'
      and qual like '%dish-photos%' and qual like '%is_staff()%';
  assert v_count = 1, 'TEST: brisanje fotografij ni omejeno na zaposlenega';

  -- Brez prijave ni dostopa (NFR-04).
  set local role anon;
  perform set_config('request.jwt.claims', '{"role": "anon"}', true);
  begin
    perform count(*) from public.menu_items;
    raise exception 'TEST: neprijavljen uporabnik bere meni';
  exception when insufficient_privilege then null;
  end;
  select count(*) into v_count from storage.objects where bucket_id = 'dish-photos';
  assert v_count = 0, 'TEST: neprijavljen uporabnik vidi fotografije';
  begin
    perform public.place_order(v_session, '[]'::jsonb);
    raise exception 'TEST: neprijavljen uporabnik kliče place_order';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.close_session(v_session);
    raise exception 'TEST: neprijavljen uporabnik kliče close_session';
  exception when insufficient_privilege then null;
  end;

end;
$$;

rollback;

select 'TableTap: vsi testi so uspešni' as rezultat;
