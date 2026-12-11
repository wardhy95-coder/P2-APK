import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

import 'receipt_printer_service.dart';

class PrinterSettingsPage extends StatefulWidget {
  const PrinterSettingsPage({super.key});

  @override
  State<PrinterSettingsPage> createState() => _PrinterSettingsPageState();
}

class _PrinterSettingsPageState extends State<PrinterSettingsPage> {
  List<BluetoothInfo> _printers = [];
  bool _loading = true;
  bool _busy = false;
  bool _connected = false;
  bool _bluetoothEnabled = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final permissionGranted =
          await ReceiptPrinterService.hasBluetoothPermission;
      if (!permissionGranted) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error =
              'Izin Bluetooth belum diberikan. Berikan izin lalu muat ulang.';
        });
        return;
      }

      final bluetoothEnabled = await ReceiptPrinterService.bluetoothEnabled;
      if (!bluetoothEnabled) {
        if (!mounted) return;
        setState(() {
          _bluetoothEnabled = false;
          _loading = false;
          _printers = [];
        });
        return;
      }

      final printers = await ReceiptPrinterService.pairedPrinters();
      final connected = await ReceiptPrinterService.isConnected;
      if (!mounted) return;
      setState(() {
        _printers = printers;
        _connected = connected;
        _bluetoothEnabled = true;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Gagal memuat perangkat Bluetooth: $error';
      });
    }
  }

  Future<void> _connect(BluetoothInfo printer) async {
    setState(() => _busy = true);
    try {
      final connected = await ReceiptPrinterService.connect(printer.macAdress);
      if (!mounted) return;
      setState(() {
        _connected = connected;
        _busy = false;
        _error = connected ? null : 'Gagal menghubungkan ke ${printer.name}.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Gagal menghubungkan printer: $error';
      });
    }
  }

  Future<void> _disconnect() async {
    setState(() => _busy = true);
    try {
      final disconnected = await ReceiptPrinterService.disconnect();
      if (!mounted) return;
      setState(() {
        _connected = !disconnected;
        _busy = false;
        _error = disconnected ? null : 'Printer gagal diputuskan.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Gagal memutus koneksi printer: $error';
      });
    }
  }

  Future<void> _testPrint() async {
    setState(() => _busy = true);
    try {
      await ReceiptPrinterService.printTest();
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Uji cetak berhasil dikirim')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Uji cetak gagal: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Printer Resi'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang printer',
            onPressed: _loading || _busy ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Bluetooth klasik - ESC/POS',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'Pasangkan printer melalui pengaturan Bluetooth Android terlebih dahulu.',
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<PaperSize>(
            initialValue: ReceiptPrinterService.paperSize,
            decoration: const InputDecoration(
              labelText: 'Lebar kertas',
              border: OutlineInputBorder(),
            ),
            items: const [
              DropdownMenuItem(value: PaperSize.mm58, child: Text('58 mm')),
              DropdownMenuItem(value: PaperSize.mm80, child: Text('80 mm')),
            ],
            onChanged: _busy
                ? null
                : (value) {
                    if (value != null) {
                      setState(() => ReceiptPrinterService.paperSize = value);
                    }
                  },
          ),
          const SizedBox(height: 16),
          if (!_bluetoothEnabled && !_loading)
            const Text(
              'Aktifkan Bluetooth perangkat untuk mencari printer.',
              style: TextStyle(color: Colors.red),
            ),
          if (_connected)
            Card(
              child: ListTile(
                leading: const Icon(Icons.print, color: Colors.green),
                title: const Text('Printer terhubung'),
                subtitle: const Text('Siap mencetak struk ESC/POS'),
                trailing: IconButton(
                  tooltip: 'Putuskan koneksi',
                  onPressed: _busy ? null : _disconnect,
                  icon: const Icon(Icons.link_off),
                ),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_printers.isEmpty && _bluetoothEnabled)
            const Text(
              'Tidak ada perangkat paired. Pair printer di pengaturan Bluetooth Android, lalu muat ulang.',
            )
          else
            ..._printers.map(
              (printer) => Card(
                child: ListTile(
                  leading: const Icon(Icons.print_outlined),
                  title: Text(
                    printer.name.isEmpty ? 'Printer Bluetooth' : printer.name,
                  ),
                  subtitle: Text(printer.macAdress),
                  trailing: FilledButton(
                    onPressed: _busy ? null : () => _connect(printer),
                    child: const Text('Hubungkan'),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy || !_connected ? null : _testPrint,
            icon: const Icon(Icons.receipt_long),
            label: Text(_busy ? 'Memproses...' : 'Cetak uji'),
          ),
        ],
      ),
    );
  }
}
