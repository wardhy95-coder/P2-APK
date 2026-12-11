import 'package:material_ui/material_ui.dart';

import '../../shared/constants/app_constants.dart';
import '../../shared/widgets/app_form_field.dart';
import '../../shared/widgets/currency_format.dart';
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
  List<Map<String, Object?>> _pendingHandovers = [];
  Map<String, Object?>? _openShift;
  bool _loading = true;

  int get _userId => widget.user['id'] as int;
  bool get _canReceiveHandover =>
      widget.user['role'] == UserRoles.owner ||
      widget.user['role'] == UserRoles.admin;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: _canReceiveHandover ? 3 : 2, vsync: this);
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
      final pendingHandovers = _canReceiveHandover
          ? await AttendanceRepository.pendingHandovers(actorId: _userId)
          : <Map<String, Object?>>[];
      if (!mounted) return;
      setState(() {
        _history = history;
        _pendingHandovers = pendingHandovers;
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
        content: AppFormField(
          controller: controller,
          label: 'Modal awal',
          keyboardType: TextInputType.number,
          currencyAmount: true,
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
    final openingCash = parseCurrencyInput(controller.text);
    controller.dispose();
    if (openingCash == null || openingCash < 0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Modal awal harus angka nonnegatif')),
        );
      }
      return;
    }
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
        content: AppFormField(
          controller: controller,
          label: 'Uang tunai fisik',
          keyboardType: TextInputType.number,
          currencyAmount: true,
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
    final countedCash = parseCurrencyInput(controller.text);
    controller.dispose();
    if (countedCash == null || countedCash < 0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Uang fisik harus angka nonnegatif')),
        );
      }
      return;
    }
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
            'Kas seharusnya: ${formatRupiah((result['expected_cash'] as num).round())}\n'
            'Kas dihitung: ${formatRupiah((result['counted_cash'] as num).round())}\n'
            'Selisih: ${formatRupiah((result['cash_variance'] as num).round())}',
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

  Future<void> _receiveHandover(Map<String, Object?> handover) async {
    final controller = TextEditingController(
      text: formatCurrencyInput((handover['submitted_cash'] as num).round()),
    );
    final noteController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final received = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final expectedCash = (handover['expected_cash'] as num).round();
          final submittedCash = (handover['submitted_cash'] as num).round();
          final receivedCash = parseCurrencyInput(controller.text);
          final needsReason =
              submittedCash != expectedCash ||
              (receivedCash != null && receivedCash != expectedCash);
          return AlertDialog(
            title: Text('Terima setoran #${handover['id']}'),
            content: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Kas seharusnya: ${formatRupiah(expectedCash)}'),
                    Text('Setoran kasir: ${formatRupiah(submittedCash)}'),
                    Text(
                      'Selisih kasir: '
                      '${formatRupiah(submittedCash - expectedCash)}',
                    ),
                    const SizedBox(height: 12),
                    AppFormField(
                      controller: controller,
                      label: 'Uang yang diterima',
                      keyboardType: TextInputType.number,
                      currencyAmount: true,
                      requiredField: true,
                      validator: (value) {
                        final amount = parseCurrencyInput(value);
                        return amount == null || amount < 0
                            ? 'Jumlah diterima harus angka nonnegatif'
                            : null;
                      },
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    if (needsReason) ...[
                      const SizedBox(height: 8),
                      AppFormField(
                        controller: noteController,
                        label: 'Alasan selisih (wajib)',
                        requiredField: true,
                        validator: (value) => (value ?? '').trim().isEmpty
                            ? 'Jelaskan alasan selisih'
                            : null,
                      ),
                    ],
                    if (receivedCash != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'Selisih penerimaan: '
                          '${formatRupiah(receivedCash - submittedCash)}',
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: () {
                  if (formKey.currentState?.validate() ?? false) {
                    Navigator.pop(dialogContext, true);
                  }
                },
                child: const Text('Konfirmasi penerimaan'),
              ),
            ],
          );
        },
      ),
    );
    if (received != true) {
      controller.dispose();
      noteController.dispose();
      return;
    }
    final amount = parseCurrencyInput(controller.text);
    final reconciliationNote = noteController.text.trim();
    controller.dispose();
    noteController.dispose();
    if (amount == null || amount < 0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Jumlah diterima harus angka nonnegatif'),
          ),
        );
      }
      return;
    }
    try {
      await AttendanceRepository.receiveHandover(
        actorId: _userId,
        handoverId: handover['id'] as int,
        receivedCash: amount,
        reconciliationNote: reconciliationNote,
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Widget _buildHandoverTab() {
    if (_pendingHandovers.isEmpty) {
      return const Center(child: Text('Tidak ada setoran menunggu penerimaan'));
    }
    return ListView.builder(
      itemCount: _pendingHandovers.length,
      itemBuilder: (_, index) {
        final handover = _pendingHandovers[index];
        return Card(
          child: ListTile(
            title: Text(handover['cashier_name'] as String),
            subtitle: Text(
              'Shift #${handover['shift_id']} • ${handover['submitted_at']}',
            ),
            trailing: TextButton(
              onPressed: () => _receiveHandover(handover),
              child: const Text('Terima'),
            ),
            leading: Text(
              formatRupiah((handover['submitted_cash'] as num).round()),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Absensi & Shift'),
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            const Tab(text: 'Absensi'),
            const Tab(text: 'Shift'),
            if (_canReceiveHandover) const Tab(text: 'Setoran'),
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
                              onPressed: () =>
                                  _record(AttendanceEventTypes.checkIn),
                              child: const Text('Absen Masuk'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () =>
                                  _record(AttendanceEventTypes.checkOut),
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
                            : 'Shift terbuka: modal ${formatRupiah((_openShift!['opening_cash'] as num).round())}',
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
                if (_canReceiveHandover) _buildHandoverTab(),
              ],
            ),
    );
  }
}
