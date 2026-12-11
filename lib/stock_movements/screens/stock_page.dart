import 'package:material_ui/material_ui.dart';

import '../../products_qr/repository/product_repository.dart';
import '../../shared/constants/app_constants.dart';
import '../../shared/widgets/app_form_field.dart';
import '../../shared/widgets/currency_format.dart';
import '../repository/stock_repository.dart';

class StockPage extends StatefulWidget {
  const StockPage({super.key, required this.user});

  final Map<String, Object?> user;

  @override
  State<StockPage> createState() => _StockPageState();
}

class _StockPageState extends State<StockPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  List<Product> _products = [];
  List<StockMovementRow> _movements = [];
  List<Map<String, Object?>> _opnameSessions = [];
  bool _loading = true;

  int get _userId => widget.user['id'] as int;
  bool get _isManager =>
      widget.user['role'] == UserRoles.owner ||
      widget.user['role'] == UserRoles.admin;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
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
      final products = await ProductRepository.list();
      final movements = await StockRepository.movementHistory();
      final opnameSessions = _isManager
          ? await StockRepository.listOpenOpnameSessions(actorId: _userId)
          : <Map<String, Object?>>[];
      if (!mounted) return;
      setState(() {
        _products = products;
        _movements = movements;
        _opnameSessions = opnameSessions;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Gagal memuat stok: $error')));
    }
  }

  Future<void> _adjustProduct(Product product) async {
    if (!_isManager) return;
    final quantityController = TextEditingController();
    final noteController = TextEditingController();
    String movementType = StockMovementTypes.stockIn;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text('Mutasi ${product.name}'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: movementType,
                    decoration: const InputDecoration(
                      labelText: 'Jenis mutasi',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: StockMovementTypes.stockIn,
                        child: Text('Stok Masuk'),
                      ),
                      DropdownMenuItem(
                        value: StockMovementTypes.stockOut,
                        child: Text('Stok Keluar'),
                      ),
                      DropdownMenuItem(
                        value: StockMovementTypes.adjustment,
                        child: Text('Penyesuaian'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => movementType = value);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: quantityController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: const [
                      QuantityInputFormatter(allowNegative: true),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Jumlah (+ masuk, - keluar)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteController,
                    decoration: const InputDecoration(
                      labelText: 'Catatan',
                      border: OutlineInputBorder(),
                    ),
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
            );
          },
        );
      },
    );
    if (confirmed != true) {
      quantityController.dispose();
      noteController.dispose();
      return;
    }
    final quantity = parseQuantityInput(quantityController.text) ?? 0;
    if (quantity == 0) {
      quantityController.dispose();
      noteController.dispose();
      return;
    }
    var delta = quantity;
    if (movementType == StockMovementTypes.stockOut && delta > 0) {
      delta = -delta;
    }
    try {
      await StockRepository.adjustStock(
        productId: product.id,
        quantityDelta: delta,
        movementType: movementType,
        userId: widget.user['id'] as int,
        note: noteController.text,
      );
      quantityController.dispose();
      noteController.dispose();
      await _load();
    } catch (error) {
      quantityController.dispose();
      noteController.dispose();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _openOpname(int sessionId) async {
    try {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => OpnamePage(sessionId: sessionId, user: widget.user),
        ),
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal membuka opname: $error')));
    }
  }

  Future<void> _createOpname() async {
    try {
      final sessionId = await StockRepository.createOpnameSession(
        mode: 'FULL',
        openedBy: _userId,
      );
      if (!mounted) return;
      await _openOpname(sessionId);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal memulai opname: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Stok & Opname'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Produk'),
            Tab(text: 'Mutasi'),
            Tab(text: 'Opname'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabs,
              children: [
                ListView.builder(
                  itemCount: _products.length,
                  itemBuilder: (_, index) {
                    final product = _products[index];
                    return ListTile(
                      title: Text(product.name),
                      subtitle: Text(product.sku),
                      trailing: Text(
                        '${formatQuantity(product.stockQuantity)} ${product.unit}',
                      ),
                      onTap: _isManager ? () => _adjustProduct(product) : null,
                    );
                  },
                ),
                ListView.builder(
                  itemCount: _movements.length,
                  itemBuilder: (_, index) {
                    final movement = _movements[index];
                    return ListTile(
                      title: Text(movement.productName),
                      subtitle: Text(
                        '${movement.movementType} • ${movement.createdAt}',
                      ),
                      trailing: Text(
                        '${movement.quantityDelta > 0 ? '+' : ''}${formatQuantity(movement.quantityDelta)}\n'
                        'Saldo ${formatQuantity(movement.balanceAfter)}',
                        textAlign: TextAlign.right,
                      ),
                    );
                  },
                ),
                ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_isManager)
                      FilledButton(
                        onPressed: _createOpname,
                        child: const Text('Mulai Full Opname'),
                      ),
                    const SizedBox(height: 12),
                    if (_opnameSessions.isEmpty)
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Tidak ada opname yang perlu dilanjutkan',
                          ),
                        ),
                      )
                    else
                      ..._opnameSessions.map(
                        (session) => Card(
                          child: ListTile(
                            title: Text('Opname #${session['id']}'),
                            subtitle: Text(
                              '${session['status']} • ${session['opened_at']}',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _openOpname(session['id'] as int),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
    );
  }
}

class OpnamePage extends StatefulWidget {
  const OpnamePage({super.key, required this.sessionId, required this.user});

  final int sessionId;
  final Map<String, Object?> user;

  @override
  State<OpnamePage> createState() => _OpnamePageState();
}

class _OpnamePageState extends State<OpnamePage> {
  List<Map<String, Object?>> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final items = await StockRepository.listOpnameItems(
        widget.sessionId,
        actorId: widget.user['id'] as int,
      );
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Gagal memuat opname: $error')));
    }
  }

  Future<void> _countItem(Map<String, Object?> item) async {
    final controller = TextEditingController(
      text: formatQuantity(
        (item['counted_qty'] as num?)?.toDouble() ??
            (item['system_qty'] as num).toDouble(),
      ),
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(item['product_name'] as String),
        content: AppFormField(
          controller: controller,
          label: 'Jumlah fisik',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          quantityAmount: true,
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
    );
    if (confirmed != true) {
      controller.dispose();
      return;
    }
    final counted = parseQuantityInput(controller.text);
    controller.dispose();
    if (counted == null || !counted.isFinite || counted < 0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Jumlah fisik harus angka valid nonnegatif'),
          ),
        );
      }
      return;
    }
    try {
      await StockRepository.countOpnameItem(
        itemId: item['id'] as int,
        countedQty: counted,
        actorId: widget.user['id'] as int,
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _finalize() async {
    try {
      final pending = await StockRepository.finalizeOpname(
        sessionId: widget.sessionId,
        finalizerId: widget.user['id'] as int,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            pending
                ? 'Menunggu persetujuan Owner untuk selisih lebih dari 1 unit'
                : 'Stok opname berhasil diselesaikan',
          ),
        ),
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _approveVariance(Map<String, Object?> item) async {
    try {
      await StockRepository.approveOpnameVariance(
        itemId: item['id'] as int,
        ownerId: widget.user['id'] as int,
      );
      await _load();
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
        title: Text('Opname #${widget.sessionId}'),
        actions: [
          TextButton(
            onPressed: _loading ? null : _finalize,
            child: const Text('Finalisasi'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: _items.length,
              itemBuilder: (_, index) {
                final item = _items[index];
                final variance = item['variance'];
                final needsApproval =
                    variance != null &&
                    (variance as num).abs() > 1 &&
                    item['approved_by'] == null;
                return ListTile(
                  title: Text(item['product_name'] as String),
                  subtitle: Text(
                    'Sistem: ${formatQuantity((item['system_qty'] as num).toDouble())} • '
                    'Fisik: ${item['counted_qty'] == null ? '-' : formatQuantity((item['counted_qty'] as num).toDouble())}',
                  ),
                  trailing:
                      needsApproval && widget.user['role'] == UserRoles.owner
                      ? TextButton(
                          onPressed: () => _approveVariance(item),
                          child: const Text('Setujui selisih'),
                        )
                      : Text(
                          variance == null
                              ? 'Belum dihitung'
                              : 'Selisih $variance'
                                    '${item['approved_by'] == null ? '' : ' • Disetujui'}',
                        ),
                  onTap: _loading ? null : () => _countItem(item),
                );
              },
            ),
    );
  }
}
