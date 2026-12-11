import 'package:material_ui/material_ui.dart';

import '../../products_qr/repository/product_repository.dart';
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
  bool _loading = true;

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
      if (!mounted) return;
      setState(() {
        _products = products;
        _movements = movements;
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
    final quantityController = TextEditingController();
    final noteController = TextEditingController();
    String movementType = 'STOCK_IN';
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
                        value: 'STOCK_IN',
                        child: Text('Stok Masuk'),
                      ),
                      DropdownMenuItem(
                        value: 'STOCK_OUT',
                        child: Text('Stok Keluar'),
                      ),
                      DropdownMenuItem(
                        value: 'ADJUSTMENT',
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
    final quantity = double.tryParse(quantityController.text.trim()) ?? 0;
    if (quantity == 0) {
      quantityController.dispose();
      noteController.dispose();
      return;
    }
    var delta = quantity;
    if (movementType == 'STOCK_OUT' && delta > 0) delta = -delta;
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

  Future<void> _createOpname() async {
    final sessionId = await StockRepository.createOpnameSession(
      mode: 'FULL',
      openedBy: widget.user['id'] as int,
    );
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OpnamePage(sessionId: sessionId, user: widget.user),
      ),
    );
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
                        '${product.stockQuantity} ${product.unit}',
                      ),
                      onTap: () => _adjustProduct(product),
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
                        '${movement.quantityDelta > 0 ? '+' : ''}${movement.quantityDelta}\nSaldo ${movement.balanceAfter}',
                        textAlign: TextAlign.right,
                      ),
                    );
                  },
                ),
                Center(
                  child: FilledButton(
                    onPressed: _createOpname,
                    child: const Text('Mulai Full Opname'),
                  ),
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
    final items = await StockRepository.listOpnameItems(widget.sessionId);
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  Future<void> _countItem(Map<String, Object?> item) async {
    final controller = TextEditingController(
      text: item['counted_qty']?.toString() ?? item['system_qty'].toString(),
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(item['product_name'] as String),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Jumlah fisik',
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
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      controller.dispose();
      return;
    }
    final counted = double.tryParse(controller.text.trim());
    controller.dispose();
    if (counted == null) return;
    await StockRepository.countOpnameItem(
      itemId: item['id'] as int,
      countedQty: counted,
    );
    await _load();
  }

  Future<void> _finalize() async {
    final role = widget.user['role'] as String;
    final pending = await StockRepository.finalizeOpname(
      sessionId: widget.sessionId,
      tolerance: role == 'OWNER' ? 1000000 : 1,
      finalizerId: widget.user['id'] as int,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          pending
              ? 'Finalisasi tertunda: selisih diluar toleransi'
              : 'Stok opname berhasil diselesaikan',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Opname #${widget.sessionId}'),
        actions: [
          TextButton(onPressed: _finalize, child: const Text('Finalisasi')),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: _items.length,
              itemBuilder: (_, index) {
                final item = _items[index];
                final variance = item['variance'];
                return ListTile(
                  title: Text(item['product_name'] as String),
                  subtitle: Text(
                    'Sistem: ${item['system_qty']} • Fisik: ${item['counted_qty'] ?? '-'}',
                  ),
                  trailing: Text(
                    variance == null ? 'Belum dihitung' : 'Selisih $variance',
                  ),
                  onTap: () => _countItem(item),
                );
              },
            ),
    );
  }
}
