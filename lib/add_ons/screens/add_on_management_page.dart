import 'package:material_ui/material_ui.dart';

import '../../products_qr/repository/product_repository.dart';
import '../../shared/constants/app_constants.dart';
import '../../shared/widgets/app_form_field.dart';
import '../../shared/widgets/currency_format.dart';
import '../repository/add_on_repository.dart';

class AddOnManagementPage extends StatefulWidget {
  const AddOnManagementPage({super.key, required this.user});

  final Map<String, Object?> user;

  @override
  State<AddOnManagementPage> createState() => _AddOnManagementPageState();
}

class _AddOnManagementPageState extends State<AddOnManagementPage> {
  List<AddOn> _addOns = [];
  List<Product> _products = [];
  bool _loading = true;
  String? _error;

  int get _userId => widget.user['id'] as int;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final values = await Future.wait([
        AddOnRepository.listAll(),
        ProductRepository.list(),
      ]);
      if (!mounted) return;
      setState(() {
        _addOns = values[0] as List<AddOn>;
        _products = values[1] as List<Product>;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Gagal memuat Add-On: $error';
      });
    }
  }

  Future<void> _editAddOn([AddOn? addOn]) async {
    final nameController = TextEditingController(text: addOn?.name ?? '');
    final priceController = TextEditingController(
      text: formatCurrencyInput(addOn?.price ?? 0),
    );
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (dialogContext) {
        var productValue = addOn?.productId?.toString() ?? 'global';
        final existingProductId = addOn?.productId;
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text(addOn == null ? 'Tambah Add-On' : 'Ubah Add-On'),
            content: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppFormField(
                    controller: nameController,
                    label: 'Nama Add-On',
                    requiredField: true,
                    validator: (value) =>
                        value != null && value.trim().length > 80
                        ? 'Maksimal 80 karakter'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  AppFormField(
                    controller: priceController,
                    label: 'Harga tambahan',
                    keyboardType: TextInputType.number,
                    currencyAmount: true,
                    requiredField: true,
                    validator: (value) {
                      final price = parseCurrencyInput(value);
                      return price == null || price < 0
                          ? 'Harga harus berupa angka nonnegatif'
                          : null;
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: productValue,
                    decoration: const InputDecoration(
                      labelText: 'Keterkaitan produk',
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: 'global',
                        child: Text('Global (semua produk)'),
                      ),
                      if (existingProductId != null &&
                          !_products.any(
                            (product) => product.id == existingProductId,
                          ))
                        DropdownMenuItem(
                          value: existingProductId.toString(),
                          child: Text(
                            '${addOn?.productName ?? 'Produk'} (nonaktif)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      for (final product in _products)
                        DropdownMenuItem(
                          value: product.id.toString(),
                          child: Text(
                            product.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => productValue = value);
                      }
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: () {
                  if (!(formKey.currentState?.validate() ?? false)) return;
                  Navigator.pop(dialogContext, {
                    'name': nameController.text.trim(),
                    'price': parseCurrencyInput(priceController.text)!,
                    'product_id': productValue == 'global'
                        ? null
                        : int.parse(productValue),
                  });
                },
                child: const Text('Simpan'),
              ),
            ],
          ),
        );
      },
    );
    nameController.dispose();
    priceController.dispose();
    if (result == null) return;
    try {
      final productId = result['product_id'] as int?;
      if (addOn == null) {
        await AddOnRepository.create(
          userId: _userId,
          name: result['name'] as String,
          price: result['price'] as int,
          productId: productId,
        );
      } else {
        await AddOnRepository.update(
          userId: _userId,
          id: addOn.id,
          name: result['name'] as String,
          price: result['price'] as int,
          productId: productId,
        );
      }
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal menyimpan Add-On: $error')));
    }
  }

  Future<void> _setActive(AddOn addOn, bool active) async {
    try {
      await AddOnRepository.setActive(
        userId: _userId,
        id: addOn.id,
        active: active,
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengubah status Add-On: $error')),
      );
    }
  }

  bool get _canManage {
    final role = widget.user['role'];
    return role == UserRoles.owner || role == UserRoles.admin;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kelola Add-On')),
      floatingActionButton: _canManage
          ? FloatingActionButton(
              onPressed: () => _editAddOn(),
              child: const Icon(Icons.add),
            )
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(child: Text(_error!))
          : _addOns.isEmpty
          ? const Center(child: Text('Belum ada Add-On'))
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _addOns.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final addOn = _addOns[index];
                final scope = addOn.productId == null
                    ? 'Global'
                    : addOn.productName ?? 'Produk';
                return Card(
                  child: ListTile(
                    title: Text(addOn.name),
                    subtitle: Text(
                      '$scope • ${formatRupiah(addOn.price)} • '
                      '${addOn.active ? 'Aktif' : 'Nonaktif'}',
                    ),
                    trailing: _canManage
                        ? PopupMenuButton<String>(
                            onSelected: (action) {
                              if (action == 'edit') {
                                _editAddOn(addOn);
                              } else {
                                _setActive(addOn, !addOn.active);
                              }
                            },
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: 'edit',
                                child: Text('Ubah nama/harga'),
                              ),
                              PopupMenuItem(
                                value: 'toggle',
                                child: Text(
                                  addOn.active ? 'Nonaktifkan' : 'Aktifkan',
                                ),
                              ),
                            ],
                          )
                        : null,
                  ),
                );
              },
            ),
    );
  }
}
