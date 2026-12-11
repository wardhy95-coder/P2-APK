import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/app_form_field.dart';
import '../service/auth_service.dart';

class SetupOwnerPage extends StatefulWidget {
  const SetupOwnerPage({super.key, required this.onOwnerCreated});

  final VoidCallback onOwnerCreated;

  @override
  State<SetupOwnerPage> createState() => _SetupOwnerPageState();
}

class _SetupOwnerPageState extends State<SetupOwnerPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _pinController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _pinController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _createOwner() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final name = _nameController.text.trim();
    final pin = _pinController.text;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AuthService.createOwner(name: name, pin: pin);
      if (!mounted) return;
      widget.onOwnerCreated();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Gagal membuat owner: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Setup Owner')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Buat akun Owner pertama',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        AppFormField(
                          controller: _nameController,
                          label: 'Nama Owner',
                          requiredField: true,
                          textInputAction: TextInputAction.next,
                        ),
                        const SizedBox(height: 12),
                        AppFormField(
                          controller: _pinController,
                          label: 'PIN (minimal 6 digit)',
                          requiredField: true,
                          obscureText: true,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.next,
                          validator: (value) {
                            final pin = value ?? '';
                            if (pin.length < 6 ||
                                !RegExp(r'^\d+$').hasMatch(pin)) {
                              return 'PIN harus berupa minimal 6 digit angka';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        AppFormField(
                          controller: _confirmController,
                          label: 'Konfirmasi PIN',
                          requiredField: true,
                          obscureText: true,
                          keyboardType: TextInputType.number,
                          validator: (value) => value != _pinController.text
                              ? 'Konfirmasi PIN tidak sama'
                              : null,
                        ),
                      ],
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: const TextStyle(color: Colors.red)),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _loading ? null : _createOwner,
                      child: _loading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Simpan Owner'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
