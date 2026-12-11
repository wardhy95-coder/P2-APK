import 'package:material_ui/material_ui.dart';

import 'add_ons/screens/add_on_management_page.dart';
import 'attendance/screens/attendance_page.dart';
import 'auth_local/screens/login_page.dart';
import 'auth_local/screens/setup_owner_page.dart';
import 'auth_local/service/auth_service.dart';
import 'pos_checkout/screens/pos_page.dart';
import 'products_qr/screens/product_list_page.dart';
import 'reports/screens/report_page.dart';
import 'shared/constants/app_constants.dart';
import 'shared/printer/printer_settings_page.dart';
import 'shared/sqlite/database.dart';
import 'shared/store/store_profile_page.dart';
import 'stock_movements/screens/stock_page.dart';
import 'workforce/screens/workforce_page.dart';

class PosApp extends StatelessWidget {
  const PosApp({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF1565C0),
    );
    return MaterialApp(
      title: 'POS Offline',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: colorScheme,
        useMaterial3: true,
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
          contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        ),
        navigationBarTheme: NavigationBarThemeData(
          height: 68,
          indicatorColor: colorScheme.secondaryContainer,
        ),
        navigationRailTheme: NavigationRailThemeData(
          useIndicator: true,
          indicatorColor: colorScheme.secondaryContainer,
        ),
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

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key, required this.user, required this.onLogout});

  final Map<String, Object?> user;
  final VoidCallback onLogout;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int _selectedIndex = 0;
  List<Widget>? _pages;

  bool get _canManageStore {
    final role = widget.user['role'];
    return role == UserRoles.owner || role == UserRoles.admin;
  }

  List<_DashboardTab> get _tabs => const [
    _DashboardTab(
      id: 'home',
      label: 'Beranda',
      icon: Icons.home_outlined,
      selectedIcon: Icons.home,
    ),
    _DashboardTab(
      id: 'pos',
      label: 'Kasir',
      icon: Icons.point_of_sale_outlined,
      selectedIcon: Icons.point_of_sale,
    ),
    _DashboardTab(
      id: 'modules',
      label: 'Modul',
      icon: Icons.apps_outlined,
      selectedIcon: Icons.apps,
    ),
    _DashboardTab(
      id: 'settings',
      label: 'Setelan',
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings,
    ),
  ];

  int _indexFor(String id) => _tabs.indexWhere((tab) => tab.id == id);

  List<Widget> _createPages(BuildContext context) => [
    _buildHomePage(context),
    PosPage(user: widget.user),
    _buildModulesPage(context),
    _buildSettingsPage(context),
  ];

  @override
  Widget build(BuildContext context) {
    final tabs = _tabs;
    _pages ??= _createPages(context);
    final wideLayout = MediaQuery.sizeOf(context).width >= 800;
    final activeTab = tabs[_selectedIndex];

    return Scaffold(
      appBar: activeTab.id == 'pos'
          ? null
          : AppBar(
              title: Text(
                activeTab.label == 'Beranda' ? 'POS Offline' : activeTab.label,
              ),
              actions: [
                IconButton(
                  tooltip: 'Keluar',
                  onPressed: widget.onLogout,
                  icon: const Icon(Icons.logout),
                ),
              ],
            ),
      body: Row(
        children: [
          if (wideLayout)
            NavigationRail(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (index) {
                setState(() => _selectedIndex = index);
              },
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final tab in tabs)
                  NavigationRailDestination(
                    icon: Icon(tab.icon),
                    selectedIcon: Icon(tab.selectedIcon),
                    label: Text(tab.label),
                  ),
              ],
            ),
          Expanded(
            child: IndexedStack(index: _selectedIndex, children: _pages!),
          ),
        ],
      ),
      bottomNavigationBar: wideLayout
          ? null
          : NavigationBar(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (index) {
                setState(() => _selectedIndex = index);
              },
              destinations: [
                for (final tab in tabs)
                  NavigationDestination(
                    icon: Icon(tab.icon),
                    selectedIcon: Icon(tab.selectedIcon),
                    label: tab.label,
                  ),
              ],
            ),
    );
  }

  Widget _buildHomePage(BuildContext context) {
    final role = widget.user['role'] as String;
    final roleLabel = switch (role) {
      UserRoles.owner => 'Owner',
      UserRoles.admin => 'Admin',
      UserRoles.cashier => 'Kasir',
      _ => role,
    };
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Halo, ${widget.user['name']}',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          'Masuk sebagai $roleLabel',
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 20),
        Card(
          color: Theme.of(context).colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.point_of_sale,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                  size: 32,
                ),
                const SizedBox(height: 12),
                Text(
                  'Mulai transaksi',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Buat pesanan baru atau lanjutkan dari antrian pelanggan.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () =>
                      setState(() => _selectedIndex = _indexFor('pos')),
                  child: const Text('Buka kasir'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.apps),
          title: const Text('Modul operasional'),
          subtitle: const Text('Produk, stok, absensi, dan laporan'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => setState(() => _selectedIndex = _indexFor('modules')),
        ),
      ],
    );
  }

  Widget _buildModulesPage(BuildContext context) {
    final role = widget.user['role'] as String;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1000
            ? 3
            : constraints.maxWidth >= 600
            ? 2
            : 1;
        return GridView(
          padding: const EdgeInsets.all(16),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: 112,
          ),
          children: [
            if (role == UserRoles.owner)
              _DashboardMenuCard(
                icon: Icons.groups_outlined,
                title: 'Manajemen Workforce',
                subtitle: 'Akun dan keaktifan staf',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => WorkforcePage(user: widget.user),
                  ),
                ),
              ),
            _DashboardMenuCard(
              icon: Icons.inventory_2_outlined,
              title: 'Master Produk',
              subtitle: 'Kelola produk dan harga',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ProductListPage(user: widget.user),
                ),
              ),
            ),
            if (role == UserRoles.owner || role == UserRoles.admin)
              _DashboardMenuCard(
                icon: Icons.add_circle_outline,
                title: 'Add-On',
                subtitle: 'Kelola topping dan tambahan',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AddOnManagementPage(user: widget.user),
                  ),
                ),
              ),
            _DashboardMenuCard(
              icon: Icons.warehouse_outlined,
              title: 'Stok & Opname',
              subtitle: 'Mutasi dan hitung stok',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => StockPage(user: widget.user)),
              ),
            ),
            _DashboardMenuCard(
              icon: Icons.calendar_month_outlined,
              title: 'Absensi & Shift',
              subtitle: 'Absensi dan serah-terima',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => AttendancePage(user: widget.user),
                ),
              ),
            ),
            _DashboardMenuCard(
              icon: Icons.bar_chart_outlined,
              title: 'Laporan & Backup',
              subtitle: 'Rekap penjualan dan data',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ReportPage(
                    user: widget.user,
                    onRestoreCompleted: widget.onLogout,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSettingsPage(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_canManageStore)
          ListTile(
            leading: const Icon(Icons.storefront_outlined),
            title: const Text('Identitas Toko'),
            subtitle: const Text('Nama, alamat, dan logo struk'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    StoreProfilePage(actorId: widget.user['id'] as int),
              ),
            ),
          ),
        ListTile(
          leading: const Icon(Icons.print_outlined),
          title: const Text('Printer Resi'),
          subtitle: const Text('Pengaturan Bluetooth dan lebar kertas'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const PrinterSettingsPage()),
          ),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.logout),
          title: const Text('Keluar dari akun'),
          onTap: widget.onLogout,
        ),
      ],
    );
  }
}

class _DashboardTab {
  const _DashboardTab({
    required this.id,
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String id;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class _DashboardMenuCard extends StatelessWidget {
  const _DashboardMenuCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: colorScheme.onPrimaryContainer),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
