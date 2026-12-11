import 'package:material_ui/material_ui.dart';

import '../service/auth_service.dart';

class SetupOwnerPage extends StatefulWidget {
  const SetupOwnerPage({super.key, required this.onOwnerCreated});

  final VoidCallback onOwnerCreated;

  @override
  State<SetupOwnerPage> createState() => _SetupOwnerPageState();
}

class _SetupOwnerPageState extends State<SetupOwnerPage> {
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
    final name = _nameController.text.trim();
    final pin = _pinController.text;
    if (name.isEmpty) {
      setState(() => _error = 'Nama owner wajib diisi');
      return;
    }
    if (pin.length < 6) {
      setState(() => _error = 'PIN minimal 6 digit');
      return;
    }
    if (pin != _confirmController.text) {
      setState(() => _error = 'Konfirmasi PIN tidak sama');
      return;
    }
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
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Buat akun Owner pertama',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Nama Owner',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _pinController,
                  decoration: const InputDecoration(
                    labelText: 'PIN (minimal 6 digit)',
                    border: OutlineInputBorder(),
                  ),
                  obscureText: true,
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _confirmController,
                  decoration: const InputDecoration(
                    labelText: 'Konfirmasi PIN',
                    border: OutlineInputBorder(),
                  ),
                  obscureText: true,
                  keyboardType: TextInputType.number,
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
    );
  }
}
