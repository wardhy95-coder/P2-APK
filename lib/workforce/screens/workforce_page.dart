import 'package:material_ui/material_ui.dart';

import '../../auth_local/service/auth_service.dart';
import '../../shared/constants/app_constants.dart';

class WorkforcePage extends StatefulWidget {
  const WorkforcePage({super.key, required this.user});

  final Map<String, Object?> user;

  @override
  State<WorkforcePage> createState() => _WorkforcePageState();
}

class _WorkforcePageState extends State<WorkforcePage> {
  List<Map<String, Object?>> _members = [];
  bool _loading = true;
  String? _error;

  int get _ownerId => widget.user['id'] as int;
  bool get _isOwner => widget.user['role'] == UserRoles.owner;
  int get _activeCount =>
      _members.where((member) => member['active'] == 1).length;
  int get _checkedInCount => _members
      .where(
        (member) =>
            member['active'] == 1 && member['today_event'] == 'CHECK_IN',
      )
      .length;

  @override
  void initState() {
    super.initState();
    if (_isOwner) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final members = await AuthService.workforceOverview(
        ownerId: _ownerId,
        day: DateTime.now(),
      );
      if (!mounted) return;
      setState(() {
        _members = members;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _createMember() async {
    final nameController = TextEditingController();
    final pinController = TextEditingController();
    var role = UserRoles.cashier;
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Tambah anggota workforce'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nama'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: role,
                decoration: const InputDecoration(labelText: 'Role'),
                items: const [
                  DropdownMenuItem(
                    value: UserRoles.admin,
                    child: Text('Admin'),
                  ),
                  DropdownMenuItem(
                    value: UserRoles.cashier,
                    child: Text('Kasir'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setDialogState(() => role = value);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pinController,
                keyboardType: TextInputType.number,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'PIN (minimal 6 digit)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, role),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    if (result == null) {
      nameController.dispose();
      pinController.dispose();
      return;
    }

    try {
      await AuthService.createWorkforceMember(
        ownerId: _ownerId,
        name: nameController.text,
        pin: pinController.text,
        role: result,
      );
      if (mounted) _showMessage('Akun workforce berhasil dibuat');
    } catch (error) {
      if (mounted) _showMessage(error.toString());
    } finally {
      nameController.dispose();
      pinController.dispose();
    }
    if (mounted) await _load();
  }

  Future<void> _editMember(Map<String, Object?> member) async {
    final pinController = TextEditingController();
    var role = member['role'] as String;
    var active = member['active'] == 1;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Kelola ${member['name']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: role,
                decoration: const InputDecoration(labelText: 'Role'),
                items: const [
                  DropdownMenuItem(
                    value: UserRoles.admin,
                    child: Text('Admin'),
                  ),
                  DropdownMenuItem(
                    value: UserRoles.cashier,
                    child: Text('Kasir'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setDialogState(() => role = value);
                },
              ),
              TextField(
                controller: pinController,
                keyboardType: TextInputType.number,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'PIN baru (kosongkan jika tetap)',
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Akun aktif'),
                value: active,
                onChanged: (value) => setDialogState(() => active = value),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    if (result != true) {
      pinController.dispose();
      return;
    }

    try {
      await AuthService.updateWorkforceMember(
        ownerId: _ownerId,
        userId: member['id'] as int,
        role: role,
        active: active,
        pin: pinController.text.isEmpty ? null : pinController.text,
      );
      if (mounted) _showMessage('Perubahan akun berhasil disimpan');
    } catch (error) {
      if (mounted) _showMessage(error.toString());
    } finally {
      pinController.dispose();
    }
    if (mounted) await _load();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    if (!_isOwner) {
      return Scaffold(
        appBar: AppBar(title: const Text('Manajemen Workforce')),
        body: const Center(child: Text('Akses hanya tersedia untuk Owner.')),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Manajemen Workforce'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _loading ? null : _createMember,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Tambah staf'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: _load,
                      child: const Text('Coba lagi'),
                    ),
                  ],
                ),
              ),
            )
          : _buildOverview(),
    );
  }

  Widget _buildOverview() {
    final activeMembers = _members
        .where((member) => member['active'] == 1)
        .toList(growable: false);
    final inactiveMembers = _members
        .where((member) => member['active'] != 1)
        .toList(growable: false);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        Text(
          'Ringkasan hari ini',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _SummaryCard(
              label: 'Staf aktif',
              value: '$_activeCount',
              icon: Icons.groups_outlined,
            ),
            _SummaryCard(
              label: 'Sedang bertugas',
              value: '$_checkedInCount',
              icon: Icons.how_to_reg_outlined,
            ),
          ],
        ),
        const SizedBox(height: 24),
        _MemberSection(
          title: 'Akun aktif',
          members: activeMembers,
          onEdit: _editMember,
        ),
        const SizedBox(height: 20),
        _MemberSection(
          title: 'Akun nonaktif',
          members: inactiveMembers,
          onEdit: _editMember,
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 170,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 12),
              Text(value, style: Theme.of(context).textTheme.headlineMedium),
              Text(label, style: Theme.of(context).textTheme.bodyMedium),
            ],
          ),
        ),
      ),
    );
  }
}

class _MemberSection extends StatelessWidget {
  const _MemberSection({
    required this.title,
    required this.members,
    required this.onEdit,
  });

  final String title;
  final List<Map<String, Object?>> members;
  final ValueChanged<Map<String, Object?>> onEdit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$title (${members.length})',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (members.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('Belum ada akun pada bagian ini.'),
          )
        else
          ...members.map(
            (member) => Card(
              child: ListTile(
                leading: CircleAvatar(
                  child: Icon(
                    member['role'] == UserRoles.admin
                        ? Icons.manage_accounts_outlined
                        : Icons.point_of_sale,
                  ),
                ),
                title: Text(member['name'] as String),
                subtitle: Text(_memberStatus(member)),
                trailing: IconButton(
                  tooltip: 'Kelola akun',
                  onPressed: () => onEdit(member),
                  icon: const Icon(Icons.edit_outlined),
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _memberStatus(Map<String, Object?> member) {
    final role = member['role'] == UserRoles.admin ? 'Admin' : 'Kasir';
    final attendance = switch (member['today_event']) {
      'CHECK_IN' => 'Sudah absen masuk',
      'CHECK_OUT' => 'Sudah absen pulang',
      _ => 'Belum ada absensi hari ini',
    };
    final shift = member['has_open_shift'] == 1 ? ' · Shift terbuka' : '';
    return '$role · $attendance$shift';
  }
}
