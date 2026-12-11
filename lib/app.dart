import 'package:material_ui/material_ui.dart';

import 'attendance/screens/attendance_page.dart';
import 'auth_local/screens/login_page.dart';
import 'auth_local/screens/setup_owner_page.dart';
import 'auth_local/service/auth_service.dart';
import 'pos_checkout/screens/pos_page.dart';
import 'products_qr/screens/product_list_page.dart';
import 'reports/screens/report_page.dart';
import 'shared/sqlite/database.dart';
import 'stock_movements/screens/stock_page.dart';

class PosApp extends StatelessWidget {
  const PosApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'POS Offline',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1565C0)),
        useMaterial3: true,
      ),
      home: const AppStartupPage(),
    );
  }
}

class AppStartupPage extends StatefulWidget {
  const AppStartupPage({super.key});

  @override
  State<AppStartupPage> createState() => _AppStartupPageState();
}

class _AppStartupPageState extends State<AppStartupPage> {
  bool _databaseReady = false;
  String? _databaseError;
  bool _hasUsers = false;
  Map<String, Object?>? _currentUser;

  @override
  void initState() {
    super.initState();
    _openDatabase();
  }

  Future<void> _openDatabase() async {
    try {
      await AppDatabase.instance;
      final hasUsers = await AuthService.hasUsers();
      if (!mounted) return;
      setState(() {
        _databaseReady = true;
        _hasUsers = hasUsers;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _databaseError = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_databaseError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Gagal membuka database:\n$_databaseError'),
          ),
        ),
      );
    }
    if (!_databaseReady) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Menyiapkan database lokal...'),
            ],
          ),
        ),
      );
    }
    if (_currentUser != null) {
      return DashboardPage(
        user: _currentUser!,
        onLogout: () => setState(() => _currentUser = null),
      );
    }
    if (!_hasUsers) {
      return SetupOwnerPage(
        onOwnerCreated: () => setState(() => _hasUsers = true),
      );
    }
    return LoginPage(onLogin: (user) => setState(() => _currentUser = user));
  }
}

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key, required this.user, required this.onLogout});

  final Map<String, Object?> user;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('POS Offline'),
        actions: [
          IconButton(
            tooltip: 'Keluar',
            onPressed: onLogout,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Halo, ${user['name']}',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text('Role: ${user['role']}'),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Fondasi aplikasi siap',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text('Database SQLite lokal telah dibuat dan aktif.'),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              ProductListPage(role: user['role'] as String),
                        ),
                      );
                    },
                    child: const Text('Buka Master Produk'),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => PosPage(user: user)),
                      );
                    },
                    child: const Text('Buka Kasir'),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => StockPage(user: user),
                        ),
                      );
                    },
                    child: const Text('Buka Stok & Opname'),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => AttendancePage(user: user),
                        ),
                      );
                    },
                    child: const Text('Buka Absensi & Shift'),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              ReportPage(role: user['role'] as String),
                        ),
                      );
                    },
                    child: const Text('Buka Laporan & Backup'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
