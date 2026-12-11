import 'package:material_ui/material_ui.dart';

import '../../products_qr/repository/product_repository.dart';
import '../repository/checkout_repository.dart';

class PosPage extends StatefulWidget {
  const PosPage({super.key, required this.user});

  final Map<String, Object?> user;

  @override
  State<PosPage> createState() => _PosPageState();
}

class _PosPageState extends State<PosPage> {
  final List<CartItem> _cart = [];
  List<Product> _products = [];
  bool _loading = true;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    setState(() => _loading = true);
    try {
      final products = await ProductRepository.list(query: _search);
      if (!mounted) return;
      setState(() {
        _products = products;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Gagal memuat produk: $error')));
    }
  }

  int get _subtotal =>
      _cart.fold(0, (subtotal, item) => subtotal + item.lineTotal);

  void _addProduct(Product product) {
    if (product.stockQuantity <= 0) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Stok produk habis')));
      return;
    }
    final existingIndex = _cart.indexWhere(
      (item) => item.product.id == product.id,
    );
    if (existingIndex >= 0) {
      final existing = _cart[existingIndex];
      if (existing.quantity + 1 > product.stockQuantity) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Jumlah melebihi stok tersedia')),
        );
        return;
      }
      setState(() {
        _cart[existingIndex] = CartItem(
          product: existing.product,
          quantity: existing.quantity + 1,
          unitPrice: existing.unitPrice,
        );
      });
      return;
    }
    setState(() {
      _cart.add(
        CartItem(
          product: product,
          quantity: 1,
          unitPrice: product.sellingPrice,
        ),
      );
    });
  }

  void _removeItem(CartItem item) {
    setState(() => _cart.remove(item));
  }

  Future<void> _checkout() async {
    if (_cart.isEmpty) return;
    final paymentController = TextEditingController(text: _subtotal.toString());
    final discountController = TextEditingController(text: '0');
    String paymentMethod = 'TUNAI';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final discount = int.tryParse(discountController.text.trim()) ?? 0;
            final total = (_subtotal - discount).clamp(0, 999999999);
            return AlertDialog(
              title: const Text('Pembayaran'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Subtotal: Rp $_subtotal'),
                    const SizedBox(height: 8),
                    TextField(
                      controller: discountController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Diskon',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: paymentController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Jumlah dibayar',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: paymentMethod,
                      decoration: const InputDecoration(
                        labelText: 'Metode pembayaran',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'TUNAI', child: Text('Tunai')),
                        DropdownMenuItem(value: 'QRIS', child: Text('QRIS')),
                        DropdownMenuItem(
                          value: 'TRANSFER',
                          child: Text('Transfer'),
                        ),
                        DropdownMenuItem(value: 'EDC', child: Text('EDC')),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => paymentMethod = value);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Total: Rp $total',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Bayar'),
                ),
              ],
            );
          },
        );
      },
    );
    if (confirmed != true) {
      paymentController.dispose();
      discountController.dispose();
      return;
    }

    final discount = int.tryParse(discountController.text.trim()) ?? 0;
    final total = (_subtotal - discount).clamp(0, 999999999);
    final amountPaid = int.tryParse(paymentController.text.trim()) ?? 0;
    paymentController.dispose();
    discountController.dispose();
    try {
      final result = await CheckoutRepository.checkout(
        items: _cart,
        subtotal: _subtotal,
        discount: discount,
        total: total,
        amountPaid: amountPaid,
        paymentMethod: paymentMethod,
        userId: widget.user['id'] as int,
      );
      if (!mounted) return;
      setState(() => _cart.clear());
      await _loadProducts();
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Transaksi berhasil'),
          content: Text(
            'ID: ${result.clientTxId}\n'
            'Total: Rp ${result.total}\n'
            'Kembalian: Rp ${result.changeAmount}',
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
      appBar: AppBar(title: const Text('Kasir')),
      body: Row(
        children: [
          Expanded(
            flex: 3,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    decoration: const InputDecoration(
                      labelText: 'Cari produk',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) {
                      _search = value;
                      _loadProducts();
                    },
                  ),
                ),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : GridView.builder(
                          padding: const EdgeInsets.all(12),
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 180,
                                mainAxisExtent: 110,
                                crossAxisSpacing: 8,
                                mainAxisSpacing: 8,
                              ),
                          itemCount: _products.length,
                          itemBuilder: (_, index) {
                            final product = _products[index];
                            return Card(
                              child: InkWell(
                                onTap: () => _addProduct(product),
                                child: Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        product.name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text('Rp ${product.sellingPrice}'),
                                      Text(
                                        'Stok ${product.stockQuantity}',
                                        style: TextStyle(
                                          color:
                                              product.stockQuantity <=
                                                  product.minimumStock
                                              ? Colors.red
                                              : null,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            flex: 2,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'Keranjang',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                Expanded(
                  child: _cart.isEmpty
                      ? const Center(child: Text('Belum ada item'))
                      : ListView.builder(
                          itemCount: _cart.length,
                          itemBuilder: (_, index) {
                            final item = _cart[index];
                            return ListTile(
                              title: Text(item.product.name),
                              subtitle: Text(
                                '${item.quantity} x Rp ${item.unitPrice}',
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('Rp ${item.lineTotal}'),
                                  IconButton(
                                    onPressed: () => _removeItem(item),
                                    icon: const Icon(Icons.delete_outline),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                Container(
                  padding: const EdgeInsets.all(12),
                  width: double.infinity,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Total: Rp $_subtotal',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: _cart.isEmpty ? null : _checkout,
                        child: const Text('Bayar'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
