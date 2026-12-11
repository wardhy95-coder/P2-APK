import 'package:material_ui/material_ui.dart';

import '../repository/attendance_repository.dart';

class AttendancePage extends StatefulWidget {
  const AttendancePage({super.key, required this.user});

  final Map<String, Object?> user;

  @override
  State<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends State<AttendancePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  List<Map<String, Object?>> _history = [];
  Map<String, Object?>? _openShift;
  bool _loading = true;

  int get _userId => widget.user['id'] as int;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final history = await AttendanceRepository.history(_userId);
      final openShift = await AttendanceRepository.openShift(_userId);
      if (!mounted) return;
      setState(() {
        _history = history;
        _openShift = openShift;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _record(String eventType) async {
    try {
      await AttendanceRepository.recordEvent(
        userId: _userId,
        eventType: eventType,
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _openShiftSession() async {
    final controller = TextEditingController(text: '0');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Buka Shift'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Modal awal',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Buka'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      controller.dispose();
      return;
    }
    final openingCash = int.tryParse(controller.text.trim()) ?? 0;
    controller.dispose();
    try {
      await AttendanceRepository.openShiftSession(
        userId: _userId,
        openingCash: openingCash,
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _closeShift() async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Tutup Shift'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Uang tunai fisik',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Serahkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      controller.dispose();
      return;
    }
    final countedCash = int.tryParse(controller.text.trim());
    controller.dispose();
    if (countedCash == null) return;
    try {
      final result = await AttendanceRepository.closeShift(
        userId: _userId,
        countedCash: countedCash,
      );
      await _load();
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Serah-terima dibuat'),
          content: Text(
            'Kas seharusnya: Rp ${result['expected_cash']}\n'
            'Kas dihitung: Rp ${result['counted_cash']}\n'
            'Selisih: Rp ${result['cash_variance']}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Tutup'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Absensi & Shift'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Absensi'),
            Tab(text: 'Shift'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabs,
              children: [
                Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: () => _record('CHECK_IN'),
                              child: const Text('Absen Masuk'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _record('CHECK_OUT'),
                              child: const Text('Absen Pulang'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: _history.length,
                        itemBuilder: (_, index) {
                          final event = _history[index];
                          return ListTile(
                            title: Text(event['event_type'] as String),
                            subtitle: Text(event['created_at'] as String),
                          );
                        },
                      ),
                    ),
                  ],
                ),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _openShift == null
                            ? 'Tidak ada shift terbuka'
                            : 'Shift terbuka: modal Rp ${_openShift!['opening_cash']}',
                        style: const TextStyle(fontSize: 18),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _openShift == null
                            ? _openShiftSession
                            : null,
                        child: const Text('Buka Shift'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _openShift == null ? null : _closeShift,
                        child: const Text('Tutup & Serahkan Shift'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
