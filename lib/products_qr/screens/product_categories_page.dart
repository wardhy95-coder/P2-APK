import 'package:material_ui/material_ui.dart';

import '../../shared/constants/app_constants.dart';
import '../repository/product_repository.dart';

class ProductCategoriesPage extends StatefulWidget {
  const ProductCategoriesPage({super.key, required this.user});

  final Map<String, Object?> user;

  @override
  State<ProductCategoriesPage> createState() => _ProductCategoriesPageState();
}

class _ProductCategoriesPageState extends State<ProductCategoriesPage> {
  List<ProductCategory> _categories = [];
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
      final categories = await ProductRepository.listCategories();
      if (!mounted) return;
      setState(() {
        _categories = categories;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Gagal memuat kategori: $error';
      });
    }
  }

  Future<void> _editCategory([ProductCategory? category]) async {
    final controller = TextEditingController(text: category?.name ?? '');
    final formKey = GlobalKey<FormState>();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(category == null ? 'Tambah kategori' : 'Ubah kategori'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            maxLength: 80,
            decoration: const InputDecoration(labelText: 'Nama kategori'),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Nama kategori wajib diisi'
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.pop(dialogContext, controller.text.trim());
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null) return;
    try {
      if (category == null) {
        await ProductRepository.createCategory(userId: _userId, name: name);
      } else {
        await ProductRepository.renameCategory(
          userId: _userId,
          id: category.id,
          name: name,
        );
      }
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan kategori: $error')),
      );
    }
  }

  Future<void> _deleteCategory(ProductCategory category) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus kategori?'),
        content: Text(
          'Produk dalam kategori ${category.name} akan menjadi tanpa kategori.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ProductRepository.deleteCategory(userId: _userId, id: category.id);
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menghapus kategori: $error')),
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
      appBar: AppBar(title: const Text('Kategori Produk')),
      floatingActionButton: _canManage
          ? FloatingActionButton(
              onPressed: () => _editCategory(),
              child: const Icon(Icons.add),
            )
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(child: Text(_error!))
          : _categories.isEmpty
          ? const Center(child: Text('Belum ada kategori produk'))
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _categories.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final category = _categories[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.category_outlined),
                    title: Text(category.name),
                    trailing: _canManage
                        ? PopupMenuButton<String>(
                            onSelected: (action) {
                              if (action == 'edit') {
                                _editCategory(category);
                              } else {
                                _deleteCategory(category);
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'edit',
                                child: Text('Ubah nama'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Hapus'),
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
