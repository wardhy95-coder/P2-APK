import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../backup_restore/repository/backup_repository.dart';
import '../../shared/widgets/currency_format.dart';
import '../../shared/constants/app_constants.dart';
import '../repository/report_repository.dart';

class ReportPage extends StatefulWidget {
  const ReportPage({
    super.key,
    required this.user,
    required this.onRestoreCompleted,
  });

  final Map<String, Object?> user;
  final VoidCallback onRestoreCompleted;

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  Map<String, Object?> _sales = {};
  Map<String, Object?> _stock = {};
  List<Map<String, Object?>> _transactions = [];
  List<File> _backups = [];
  bool _loading = true;
  bool _backupBusy = false;
  String? _backupMessage;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _load();
    _loadBackups();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final sales = await ReportRepository.salesSummary();
      final stock = await ReportRepository.stockSummary();
      final transactions = await ReportRepository.recentTransactions();
      if (!mounted) return;
      setState(() {
        _sales = sales;
        _stock = stock;
        _transactions = transactions;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  bool get _canBackup =>
      widget.user['role'] == UserRoles.owner ||
      widget.user['role'] == UserRoles.admin;

  Future<void> _loadBackups() async {
    if (!_canBackup) return;
    try {
      final backups = await BackupRepository.listBackups(
        actorId: widget.user['id'] as int,
      );
      if (mounted) setState(() => _backups = backups);
    } catch (error) {
      if (!mounted) return;
      setState(() => _backupMessage = 'Gagal memuat daftar backup:\n$error');
    }
  }

  Future<void> _backup() async {
    if (_backupBusy) return;
    setState(() => _backupBusy = true);
    try {
      final path = await BackupRepository.createBackup(
        actorId: widget.user['id'] as int,
      );
      if (!mounted) return;
      setState(() => _backupMessage = 'Backup tersimpan:\n$path');
      await _loadBackups();
    } catch (error) {
      if (!mounted) return;
      setState(() => _backupMessage = 'Backup gagal:\n$error');
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _restore(File backup) async {
    if (_backupBusy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Pulihkan backup?'),
        content: Text(
          'Database saat ini akan diganti dengan ${backup.uri.pathSegments.last}. '
          'Pastikan data terbaru sudah dibackup. Anda akan diminta masuk '
          'kembali setelah pemulihan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Pulihkan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _backupBusy = true);
    try {
      await BackupRepository.restoreBackup(
        actorId: widget.user['id'] as int,
        backupPath: backup.path,
      );
      if (!mounted) return;
      widget.onRestoreCompleted();
    } catch (error) {
      if (!mounted) return;
      setState(() => _backupMessage = 'Pemulihan backup gagal:\n$error');
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _showTransactionDetails(Map<String, Object?> transaction) async {
    try {
      final items = await ReportRepository.transactionDetails(
        transaction['id'] as int,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Rincian transaksi'),
          content: SizedBox(
            width: 440,
            child: items.isEmpty
                ? const Text('Tidak ada rincian item.')
                : ListView(
                    shrinkWrap: true,
                    children: [
                      for (final item in items) ...[
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(item['product_name'] as String),
                          subtitle: Text(
                            '${formatQuantity((item['quantity'] as num).toDouble())} x '
                            '${formatRupiah((item['unit_price'] as num).round())}',
                          ),
                          trailing: Text(
                            formatRupiah((item['line_total'] as num).round()),
                          ),
                        ),
                        for (final addOn
                            in item['add_ons'] as List<Map<String, Object?>>)
                          Padding(
                            padding: const EdgeInsets.only(left: 16),
                            child: Text(
                              '+ ${addOn['addon_name']} • '
                              '${formatQuantity((item['quantity'] as num).toDouble())} x '
                              '${addOn['quantity']} @ '
                              '${formatRupiah((addOn['unit_price'] as num).round())} = '
                              '${formatRupiah(((item['quantity'] as num) * (addOn['quantity'] as num) * (addOn['unit_price'] as num)).round())}',
                            ),
                          ),
                      ],
                    ],
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Tutup'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memuat rincian transaksi: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final canBackup = _canBackup;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Laporan & Backup'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Ringkasan'),
            Tab(text: 'Backup'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabs,
              children: [
                ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      child: ListTile(
                        title: const Text('Total Penjualan'),
                        subtitle: Text(
                          formatRupiah(
                            (_sales['sales_total'] as num?)?.round() ?? 0,
                          ),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        trailing: Text(
                          '${_sales['transaction_count']} transaksi',
                        ),
                      ),
                    ),
                    Card(
                      child: ListTile(
                        title: const Text('Stok'),
                        subtitle: Text(
                          '${_stock['product_count']} produk • '
                          '${formatQuantity((_stock['stock_total'] as num).toDouble())} unit',
                        ),
                        trailing: Text(
                          '${_stock['low_stock_count']} stok minimum',
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Transaksi Terakhir',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    ..._transactions.map(
                      (transaction) => ListTile(
                        title: Text(transaction['client_tx_id'] as String),
                        subtitle: Text(
                          '${transaction['payment_method']} • '
                          '${transaction['created_at']}',
                        ),
                        trailing: Text(
                          formatRupiah((transaction['total'] as num).round()),
                        ),
                        onTap: () => _showTransactionDetails(transaction),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FilledButton(
                        onPressed: canBackup && !_backupBusy ? _backup : null,
                        child: Text(
                          _backupBusy ? 'Memproses...' : 'Buat Backup Database',
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (canBackup) ...[
                        const Text(
                          'Backup lokal tersedia untuk pemulihan pada perangkat ini.',
                        ),
                        const SizedBox(height: 8),
                        if (_backups.isEmpty)
                          const Text('Belum ada file backup lokal.')
                        else
                          ..._backups.map(
                            (backup) => Card(
                              child: ListTile(
                                title: Text(
                                  backup.uri.pathSegments.last,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: TextButton(
                                  onPressed: _backupBusy
                                      ? null
                                      : () => _restore(backup),
                                  child: const Text('Pulihkan'),
                                ),
                              ),
                            ),
                          ),
                      ],
                      if (_backupMessage != null)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(_backupMessage!),
                          ),
                        ),
                      if (!canBackup)
                        const Text(
                          'Backup hanya dapat dibuat oleh Owner atau Admin.',
                        ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
