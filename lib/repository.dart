import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

  /// Preveri geslo prijavljenega računa (izhod iz načina gosta).
  /// Vrne sporočilo o napaki ali null, če je geslo pravilno.
  Future<String?> confirmPassword(String password) async {
    final error = await signIn(_db.auth.currentUser!.email!, password);
    return error == _wrongCredentials ? 'Napačno geslo' : error;
  }

  Future<void> signOut() async {
    await _prefs.remove(_tableKey);
    await _db.auth.signOut();
  }

  // ---------- Številka mize te naprave ----------

  static const _tableKey = 'table_number';

  Future<int?> tableNumber() => _prefs.getInt(_tableKey);

  Future<void> setTableNumber(int number) => _prefs.setInt(_tableKey, number);
}

final repo = Repository();

const _wrongCredentials = 'Napačna e-pošta ali geslo';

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
