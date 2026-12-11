import 'package:material_ui/material_ui.dart';

import '../../backup_restore/repository/backup_repository.dart';
import '../repository/report_repository.dart';

class ReportPage extends StatefulWidget {
  const ReportPage({super.key, required this.role});

  final String role;

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  Map<String, Object?> _sales = {};
  Map<String, Object?> _stock = {};
  List<Map<String, Object?>> _transactions = [];
  bool _loading = true;
  String? _backupMessage;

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

  Future<void> _backup() async {
    try {
      final path = await BackupRepository.createBackup();
      if (!mounted) return;
      setState(() => _backupMessage = 'Backup tersimpan:\n$path');
    } catch (error) {
      if (!mounted) return;
      setState(() => _backupMessage = 'Backup gagal:\n$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final canBackup = widget.role == 'OWNER' || widget.role == 'ADMIN';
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
                          'Rp ${_sales['sales_total']}',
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
                          '${_stock['stock_total']} unit',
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
                        trailing: Text('Rp ${transaction['total']}'),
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
                        onPressed: canBackup ? _backup : null,
                        child: const Text('Buat Backup Database'),
                      ),
                      const SizedBox(height: 16),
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
