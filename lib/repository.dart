import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';

/// Vsi klici na strežnik in lokalno shrambo. Zasloni Supabase ne kličejo neposredno.
class Repository {
  SupabaseClient get _db => Supabase.instance.client;
  late final _prefs = SharedPreferencesAsync();

  // ---------- Prijava ----------

  /// Dogodek ob vsaki prijavi, odjavi ali osvežitvi seje.
  Stream<void> get authChanges => _db.auth.onAuthStateChange;

  bool get signedIn => _db.auth.currentSession != null;

  /// Zaposleni ima v računu app_metadata.role = 'staff'; vsak drug račun je račun mize.
  bool get isStaff => _db.auth.currentUser?.appMetadata['role'] == 'staff';

  /// Vrne sporočilo o napaki ali null ob uspehu.
  Future<String?> signIn(String email, String password) async {
    try {
      await _db.auth.signInWithPassword(email: email, password: password);
      return null;
    } catch (e) {
      return authErrorMessage(e);
    }
  }

  /// Preveri geslo prijavljenega računa (dejanja osebja na napravi mize).
  /// Vrne sporočilo o napaki ali null, če je geslo pravilno.
  Future<String?> confirmPassword(String password) async {
    final error = await signIn(_db.auth.currentUser!.email!, password);
    return error == _wrongCredentials ? 'Napačno geslo' : error;
  }

  /// Odjava; naprava pozabi tudi številko mize. Aplikacija nato pokaže prijavo.
  Future<void> signOut() async {
    await clearTableNumber();
    await _db.auth.signOut();
  }

  // ---------- Številka mize te naprave ----------

  static const _tableKey = 'table_number';

  Future<int?> tableNumber() => _prefs.getInt(_tableKey);

  Future<void> setTableNumber(int number) => _prefs.setInt(_tableKey, number);

  Future<void> clearTableNumber() => _prefs.remove(_tableKey);

  // ---------- Obisk ----------

  /// Odprt obisk mize ali null, če ga ni.
  Future<TableSession?> openSession(int tableNumber) async {
    final row = await _db
        .from('table_sessions')
        .select()
        .eq('table_number', tableNumber)
        .isFilter('ended_at', null)
        .maybeSingle();
    return row == null ? null : TableSession.fromJson(row);
  }

  Future<TableSession> startSession(int tableNumber, int guests) async {
    try {
      final row = await _db
          .from('table_sessions')
          .insert({'table_number': tableNumber, 'guests': guests})
          .select()
          .single();
      return TableSession.fromJson(row);
    } on PostgrestException catch (e) {
      // 23505: miza že ima odprt obisk (začet na drugi napravi), nadaljujemo tega.
      final open = e.code == '23505' ? await openSession(tableNumber) : null;
      if (open == null) rethrow;
      return open;
    }
  }

  /// Dogodek, ko je obisk zaključen.
  Stream<void> sessionEnded(String sessionId) => _db
      .from('table_sessions')
      .stream(primaryKey: ['id'])
      .eq('id', sessionId)
      .where((rows) => rows.isEmpty || rows.first['ended_at'] != null);

  /// Zaključi obisk (funkcija close_session); vsi krogi morajo biti končani.
  /// Vrne sporočilo o napaki ali null ob uspehu.
  Future<String?> closeSession(String sessionId) async {
    try {
      await _db.rpc('close_session', params: {'p_session_id': sessionId});
      return null;
    } catch (e) {
      final message = errorMessage(e);
      // Obisk je medtem zaključil nekdo drug: cilj je dosežen.
      return message == sessionClosedMessage ? null : message;
    }
  }

  /// Kvota obiska (funkcija quota_state): [left] kosov je še na voljo do premora,
  /// [quota] je cela kvota, [waitSeconds] preostanek premora (0, če premora ni).
  Future<({int left, int quota, int waitSeconds})> quota(
    String sessionId,
  ) async {
    final row = await _db
        .rpc('quota_state', params: {'p_session_id': sessionId})
        .single();
    final quota = row['quota'] as int;
    return (
      left: quota - (row['used'] as int),
      quota: quota,
      waitSeconds: row['wait_seconds'] as int,
    );
  }

  // ---------- Meni ----------

  /// Vse jedi; ob vsaki spremembi menija pride nov seznam.
  Stream<List<MenuItem>> menu() => _db
      .from('menu_items')
      .stream(primaryKey: ['id'])
      .order('name', ascending: true)
      .map((rows) => rows.map(MenuItem.fromJson).toList());

  // ---------- Krogi ----------

  static const _orderColumns =
      'id, status, created_at, order_items(name, quantity), table_sessions(table_number)';

  /// Krogi obiska, najnovejši prvi; ob vsaki spremembi statusa pride nov seznam.
  /// Postavke niso v sprotnem toku, zato se ob vsakem dogodku preberejo znova.
  Stream<List<Order>> sessionOrders(String sessionId) => _db
      .from('orders')
      .stream(primaryKey: ['id'])
      .eq('session_id', sessionId)
      .asyncMap((_) async {
        final rows = await _db
            .from('orders')
            .select(_orderColumns)
            .eq('session_id', sessionId)
            .order('created_at', ascending: false);
        return rows.map(Order.fromJson).toList();
      });

  /// Krogi vseh miz v zadnjih 24 urah, najstarejši prvi (seznam za zaposlenega).
  Stream<List<Order>> recentOrders() {
    final since = DateTime.now()
        .toUtc()
        .subtract(const Duration(hours: 24))
        .toIso8601String();
    return _db
        .from('orders')
        .stream(primaryKey: ['id'])
        .gte('created_at', since)
        .asyncMap((_) async {
          final rows = await _db
              .from('orders')
              .select(_orderColumns)
              .gte('created_at', since)
              .order('created_at', ascending: true);
          return rows.map(Order.fromJson).toList();
        });
  }

  /// Spremeni status kroga samo, če je še v statusu [from].
  /// Vrne false, če ga je medtem spremenil nekdo drug.
  Future<bool> setOrderStatus(
    int id, {
    required String from,
    required String to,
  }) async {
    final rows = await _db
        .from('orders')
        .update({'status': to})
        .eq('id', id)
        .eq('status', from)
        .select('id');
    return rows.isNotEmpty;
  }

  // ---------- Urejanje menija (zaposleni) ----------

  /// Doda jed ali shrani spremembe obstoječe, če je podan [id].
  /// Shrani novo jed ([old] je null) ali spremembe obstoječe. Jed obdrži fotografijo
  /// [imagePath] (null = brez fotografije), razen če je podana nova [photo].
  // ponytail: če shranjevanje jedi po nalaganju ne uspe, nova fotografija ostane v shrambi
  // brez jedi. Ko bo to motilo, jo ob napaki izbriši.
  Future<void> saveMenuItem({
    MenuItem? old,
    required String name,
    required String description,
    required String category,
    String? imagePath,
    Uint8List? photo,
  }) async {
    if (photo != null) {
      // Izbirnik fotografijo shrani kot PNG (če je prosojna) ali JPG. Vsaka dobi novo ime,
      // da naprave po zamenjavi ne pokažejo stare iz predpomnilnika.
      final type = photo.firstOrNull == 0x89 ? 'png' : 'jpg';
      imagePath = '${DateTime.now().millisecondsSinceEpoch}.$type';
      await _db.storage.from(_photos).uploadBinary(imagePath, photo);
    }
    final data = {
      'name': name,
      'description': description,
      'category': category,
      'image_path': imagePath,
    };
    if (old == null) {
      await _db.from('menu_items').insert(data);
    } else {
      await _db.from('menu_items').update(data).eq('id', old.id);
      if (old.imagePath != imagePath) await _removePhoto(old.imagePath);
    }
  }

  Future<void> setAvailable(int id, bool available) =>
      _db.from('menu_items').update({'available': available}).eq('id', id);

  Future<void> deleteMenuItem(MenuItem item) async {
    await _db.from('menu_items').delete().eq('id', item.id);
    await _removePhoto(item.imagePath);
  }

  // ---------- Fotografije jedi ----------

  static const _photos = 'dish-photos';

  /// Naslov fotografije. Shramba je zasebna, zato zahtevek potrebuje [photoHeaders].
  String photoUrl(String path) =>
      '${_db.storage.url}/object/authenticated/$_photos/$path';

  /// Glave s ključem projekta in žetonom prijavljenega računa.
  Map<String, String> get photoHeaders => {
    ..._db.auth.headers,
    'Authorization': 'Bearer ${_db.auth.currentSession?.accessToken}',
  };

  /// Izbriše fotografijo, ki je nobena jed ne uporablja več. Jed je takrat že shranjena,
  /// zato neuspeh ni napaka za uporabnika: v shrambi ostane le odvečna datoteka.
  Future<void> _removePhoto(String? path) async {
    if (path == null) return;
    try {
      await _db.storage.from(_photos).remove([path]);
    } catch (_) {}
  }

  // ---------- Mize (zaposleni) ----------

  /// Odprti obiski po številki mize; ob vsaki spremembi pride nov seznam.
  // ponytail: tok prebere vse obiske in zaprte izloči v aplikaciji, ker sprotni
  // filter ne podpira »is null«. Ko bo zaprtih obiskov več tisoč, jih arhiviraj.
  Stream<List<TableSession>> openSessions() => _db
      .from('table_sessions')
      .stream(primaryKey: ['id'])
      .order('table_number', ascending: true)
      .map(
        (rows) => [
          for (final row in rows)
            if (row['ended_at'] == null) TableSession.fromJson(row),
        ],
      );

  /// Število krogov obiska, ki so še »Prejeto« ali »V pripravi«.
  Future<int> activeOrderCount(String sessionId) async {
    final rows = await _db
        .from('orders')
        .select('id')
        .eq('session_id', sessionId)
        .inFilter('status', ['received', 'preparing']);
    return rows.length;
  }

  /// Odda krog. Vrne sporočilo o napaki ali null ob uspehu.
  Future<String?> placeOrder(
    String sessionId,
    List<Map<String, int>> items,
  ) async {
    try {
      await _db.rpc(
        'place_order',
        params: {'p_session_id': sessionId, 'p_items': items},
      );
      return null;
    } catch (e) {
      return orderErrorMessage(e);
    }
  }
}

final repo = Repository();

const _wrongCredentials = 'Napačna e-pošta ali geslo';
const sessionClosedMessage = 'Obisk je zaključen';

/// Napako pri prijavi prevede v sporočilo za uporabnika.
String authErrorMessage(Object error) {
  // AuthRetryableFetchException pomeni, da strežnik ni dosegljiv.
  if (error is AuthException && error is! AuthRetryableFetchException) {
    return error.code == 'invalid_credentials'
        ? _wrongCredentials
        : 'Prijava ni uspela: ${error.message}';
  }
  return 'Ni povezave';
}

/// Napako pri klicu na strežnik prevede v sporočilo za uporabnika.
String errorMessage(Object error) {
  if (error is StorageException) {
    return switch (error.statusCode) {
      '413' => 'Fotografija je prevelika (največ 2 MB)',
      // Brez številke statusa strežnik ni odgovoril.
      final code when int.tryParse(code ?? '') == null => 'Ni povezave',
      _ => 'Fotografija ni shranjena: ${error.message}',
    };
  }
  if (error is! PostgrestException) return 'Ni povezave';
  return switch (error.message) {
    'ACTIVE_ORDERS' => 'Miza ima še naročila, ki niso končana',
    'SESSION_CLOSED' => sessionClosedMessage,
    _ => 'Napaka: ${error.message}',
  };
}

/// Sporočilo, ko gost želi več kosov, kot jih je do premora še na voljo (US-12).
String quotaMessage(int left) =>
    'Naročite lahko največ ${piecesLabel(left)}, nato sledi premor';

/// Napako funkcije place_order prevede v sporočilo za gosta.
String orderErrorMessage(Object error) {
  if (error is! PostgrestException) {
    return 'Ni povezave. Naročilo ni bilo oddano.';
  }
  final detail = '${error.details}';
  return switch (error.message) {
    'ROUND_LIMIT' => quotaMessage(int.tryParse(detail) ?? 0),
    'COOLDOWN' =>
      'Premor: naslednje naročilo lahko oddate čez ${((int.tryParse(detail) ?? 60) / 60).ceil()} min',
    'ITEM_UNAVAILABLE' => 'Jed $detail ni več na voljo',
    'BAD_QUANTITY' => 'Neveljavna količina',
    'SESSION_CLOSED' => sessionClosedMessage,
    _ => 'Naročilo ni bilo oddano: ${error.message}',
  };
}
