import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'customer/table_gate.dart';
import 'login_screen.dart';
import 'repository.dart';
import 'staff/staff_home.dart';

// Vrednosti pridejo iz env.json: flutter run --dart-define-from-file=env.json
const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseKey = String.fromEnvironment('SUPABASE_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (_supabaseUrl.isEmpty || _supabaseKey.isEmpty) {
    throw StateError(
      'Manjka SUPABASE_URL ali SUPABASE_KEY. Zaženi z --dart-define-from-file=env.json.',
    );
  }
  await Supabase.initialize(url: _supabaseUrl, publishableKey: _supabaseKey);
  runApp(const TableTapApp());
}

class TableTapApp extends StatelessWidget {
  const TableTapApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TableTap',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFE65100)),
      ),
      home: const AuthGate(),
    );
  }
}

/// Izbere vmesnik glede na prijavo: prijava, zaposleni ali naprava mize.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<void>(
      stream: repo.authChanges,
      builder: (context, _) {
        if (!repo.signedIn) return const LoginScreen();
        return repo.isStaff ? const StaffHome() : const TableGate();
      },
    );
  }
}
