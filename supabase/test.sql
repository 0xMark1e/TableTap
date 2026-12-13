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
  v_count   int;
  v_detail  text;
begin
  set local role authenticated;

  -- Zaposleni doda jedi.
  perform set_config('request.jwt.claims', c_staff, true);
  insert into public.menu_items (name, category) values ('Test jed', 'juhe') returning id into v_item;
  insert into public.menu_items (name, category, available) values ('Test razprodano', 'juhe', false)
    returning id into v_off;

  -- Račun mize ne more spreminjati menija (NFR-05).
  perform set_config('request.jwt.claims', c_table, true);
  begin
    insert into public.menu_items (name, category) values ('Vdor', 'juhe');
    raise exception 'TEST: račun mize je dodal jed';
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

  -- Premor med krogi (US-12).
  begin
    perform public.place_order(v_session, jsonb_build_array(
      jsonb_build_object('menu_item_id', v_item, 'quantity', 1)));
    raise exception 'TEST: premor med krogi ne velja';
  exception when raise_exception then
    get stacked diagnostics v_detail = pg_exception_detail;
    assert sqlerrm = 'COOLDOWN', 'TEST: pričakovan COOLDOWN, dobljen ' || sqlerrm;
    assert v_detail::int between 1 and 600, 'TEST: COOLDOWN brez preostalih sekund';
  end;

  -- Račun mize ne more spremeniti statusa ali zaključiti obiska (NFR-05).
  update public.orders set status = 'served' where id = v_order;
  get diagnostics v_count = row_count;
  assert v_count = 0, 'TEST: račun mize je spremenil status';
  update public.table_sessions set ended_at = now() where id = v_session;
  get diagnostics v_count = row_count;
  assert v_count = 0, 'TEST: račun mize je zaključil obisk';

  -- Zaposleni krog zavrne; zavrnjeni krogi se pri premoru ne štejejo.
  perform set_config('request.jwt.claims', c_staff, true);
  update public.orders set status = 'cancelled' where id = v_order and status = 'received';
  get diagnostics v_count = row_count;
  assert v_count = 1, 'TEST: zaposleni ni mogel zavrniti kroga';

  -- Omejitev kosov: 2 gosta x 5 = 10 (US-12).
  perform set_config('request.jwt.claims', c_table, true);
  begin
    perform public.place_order(v_session, jsonb_build_array(
      jsonb_build_object('menu_item_id', v_item, 'quantity', 11)));
    raise exception 'TEST: omejitev kosov ne velja';
  exception when raise_exception then
    get stacked diagnostics v_detail = pg_exception_detail;
    assert sqlerrm = 'ROUND_LIMIT' and v_detail = '10',
      'TEST: pričakovan ROUND_LIMIT 10, dobljen ' || sqlerrm || ' ' || coalesce(v_detail, '');
  end;

  -- Jed, ki ni na voljo (US-13).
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

  -- Zavrnjeni poskusi ne pustijo kroga brez postavk (NFR-10).
  select count(*) into v_count from public.orders where session_id = v_session;
  assert v_count = 1, 'TEST: neuspel poskus je pustil krog v bazi';

  -- Izbrisana jed ostane v starem krogu z imenom (US-10).
  perform set_config('request.jwt.claims', c_staff, true);
  delete from public.menu_items where id = v_item;
  select count(*) into v_count from public.order_items
    where order_id = v_order and name = 'Test jed' and menu_item_id is null;
  assert v_count = 1, 'TEST: postavka je po izbrisu jedi izgubila ime';

  -- Zaposleni zaključi obisk; v zaključen obisk ni mogoče naročiti (US-11).
  update public.table_sessions set ended_at = now() where id = v_session;
  get diagnostics v_count = row_count;
  assert v_count = 1, 'TEST: zaposleni ni mogel zaključiti obiska';
  perform set_config('request.jwt.claims', c_table, true);
  begin
    perform public.place_order(v_session, jsonb_build_array(
      jsonb_build_object('menu_item_id', v_off, 'quantity', 1)));
    raise exception 'TEST: sprejet je krog v zaključen obisk';
  exception when raise_exception then
    assert sqlerrm = 'SESSION_CLOSED', 'TEST: pričakovan SESSION_CLOSED, dobljen ' || sqlerrm;
  end;

  -- Brez prijave ni dostopa (NFR-04).
  set local role anon;
  perform set_config('request.jwt.claims', '{"role": "anon"}', true);
  begin
    perform count(*) from public.menu_items;
    raise exception 'TEST: neprijavljen uporabnik bere meni';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.place_order(v_session, '[]'::jsonb);
    raise exception 'TEST: neprijavljen uporabnik kliče place_order';
  exception when insufficient_privilege then null;
  end;

end;
$$;

rollback;

select 'TableTap: vsi testi so uspešni' as rezultat;
