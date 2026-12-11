import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../shared/constants/app_constants.dart';
import '../../shared/widgets/currency_format.dart';
import '../repository/product_repository.dart';
import 'product_form_page.dart';
import 'product_categories_page.dart';
import 'product_photo.dart';

class ProductListPage extends StatefulWidget {
  const ProductListPage({super.key, required this.user});

  final Map<String, Object?> user;

  @override
  State<ProductListPage> createState() => _ProductListPageState();
}

class _ProductListPageState extends State<ProductListPage> {
  List<Product> _products = [];
  bool _loading = true;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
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

  bool get _canManage =>
      widget.user['role'] == UserRoles.owner ||
      widget.user['role'] == UserRoles.admin;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Master Produk'),
        actions: [
          if (_canManage)
            IconButton(
              tooltip: 'Kelola kategori',
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ProductCategoriesPage(user: widget.user),
                  ),
                );
                await _load();
              },
              icon: const Icon(Icons.category_outlined),
            ),
        ],
      ),
      floatingActionButton: _canManage
          ? FloatingActionButton(
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        ProductFormPage(userId: widget.user['id'] as int),
                  ),
                );
                await _load();
              },
              child: const Icon(Icons.add),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              decoration: const InputDecoration(
                labelText: 'Cari nama, SKU, barcode, atau QR',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
              onChanged: (value) {
                _search = value;
                _load();
              },
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _products.isEmpty
                ? const Center(child: Text('Belum ada produk'))
                : ListView.separated(
                    padding: const EdgeInsets.only(
                      left: 16,
                      right: 16,
                      bottom: 88,
                    ),
                    itemCount: _products.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final product = _products[index];
                      return Card(
                        child: ListTile(
                          leading: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (product.photoPath != null) ...[
                                ProductPhoto(
                                  photoPath: product.photoPath,
                                  width: 44,
                                  height: 44,
                                ),
                                const SizedBox(width: 4),
                              ],
                              SizedBox(
                                width: 44,
                                height: 44,
                                child: QrImageView(
                                  data: product.internalQrCode,
                                  padding: EdgeInsets.zero,
                                ),
                              ),
                            ],
                          ),
                          title: Text(product.name),
                          subtitle: Text(
                            '${product.sku} • ${formatQuantity(product.stockQuantity)} ${product.unit}\n'
                            '${product.categoryName ?? 'Tanpa kategori'} • '
                            'Jual: ${formatRupiah(product.sellingPrice)}',
                          ),
                          isThreeLine: true,
                          trailing: _canManage
                              ? PopupMenuButton<String>(
                                  onSelected: (value) async {
                                    if (value == 'edit') {
                                      await Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => ProductFormPage(
                                            userId: widget.user['id'] as int,
                                            product: product,
                                          ),
                                        ),
                                      );
                                      await _load();
                                    } else if (value == 'delete') {
                                      final confirmed = await showDialog<bool>(
                                        context: context,
                                        builder: (_) => AlertDialog(
                                          title: const Text(
                                            'Nonaktifkan produk?',
                                          ),
                                          content: Text(
                                            '${product.name} tidak akan tampil lagi di kasir.',
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(context, false),
                                              child: const Text('Batal'),
                                            ),
                                            FilledButton(
                                              onPressed: () =>
                                                  Navigator.pop(context, true),
                                              child: const Text('Nonaktifkan'),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (confirmed == true) {
                                        await ProductRepository.deactivate(
                                          id: product.id,
                                          userId: widget.user['id'] as int,
                                        );
                                        await _load();
                                      }
                                    }
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: 'edit',
                                      child: Text('Edit'),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text('Nonaktifkan'),
                                    ),
                                  ],
                                )
                              : null,
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
