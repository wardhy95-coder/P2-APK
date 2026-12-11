import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/app_form_field.dart';
import 'store_profile_repository.dart';

class StoreProfilePage extends StatefulWidget {
  const StoreProfilePage({super.key, required this.actorId});

  final int actorId;

  @override
  State<StoreProfilePage> createState() => _StoreProfilePageState();
}

class _StoreProfilePageState extends State<StoreProfilePage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _addressController = TextEditingController();
  final _imagePicker = ImagePicker();
  Uint8List? _savedLogoBytes;
  Uint8List? _selectedLogoBytes;
  String? _error;
  bool _loading = true;
  bool _saving = false;
  bool _removeLogo = false;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    try {
      final profile = await StoreProfileRepository.get();
      if (!mounted) return;
      setState(() {
        _nameController.text = profile.name;
        _addressController.text = profile.address;
        _savedLogoBytes = profile.logoBytes;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Gagal memuat identitas toko: $error';
        _loading = false;
      });
    }
  }

  Future<void> _pickLogo() async {
    try {
      final image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1200,
      );
      if (image == null || !mounted) return;
      final logoBytes = await image.readAsBytes();
      if (!mounted) return;
      setState(() {
        _selectedLogoBytes = logoBytes;
        _removeLogo = false;
        _error = null;
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Gagal memilih logo: ${error.message ?? error}');
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Gagal memilih logo: $error');
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await StoreProfileRepository.save(
        actorId: widget.actorId,
        name: _nameController.text,
        address: _addressController.text,
        selectedLogoBytes: _selectedLogoBytes,
        removeLogo: _removeLogo,
      );
      if (!mounted) return;
      final profile = await StoreProfileRepository.get();
      if (!mounted) return;
      setState(() {
        _savedLogoBytes = profile.logoBytes;
        _selectedLogoBytes = null;
        _removeLogo = false;
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Identitas toko berhasil disimpan')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Gagal menyimpan identitas toko: $error';
      });
    }
  }

  Widget _logoPreview() {
    final logoBytes = _removeLogo
        ? null
        : _selectedLogoBytes ?? _savedLogoBytes;
    return Container(
      width: 112,
      height: 112,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: logoBytes == null
          ? Icon(
              Icons.store_outlined,
              size: 44,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            )
          : Image.memory(
              logoBytes,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => Icon(
                Icons.broken_image_outlined,
                size: 40,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Identitas Toko')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    'Informasi ini akan ditampilkan di header struk.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          _logoPreview(),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                FilledButton.tonalIcon(
                                  onPressed: _saving ? null : _pickLogo,
                                  icon: const Icon(Icons.upload_outlined),
                                  label: const Text('Pilih logo'),
                                ),
                                if ((_savedLogoBytes != null ||
                                        _selectedLogoBytes != null) &&
                                    !_removeLogo)
                                  TextButton.icon(
                                    onPressed: _saving
                                        ? null
                                        : () => setState(() {
                                            _selectedLogoBytes = null;
                                            _removeLogo = true;
                                          }),
                                    icon: const Icon(Icons.delete_outline),
                                    label: const Text('Hapus logo'),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        AppFormField(
                          controller: _nameController,
                          label: 'Nama toko',
                          requiredField: true,
                          textInputAction: TextInputAction.next,
                          prefixIcon: const Icon(Icons.storefront_outlined),
                        ),
                        const SizedBox(height: 12),
                        AppFormField(
                          controller: _addressController,
                          label: 'Alamat toko',
                          maxLines: 3,
                          keyboardType: TextInputType.streetAddress,
                          textInputAction: TextInputAction.newline,
                          prefixIcon: const Icon(Icons.location_on_outlined),
                        ),
                      ],
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Simpan identitas toko'),
                  ),
                ],
              ),
            ),
    );
  }
}
