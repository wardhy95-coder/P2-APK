import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/code_scanner_page.dart';
import '../../shared/widgets/app_form_field.dart';
import '../../shared/widgets/currency_format.dart';
import '../repository/product_repository.dart';
import 'product_photo.dart';

class ProductFormPage extends StatefulWidget {
  const ProductFormPage({super.key, required this.userId, this.product});

  final int userId;
  final Product? product;

  @override
  State<ProductFormPage> createState() => _ProductFormPageState();
}

class _ProductFormPageState extends State<ProductFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _imagePicker = ImagePicker();
  late final TextEditingController _skuController;
  late final TextEditingController _barcodeController;
  late final TextEditingController _nameController;
  late final TextEditingController _basePriceController;
  late final TextEditingController _sellingPriceController;
  late final TextEditingController _minimumPriceController;
  late final TextEditingController _unitController;
  late final TextEditingController _stockController;
  late final TextEditingController _minimumStockController;
  bool _saving = false;
  String? _error;
  List<ProductCategory> _categories = [];
  int? _categoryId;
  String? _selectedPhotoPath;
  bool _removePhoto = false;

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    _categoryId = product?.categoryId;
    _skuController = TextEditingController(text: product?.sku ?? '');
    _barcodeController = TextEditingController(text: product?.barcode ?? '');
    _nameController = TextEditingController(text: product?.name ?? '');
    _basePriceController = TextEditingController(
      text: formatCurrencyInput(product?.basePrice ?? 0),
    );
    _sellingPriceController = TextEditingController(
      text: formatCurrencyInput(product?.sellingPrice ?? 0),
    );
    _minimumPriceController = TextEditingController(
      text: formatCurrencyInput(product?.minimumSellingPrice ?? 0),
    );
    _unitController = TextEditingController(text: product?.unit ?? 'pcs');
    _stockController = TextEditingController(
      text: formatQuantity(product?.stockQuantity ?? 0),
    );
    _minimumStockController = TextEditingController(
      text: formatQuantity(product?.minimumStock ?? 0),
    );
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    try {
      final categories = await ProductRepository.listCategories();
      if (!mounted) return;
      setState(() {
        _categories = categories;
        if (_categoryId != null &&
            !categories.any((category) => category.id == _categoryId)) {
          _categoryId = null;
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Gagal memuat kategori: $error');
    }
  }

  @override
  void dispose() {
    _skuController.dispose();
    _barcodeController.dispose();
    _nameController.dispose();
    _basePriceController.dispose();
    _sellingPriceController.dispose();
    _minimumPriceController.dispose();
    _unitController.dispose();
    _stockController.dispose();
    _minimumStockController.dispose();
    super.dispose();
  }

  int _parseInt(TextEditingController controller) {
    return parseCurrencyInput(controller.text) ?? 0;
  }

  double _parseDouble(TextEditingController controller) {
    return parseQuantityInput(controller.text) ?? 0;
  }

  Future<void> _scanInto(TextEditingController controller, String title) async {
    final value = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => CodeScannerPage(title: title)),
    );
    if (value != null && mounted) {
      controller.text = value;
    }
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final image = await _imagePicker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1200,
      );
      if (image == null || !mounted) return;
      setState(() {
        _selectedPhotoPath = image.path;
        _removePhoto = false;
        _error = null;
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Gagal memilih foto: ${error.message ?? error}');
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Gagal memilih foto: $error');
    }
  }

  Future<void> _showPhotoSources() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Pilih dari galeri'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Ambil dengan kamera'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source != null) await _pickPhoto(source);
  }

  String? _validateWholeNumber(String? value) {
    final number = parseCurrencyInput(value);
    if (number == null) return 'Masukkan angka bulat yang valid';
    if (number < 0) return 'Nilai tidak boleh kurang dari 0';
    return null;
  }

  String? _validateDecimal(String? value) {
    final number = parseQuantityInput(value);
    if (number == null) {
      return 'Masukkan angka yang valid';
    }
    if (number < 0) return 'Nilai tidak boleh kurang dari 0';
    return null;
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final product = widget.product;
      if (product == null) {
        await ProductRepository.create(
          userId: widget.userId,
          sku: _skuController.text,
          barcode: _barcodeController.text,
          name: _nameController.text,
          basePrice: _parseInt(_basePriceController),
          sellingPrice: _parseInt(_sellingPriceController),
          minimumSellingPrice: _parseInt(_minimumPriceController),
          unit: _unitController.text,
          stockQuantity: _parseDouble(_stockController),
          minimumStock: _parseDouble(_minimumStockController),
          categoryId: _categoryId,
          photoSourcePath: _selectedPhotoPath,
        );
      } else {
        await ProductRepository.update(
          userId: widget.userId,
          id: product.id,
          sku: _skuController.text,
          barcode: _barcodeController.text,
          name: _nameController.text,
          basePrice: _parseInt(_basePriceController),
          sellingPrice: _parseInt(_sellingPriceController),
          minimumSellingPrice: _parseInt(_minimumPriceController),
          unit: _unitController.text,
          minimumStock: _parseDouble(_minimumStockController),
          categoryId: _categoryId,
          photoSourcePath: _selectedPhotoPath,
          removePhoto: _removePhoto,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Gagal menyimpan produk: $error';
      });
    }
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType keyboardType = TextInputType.text,
    VoidCallback? onScan,
    bool requiredField = false,
    bool quantityAmount = false,
    bool currencyAmount = false,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppFormField(
        controller: controller,
        label: label,
        keyboardType: keyboardType,
        currencyAmount: currencyAmount,
        quantityAmount: quantityAmount,
        requiredField: requiredField,
        validator: validator,
        suffixIcon: onScan == null
            ? null
            : IconButton(
                tooltip: 'Pindai $label dengan kamera',
                onPressed: onScan,
                icon: const Icon(Icons.qr_code_scanner),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.product == null ? 'Tambah Produk' : 'Edit Produk'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              Row(
                children: [
                  ProductPhoto(
                    photoPath: _removePhoto
                        ? null
                        : _selectedPhotoPath ?? widget.product?.photoPath,
                    width: 88,
                    height: 88,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _saving ? null : _showPhotoSources,
                          icon: const Icon(Icons.add_a_photo_outlined),
                          label: const Text('Pilih foto barang'),
                        ),
                        if (_selectedPhotoPath != null ||
                            widget.product?.photoPath != null)
                          TextButton.icon(
                            onPressed: _saving
                                ? null
                                : () => setState(() {
                                    _selectedPhotoPath = null;
                                    _removePhoto = true;
                                  }),
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('Hapus foto'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _field(
                _skuController,
                'SKU',
                requiredField: true,
                onScan: () => _scanInto(_skuController, 'Pindai SKU'),
              ),
              _field(
                _barcodeController,
                'Barcode',
                onScan: () => _scanInto(_barcodeController, 'Pindai Barcode'),
              ),
              _field(_nameController, 'Nama Produk', requiredField: true),
              DropdownButtonFormField<int?>(
                initialValue: _categoryId,
                decoration: const InputDecoration(labelText: 'Kategori'),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('Tanpa kategori'),
                  ),
                  for (final category in _categories)
                    DropdownMenuItem<int?>(
                      value: category.id,
                      child: Text(category.name),
                    ),
                ],
                onChanged: (value) => setState(() => _categoryId = value),
              ),
              const SizedBox(height: 12),
              _field(
                _basePriceController,
                'Harga Modal',
                keyboardType: TextInputType.number,
                validator: _validateWholeNumber,
                currencyAmount: true,
              ),
              _field(
                _sellingPriceController,
                'Harga Jual',
                keyboardType: TextInputType.number,
                validator: _validateWholeNumber,
                currencyAmount: true,
              ),
              _field(
                _minimumPriceController,
                'Harga Minimum',
                keyboardType: TextInputType.number,
                validator: _validateWholeNumber,
                currencyAmount: true,
              ),
              _field(_unitController, 'Satuan', requiredField: true),
              if (widget.product == null)
                _field(
                  _stockController,
                  'Stok Awal',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  quantityAmount: true,
                  validator: _validateDecimal,
                ),
              _field(
                _minimumStockController,
                'Stok Minimum',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                quantityAmount: true,
                validator: _validateDecimal,
              ),
              if (_error != null)
                Text(_error!, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Simpan'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
