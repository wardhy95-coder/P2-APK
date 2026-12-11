import 'package:material_ui/material_ui.dart';

import '../../add_ons/repository/add_on_repository.dart';
import '../../products_qr/repository/product_repository.dart';
import '../../products_qr/screens/product_photo.dart';
import '../../products_qr/widgets/category_name_dialog.dart';
import '../../shared/constants/app_constants.dart';
import '../../shared/printer/printer_settings_page.dart';
import '../../shared/printer/receipt_printer_service.dart';
import '../../shared/widgets/app_form_field.dart';
import '../../shared/widgets/code_scanner_page.dart';
import '../../shared/widgets/currency_format.dart';
import '../repository/checkout_repository.dart';
import '../repository/order_queue_repository.dart';

class PosPage extends StatefulWidget {
  const PosPage({super.key, required this.user});

  final Map<String, Object?> user;

  @override
  State<PosPage> createState() => _PosPageState();
}

class _PosPageState extends State<PosPage> {
  final List<CartItem> _cart = [];
  List<Product> _products = [];
  List<ProductCategory> _categories = [];
  List<QueuedOrderSummary> _queuedOrders = [];
  int? _activeOrderId;
  String _activeOrderLabel = 'Pesanan baru';
  Future<void> _cartPersistence = Future<void>.value();
  bool _loading = true;
  bool _savingOrder = false;
  bool _checkoutInProgress = false;
  bool _cartPersistenceFailed = false;
  String _search = '';
  int? _selectedCategoryId;
  int _productsLoadGeneration = 0;

  @override
  void initState() {
    super.initState();
    ProductRepository.categoriesRevision.addListener(_onCategoriesChanged);
    _loadProducts();
    _loadQueue();
  }

  @override
  void dispose() {
    ProductRepository.categoriesRevision.removeListener(_onCategoriesChanged);
    super.dispose();
  }

  void _onCategoriesChanged() {
    _loadProducts();
  }

  bool get _canManageCategories {
    final role = widget.user['role'];
    return role == UserRoles.owner || role == UserRoles.admin;
  }

  Future<void> _createCategory() async {
    final name = await showCategoryNameDialog(context);
    if (name == null) return;
    try {
      await ProductRepository.createCategory(
        userId: widget.user['id'] as int,
        name: name,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan kategori: $error')),
      );
    }
  }

  Future<void> _loadQueue() async {
    try {
      final orders = await OrderQueueRepository.listHeldOrders();
      if (!mounted) return;
      setState(() => _queuedOrders = orders);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memuat antrian pelanggan: $error')),
      );
    }
  }

  Future<void> _persistActiveOrder() async {
    final orderId = _activeOrderId;
    if (orderId == null) return;
    final items = List<CartItem>.unmodifiable(_cart);
    final label = _activeOrderLabel;
    final previous = _cartPersistenceFailed
        ? Future<void>.value()
        : _cartPersistence;
    final save = previous.then((_) async {
      await OrderQueueRepository.updateHeldOrder(
        orderId: orderId,
        customerLabel: label,
        items: items,
      );
    });
    _cartPersistence = save;
    try {
      await save;
      _cartPersistenceFailed = false;
      await _loadQueue();
    } catch (error) {
      _cartPersistenceFailed = true;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan perubahan pesanan: $error')),
      );
    }
  }

  Future<void> _ensureActiveOrderPersisted() async {
    final orderId = _activeOrderId;
    if (orderId == null) {
      await _cartPersistence;
      return;
    }
    if (!_cartPersistenceFailed) {
      await _cartPersistence;
      return;
    }
    await OrderQueueRepository.updateHeldOrder(
      orderId: orderId,
      customerLabel: _activeOrderLabel,
      items: List<CartItem>.unmodifiable(_cart),
    );
    _cartPersistence = Future<void>.value();
    _cartPersistenceFailed = false;
    await _loadQueue();
  }

  Future<void> _loadProducts() async {
    final generation = ++_productsLoadGeneration;
    setState(() => _loading = true);
    try {
      final categories = await ProductRepository.listCategories();
      if (!mounted || generation != _productsLoadGeneration) return;
      var selectedCategoryId = _selectedCategoryId;
      if (selectedCategoryId != null &&
          !categories.any((category) => category.id == selectedCategoryId)) {
        selectedCategoryId = null;
      }
      final products = await ProductRepository.list(
        query: _search,
        categoryId: selectedCategoryId,
      );
      if (!mounted) return;
      if (generation != _productsLoadGeneration) return;
      setState(() {
        _categories = categories;
        _selectedCategoryId = selectedCategoryId;
        _products = products;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _productsLoadGeneration) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Gagal memuat produk: $error')));
    }
  }

  int get _subtotal =>
      _cart.fold(0, (subtotal, item) => subtotal + item.lineTotal);

  int get _maximumDiscount => CheckoutRepository.maximumAllowedDiscount(_cart);

  String _formatQuantity(double quantity) {
    return quantity == quantity.roundToDouble()
        ? quantity.toStringAsFixed(0)
        : quantity.toString();
  }

  Future<void> _addProduct(Product product) async {
    if (_checkoutInProgress) return;
    if (product.stockQuantity <= 0) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Stok produk habis')));
      return;
    }
    List<CartAddOn> selectedAddOns = const [];
    try {
      final availableAddOns = await AddOnRepository.listAvailableForProduct(
        product.id,
      );
      if (!mounted) return;
      if (availableAddOns.isNotEmpty) {
        final selection = await _chooseAddOns(availableAddOns);
        if (selection == null || !mounted) return;
        selectedAddOns = selection;
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memuat pilihan Add-On: $error')),
      );
      return;
    }
    final existingIndex = _cart.indexWhere(
      (item) =>
          item.product.id == product.id &&
          _sameAddOns(item.addOns, selectedAddOns),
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
          addOns: existing.addOns,
        );
      });
      await _persistActiveOrder();
      return;
    }
    setState(() {
      _cart.add(
        CartItem(
          product: product,
          quantity: 1,
          unitPrice: product.sellingPrice,
          addOns: selectedAddOns,
        ),
      );
    });
    await _persistActiveOrder();
  }

  Future<List<CartAddOn>?> _chooseAddOns(List<AddOn> options) {
    final selected = <int, int>{};
    return showDialog<List<CartAddOn>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Pilih Add-On'),
          content: SizedBox(
            width: 420,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 450),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final addOn in options) ...[
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: selected.containsKey(addOn.id),
                      title: Text(addOn.name),
                      subtitle: Text(formatRupiah(addOn.price)),
                      onChanged: (checked) {
                        setDialogState(() {
                          if (checked == true) {
                            selected[addOn.id] = 1;
                          } else {
                            selected.remove(addOn.id);
                          }
                        });
                      },
                    ),
                    if (selected.containsKey(addOn.id))
                      Padding(
                        padding: const EdgeInsets.only(left: 16, bottom: 8),
                        child: Row(
                          children: [
                            const Text('Jumlah per item'),
                            const Spacer(),
                            IconButton(
                              tooltip: 'Kurangi jumlah Add-On',
                              onPressed: selected[addOn.id]! <= 1
                                  ? null
                                  : () => setDialogState(
                                      () => selected[addOn.id] =
                                          selected[addOn.id]! - 1,
                                    ),
                              icon: const Icon(Icons.remove),
                            ),
                            Text('${selected[addOn.id]}'),
                            IconButton(
                              tooltip: 'Tambah jumlah Add-On',
                              onPressed: () => setDialogState(
                                () => selected[addOn.id] =
                                    selected[addOn.id]! + 1,
                              ),
                              icon: const Icon(Icons.add),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, [
                for (final addOn in options)
                  if (selected.containsKey(addOn.id))
                    CartAddOn(
                      addOnId: addOn.id,
                      name: addOn.name,
                      unitPrice: addOn.price,
                      quantity: selected[addOn.id]!,
                    ),
              ]),
              child: const Text('Tambahkan'),
            ),
          ],
        ),
      ),
    );
  }

  bool _sameAddOns(List<CartAddOn> left, List<CartAddOn> right) {
    if (left.length != right.length) return false;
    final leftSorted = [...left]
      ..sort((first, second) => first.addOnId.compareTo(second.addOnId));
    final rightSorted = [...right]
      ..sort((first, second) => first.addOnId.compareTo(second.addOnId));
    for (var index = 0; index < leftSorted.length; index++) {
      final first = leftSorted[index];
      final second = rightSorted[index];
      if (first.addOnId != second.addOnId ||
          first.name != second.name ||
          first.unitPrice != second.unitPrice ||
          first.quantity != second.quantity) {
        return false;
      }
    }
    return true;
  }

  Future<void> _removeItem(CartItem item) async {
    if (_checkoutInProgress) return;
    setState(() {
      _cart.remove(item);
    });
    await _persistActiveOrder();
  }

  Future<void> _changeQuantity(CartItem item, int delta) async {
    if (_checkoutInProgress) return;
    final index = _cart.indexOf(item);
    if (index < 0) return;
    final nextQuantity = item.quantity + delta;
    if (nextQuantity <= 0) {
      await _removeItem(item);
      return;
    }
    if (nextQuantity > item.product.stockQuantity) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Jumlah melebihi stok tersedia')),
      );
      return;
    }
    setState(() {
      _cart[index] = CartItem(
        product: item.product,
        quantity: nextQuantity,
        unitPrice: item.unitPrice,
        addOns: item.addOns,
      );
    });
    await _persistActiveOrder();
  }

  Future<bool> _saveCurrentOrder() async {
    if (_cart.isEmpty || _checkoutInProgress) return false;
    final labelController = TextEditingController(
      text: _activeOrderId == null ? '' : _activeOrderLabel,
    );
    final formKey = GlobalKey<FormState>();
    final customerLabel = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Simpan belanja'),
        content: Form(
          key: formKey,
          child: AppFormField(
            controller: labelController,
            label: 'Pelanggan / nomor meja',
            hintText: 'Contoh: Meja 4 atau Budi',
            textInputAction: TextInputAction.done,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, labelController.text.trim()),
            child: const Text('Simpan ke antrian'),
          ),
        ],
      ),
    );
    labelController.dispose();
    if (customerLabel == null) return false;

    setState(() => _savingOrder = true);
    try {
      await _ensureActiveOrderPersisted();
      final items = List<CartItem>.unmodifiable(_cart);
      if (_activeOrderId == null) {
        await OrderQueueRepository.createHeldOrder(
          customerLabel: customerLabel,
          items: items,
          userId: widget.user['id'] as int,
        );
      } else {
        await OrderQueueRepository.updateHeldOrder(
          orderId: _activeOrderId!,
          customerLabel: customerLabel,
          items: items,
        );
      }
      if (!mounted) return false;
      setState(() {
        _cart.clear();
        _activeOrderId = null;
        _activeOrderLabel = 'Pesanan baru';
        _savingOrder = false;
      });
      await _loadQueue();
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Belanja disimpan di antrian pelanggan')),
      );
      return true;
    } catch (error) {
      if (!mounted) return false;
      setState(() => _savingOrder = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan belanja: $error')),
      );
      return false;
    }
  }

  Future<void> _openOrderQueue() async {
    if (_cart.isNotEmpty && _activeOrderId == null) {
      final saved = await _saveCurrentOrder();
      if (!saved || !mounted) return;
    }
    try {
      await _ensureActiveOrderPersisted();
      final orders = await OrderQueueRepository.listHeldOrders();
      if (!mounted) return;
      setState(() => _queuedOrders = orders);
      final orderId = await showModalBottomSheet<int>(
        context: context,
        isScrollControlled: true,
        constraints: const BoxConstraints(maxWidth: 640),
        builder: (sheetContext) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(sheetContext).height * 0.75,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Antrian pelanggan',
                          style: Theme.of(sheetContext).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Tutup antrian',
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: orders.isEmpty
                      ? const Center(child: Text('Belum ada belanja tersimpan'))
                      : ListView.separated(
                          itemCount: orders.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, index) {
                            final order = orders[index];
                            final isActive = order.id == _activeOrderId;
                            return ListTile(
                              leading: CircleAvatar(child: Text('${order.id}')),
                              title: Text(
                                order.customerLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${order.itemCount} jenis • '
                                '${_formatQuantity(order.quantityCount)} item • '
                                '${formatRupiah(order.subtotal)}'
                                '${isActive ? ' • sedang dibuka' : ''}',
                              ),
                              trailing: IconButton(
                                tooltip: 'Batalkan pesanan',
                                onPressed: () => _confirmDeleteQueuedOrder(
                                  order,
                                  sheetContext,
                                ),
                                icon: const Icon(Icons.delete_outline),
                              ),
                              onTap: () =>
                                  Navigator.pop(sheetContext, order.id),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      );
      if (orderId == null || !mounted) return;
      await _activateQueuedOrder(orderId);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal membuka antrian: $error')));
    }
  }

  Future<void> _activateQueuedOrder(int orderId) async {
    if (orderId == _activeOrderId) return;
    try {
      final order = await OrderQueueRepository.loadOrder(orderId);
      if (!mounted) return;
      setState(() {
        _activeOrderId = order.id;
        _activeOrderLabel = order.customerLabel;
        _cart
          ..clear()
          ..addAll(order.items);
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membuka belanja tersimpan: $error')),
      );
    }
  }

  Future<void> _confirmDeleteQueuedOrder(
    QueuedOrderSummary order,
    BuildContext sheetContext,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Batalkan pesanan?'),
        content: Text(
          'Belanja ${order.customerLabel} akan dihapus dari antrian.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Kembali'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Batalkan pesanan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await OrderQueueRepository.deleteHeldOrder(order.id);
      if (!mounted) return;
      if (_activeOrderId == order.id) {
        setState(() {
          _activeOrderId = null;
          _activeOrderLabel = 'Pesanan baru';
          _cart.clear();
        });
      }
      if (sheetContext.mounted) Navigator.pop(sheetContext);
      await _loadQueue();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membatalkan pesanan: $error')),
      );
    }
  }

  Future<void> _scanProduct() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const CodeScannerPage(title: 'Pindai Produk'),
      ),
    );
    if (code == null || !mounted) return;
    try {
      final product = await ProductRepository.findByCode(code);
      if (!mounted) return;
      if (product == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Produk dengan kode "$code" tidak ditemukan')),
        );
        return;
      }
      await _addProduct(product);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mencari produk hasil scan: $error')),
      );
    }
  }

  Future<void> _printReceipt({
    required CheckoutResult result,
    required List<CartItem> items,
    required int subtotal,
    required int discount,
    required int total,
    required int amountPaid,
    required String paymentMethod,
  }) async {
    try {
      var connected = await ReceiptPrinterService.isConnected;
      if (!mounted) return;
      if (!connected) {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => const PrinterSettingsPage()),
        );
        if (!mounted) return;
        connected = await ReceiptPrinterService.isConnected;
      }
      if (!mounted) return;
      if (!connected) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Printer belum terhubung')),
        );
        return;
      }

      await ReceiptPrinterService.printReceipt(
        result: result,
        items: items,
        subtotal: subtotal,
        discount: discount,
        total: total,
        amountPaid: amountPaid,
        paymentMethod: paymentMethod,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Struk berhasil dicetak')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal mencetak struk: $error')));
    }
  }

  Future<void> _checkout() async {
    if (_cart.isEmpty || _checkoutInProgress) return;
    setState(() => _checkoutInProgress = true);
    final paymentController = TextEditingController(
      text: formatCurrencyInput(_subtotal),
    );
    final discountController = TextEditingController(text: '0');
    final paymentFormKey = GlobalKey<FormState>();
    String paymentMethod = PaymentMethods.cash;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final discount = parseCurrencyInput(discountController.text) ?? 0;
            final total = _subtotal - discount;
            final enteredAmount = parseCurrencyInput(paymentController.text);
            final amountPaid = enteredAmount ?? 0;
            final changeAmount = amountPaid - total;
            final enteredDiscount = parseCurrencyInput(discountController.text);
            final paymentValid =
                enteredDiscount != null &&
                discount >= 0 &&
                discount <= _maximumDiscount &&
                enteredAmount != null &&
                amountPaid >= total;
            return AlertDialog(
              title: const Text('Pembayaran'),
              content: SingleChildScrollView(
                child: Form(
                  key: paymentFormKey,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Subtotal: ${formatRupiah(_subtotal)}'),
                      const SizedBox(height: 8),
                      AppFormField(
                        controller: discountController,
                        label: 'Diskon',
                        keyboardType: TextInputType.number,
                        currencyAmount: true,
                        requiredField: true,
                        validator: (value) {
                          final discount = parseCurrencyInput(value);
                          if (discount == null) {
                            return 'Masukkan diskon dalam angka';
                          }
                          if (discount < 0 || discount > _maximumDiscount) {
                            return 'Diskon maksimal ${formatRupiah(_maximumDiscount)} '
                                'agar harga minimum tetap terpenuhi';
                          }
                          return null;
                        },
                        onChanged: (_) => setDialogState(() {}),
                      ),
                      const SizedBox(height: 8),
                      AppFormField(
                        controller: paymentController,
                        label: 'Jumlah dibayar',
                        keyboardType: TextInputType.number,
                        currencyAmount: true,
                        requiredField: true,
                        validator: (value) {
                          final paid = parseCurrencyInput(value);
                          if (paid == null) {
                            return 'Masukkan jumlah pembayaran dalam angka';
                          }
                          if (paid < total) return 'Jumlah dibayar belum cukup';
                          return null;
                        },
                        onChanged: (_) => setDialogState(() {}),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: paymentMethod,
                        decoration: const InputDecoration(
                          labelText: 'Metode pembayaran',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: PaymentMethods.cash,
                            child: Text('Tunai'),
                          ),
                          DropdownMenuItem(
                            value: PaymentMethods.qris,
                            child: Text('QRIS'),
                          ),
                          DropdownMenuItem(
                            value: PaymentMethods.transfer,
                            child: Text('Transfer'),
                          ),
                          DropdownMenuItem(
                            value: PaymentMethods.edc,
                            child: Text('EDC'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() => paymentMethod = value);
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Total: ${formatRupiah(total)}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        changeAmount >= 0
                            ? 'Kembalian: ${formatRupiah(changeAmount)}'
                            : 'Kurang bayar: ${formatRupiah(changeAmount.abs())}',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: changeAmount >= 0
                              ? Colors.green.shade700
                              : Colors.red.shade700,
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
                  onPressed: paymentValid
                      ? () {
                          if (paymentFormKey.currentState?.validate() ??
                              false) {
                            Navigator.pop(dialogContext, true);
                          }
                        }
                      : null,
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
      if (mounted) setState(() => _checkoutInProgress = false);
      return;
    }

    final discount = parseCurrencyInput(discountController.text) ?? 0;
    final total = _subtotal - discount;
    final amountPaid = parseCurrencyInput(paymentController.text) ?? 0;
    final subtotal = _subtotal;
    final receiptItems = List<CartItem>.unmodifiable(_cart);
    final heldOrderId = _activeOrderId;
    paymentController.dispose();
    discountController.dispose();
    try {
      final userId = widget.user['id'] as int;
      final clientTxId = await CheckoutRepository.getOrCreateClientTxId(
        userId: userId,
        items: receiptItems,
        subtotal: subtotal,
        discount: discount,
        total: total,
        amountPaid: amountPaid,
        paymentMethod: paymentMethod,
      );
      await _ensureActiveOrderPersisted();
      final result = await CheckoutRepository.checkout(
        items: receiptItems,
        clientTxId: clientTxId,
        subtotal: subtotal,
        discount: discount,
        total: total,
        amountPaid: amountPaid,
        paymentMethod: paymentMethod,
        userId: userId,
        heldOrderId: heldOrderId,
      );
      if (!mounted) return;
      setState(() {
        _cart.clear();
        _activeOrderId = null;
        _activeOrderLabel = 'Pesanan baru';
        _checkoutInProgress = false;
      });
      await _loadProducts();
      await _loadQueue();
      if (!mounted) return;
      final printerConnected = await ReceiptPrinterService.isConnected;
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Transaksi berhasil'),
          content: Text(
            'ID: ${result.clientTxId}\n'
            'Total: ${formatRupiah(result.total)}\n'
            'Kembalian: ${formatRupiah(result.changeAmount)}\n\n'
            '${receiptItems.map((item) {
              final addOns = item.addOns.isEmpty ? '' : ' (${item.addOns.map((addOn) => addOn.name).join(', ')})';
              return '${item.product.name}$addOns x ${item.quantity}';
            }).join('\n')}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Tutup'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(context);
                _printReceipt(
                  result: result,
                  items: receiptItems,
                  subtotal: subtotal,
                  discount: discount,
                  total: total,
                  amountPaid: amountPaid,
                  paymentMethod: paymentMethod,
                );
              },
              child: Text(
                printerConnected ? 'Cetak struk' : 'Atur printer & cetak',
              ),
            ),
          ],
        ),
      );
      try {
        await CheckoutRepository.clearPendingClientTxId(
          userId: userId,
          clientTxId: clientTxId,
        );
      } catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Transaksi berhasil, tetapi penanda retry belum dibersihkan: $error',
            ),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _checkoutInProgress = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Widget _buildProductSection() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            decoration: const InputDecoration(
              labelText: 'Cari produk',
              hintText: 'Nama, SKU, atau kode',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onChanged: (value) {
              _search = value;
              _loadProducts();
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'By Category',
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: const Text('Semua'),
                        selected: _selectedCategoryId == null,
                        onSelected: (_) {
                          if (_selectedCategoryId == null) return;
                          setState(() => _selectedCategoryId = null);
                          _loadProducts();
                        },
                      ),
                    ),
                    for (final category in _categories)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(category.name),
                          selected: _selectedCategoryId == category.id,
                          onSelected: (_) {
                            if (_selectedCategoryId == category.id) return;
                            setState(() => _selectedCategoryId = category.id);
                            _loadProducts();
                          },
                        ),
                      ),
                    if (_canManageCategories)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ActionChip(
                          avatar: const Icon(Icons.add, size: 18),
                          label: const Text('Tambah kategori'),
                          onPressed: _createCategory,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _products.isEmpty
              ? const Center(
                  child: Text(
                    'Produk tidak ditemukan',
                    style: TextStyle(fontSize: 16),
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 180,
                    mainAxisExtent: 148,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: _products.length,
                  itemBuilder: (_, index) {
                    final product = _products[index];
                    final isLowStock =
                        product.stockQuantity <= product.minimumStock;
                    final isOutOfStock = product.stockQuantity <= 0;
                    return Card(
                      clipBehavior: Clip.antiAlias,
                      color: isOutOfStock
                          ? Theme.of(context).colorScheme.surfaceContainerLow
                          : null,
                      child: InkWell(
                        onTap: isOutOfStock ? null : () => _addProduct(product),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  ProductPhoto(
                                    photoPath: product.photoPath,
                                    width: 44,
                                    height: 44,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      product.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        height: 1.2,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const Spacer(),
                              Text(
                                formatRupiah(product.sellingPrice),
                                style: TextStyle(
                                  fontSize: 16,
                                  height: 1.1,
                                  fontWeight: FontWeight.w800,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isOutOfStock
                                    ? 'Stok habis'
                                    : 'Stok ${_formatQuantity(product.stockQuantity)} ${product.unit}',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: isOutOfStock || isLowStock
                                      ? Colors.red.shade700
                                      : Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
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
    );
  }

  Widget _buildCartSection() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _activeOrderLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      _formatQuantity(
                        _cart.fold<double>(
                          0,
                          (total, item) => total + item.quantity,
                        ),
                      ),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const Text('item'),
            ],
          ),
        ),
        Expanded(
          child: _cart.isEmpty
              ? const Center(
                  child: Text('Belum ada item', style: TextStyle(fontSize: 15)),
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  itemCount: _cart.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, index) {
                    final item = _cart[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.product.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    height: 1.2,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${_formatQuantity(item.quantity)} x ${formatRupiah(item.unitPrice)}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                for (final addOn in item.addOns)
                                  Text(
                                    '+ ${addOn.name} x ${addOn.quantity} • '
                                    '${formatRupiah((addOn.lineTotal * item.quantity).round())}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                Text(
                                  formatRupiah(item.lineTotal),
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          SizedBox(
                            width: 144,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                IconButton(
                                  tooltip: 'Kurangi jumlah',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: _checkoutInProgress
                                      ? null
                                      : () => _changeQuantity(item, -1),
                                  icon: const Icon(Icons.remove),
                                ),
                                SizedBox(
                                  width: 34,
                                  child: Text(
                                    item.quantity.toStringAsFixed(
                                      item.quantity ==
                                              item.quantity.roundToDouble()
                                          ? 0
                                          : 1,
                                    ),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Tambah jumlah',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: _checkoutInProgress
                                      ? null
                                      : () => _changeQuantity(item, 1),
                                  icon: const Icon(Icons.add),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          width: double.infinity,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            border: Border(
              top: BorderSide(color: Theme.of(context).dividerColor),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Total  ${formatRupiah(_subtotal)}',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed:
                          _cart.isEmpty || _savingOrder || _checkoutInProgress
                          ? null
                          : _saveCurrentOrder,
                      icon: const Icon(Icons.bookmark_add_outlined),
                      label: const Text('Simpan'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed:
                          _cart.isEmpty || _savingOrder || _checkoutInProgress
                          ? null
                          : _checkout,
                      icon: const Icon(Icons.payments_outlined),
                      label: Text(
                        _checkoutInProgress ? 'Memproses...' : 'Bayar',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Kasir'),
            Text(
              _activeOrderLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Antrian pelanggan (${_queuedOrders.length})',
            onPressed: _checkoutInProgress ? null : _openOrderQueue,
            icon: Badge(
              isLabelVisible: _queuedOrders.isNotEmpty,
              label: Text('${_queuedOrders.length}'),
              child: const Icon(Icons.pending_actions_outlined),
            ),
          ),
          IconButton(
            tooltip: 'Pindai produk',
            onPressed: _checkoutInProgress ? null : _scanProduct,
            icon: const Icon(Icons.qr_code_scanner),
          ),
          IconButton(
            tooltip: 'Pengaturan printer',
            onPressed: () {
              Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => const PrinterSettingsPage()),
              );
            },
            icon: const Icon(Icons.print_outlined),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 700) {
            final cartHeight = constraints.maxHeight < 650 ? 250.0 : 300.0;
            return Column(
              children: [
                Expanded(child: _buildProductSection()),
                const Divider(height: 1),
                SizedBox(height: cartHeight, child: _buildCartSection()),
              ],
            );
          }
          return Row(
            children: [
              Expanded(flex: 3, child: _buildProductSection()),
              const VerticalDivider(width: 1),
              Expanded(flex: 2, child: _buildCartSection()),
            ],
          );
        },
      ),
    );
  }
}
