import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:image/image.dart' as img;
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

import '../../pos_checkout/repository/checkout_repository.dart';
import '../store/store_profile_repository.dart';
import '../widgets/currency_format.dart';

class ReceiptPrinterService {
  static PaperSize paperSize = PaperSize.mm58;

  static Future<List<BluetoothInfo>> pairedPrinters() {
    return PrintBluetoothThermal.pairedBluetooths;
  }

  static Future<bool> get isConnected => PrintBluetoothThermal.connectionStatus;

  static Future<bool> get hasBluetoothPermission =>
      PrintBluetoothThermal.isPermissionBluetoothGranted;

  static Future<bool> get bluetoothEnabled =>
      PrintBluetoothThermal.bluetoothEnabled;

  static Future<bool> connect(String macAddress) {
    return PrintBluetoothThermal.connect(macPrinterAddress: macAddress);
  }

  static Future<bool> disconnect() => PrintBluetoothThermal.disconnect;

  static Future<void> printTest() async {
    final profile = await CapabilityProfile.load();
    final generator = Generator(paperSize, profile);
    final bytes = <int>[
      ...generator.reset(),
      ...generator.text(
        'POS OFFLINE',
        styles: const PosStyles(align: PosAlign.center, bold: true),
      ),
      ...generator.text(
        'Uji cetak berhasil',
        styles: const PosStyles(align: PosAlign.center),
      ),
      ...generator.feed(3),
      ...generator.cut(),
    ];
    await _send(bytes);
  }

  static Future<void> printReceipt({
    required CheckoutResult result,
    required List<CartItem> items,
    required int subtotal,
    required int discount,
    required int total,
    required int amountPaid,
    required String paymentMethod,
  }) async {
    final profile = await CapabilityProfile.load();
    final generator = Generator(paperSize, profile);
    final store = await StoreProfileRepository.get();
    final storeLogoBytes = <int>[];
    if (store.logoBytes != null) {
      final decodedLogo = img.decodeImage(store.logoBytes!);
      if (decodedLogo == null) {
        throw const FormatException('File logo toko tidak dapat dibaca');
      }
      final maxLogoWidth = paperSize == PaperSize.mm58 ? 384 : 576;
      storeLogoBytes.addAll(
        generator.imageRaster(
          img.copyResize(
            decodedLogo,
            width: decodedLogo.width > maxLogoWidth
                ? maxLogoWidth
                : decodedLogo.width,
          ),
        ),
      );
    }
    final bytes = <int>[
      ...generator.reset(),
      ...storeLogoBytes,
      ...generator.text(
        store.name,
        styles: const PosStyles(
          align: PosAlign.center,
          bold: true,
          height: PosTextSize.size2,
        ),
      ),
      for (final line in store.address.split('\n'))
        if (line.trim().isNotEmpty)
          ...generator.text(
            line.trim(),
            styles: const PosStyles(align: PosAlign.center),
          ),
      ...generator.text(
        'STRUK PENJUALAN',
        styles: const PosStyles(align: PosAlign.center),
      ),
      ...generator.text('ID: ${result.clientTxId}'),
      ...generator.text(DateTime.now().toLocal().toString()),
      ...generator.text('--------------------------------'),
      for (final item in items) ...[
        ...generator.text(item.product.name),
        ...generator.text(
          '${formatQuantity(item.quantity)} x ${formatRupiah(item.unitPrice)} = '
          '${formatRupiah((item.unitPrice * item.quantity).round())}',
        ),
        for (final addOn in item.addOns)
          ...generator.text(
            '  + ${addOn.name} ${formatQuantity(item.quantity)}x'
            '${addOn.quantity} @ ${formatRupiah(addOn.unitPrice)} = '
            '${formatRupiah((addOn.lineTotal * item.quantity).round())}',
          ),
        ...generator.text('  Subtotal: ${formatRupiah(item.lineTotal)}'),
      ],
      ...generator.text('--------------------------------'),
      ...generator.text('Subtotal: ${formatRupiah(subtotal)}'),
      ...generator.text('Diskon: ${formatRupiah(discount)}'),
      ...generator.text(
        'TOTAL: ${formatRupiah(total)}',
        styles: const PosStyles(bold: true),
      ),
      ...generator.text('Pembayaran: $paymentMethod'),
      ...generator.text('Dibayar: ${formatRupiah(amountPaid)}'),
      ...generator.text('Kembalian: ${formatRupiah(result.changeAmount)}'),
      ...generator.feed(2),
      ...generator.text(
        'Terima kasih',
        styles: const PosStyles(align: PosAlign.center),
      ),
      ...generator.feed(3),
      ...generator.cut(),
    ];
    await _send(bytes);
  }

  static Future<void> _send(List<int> bytes) async {
    if (!await isConnected) {
      throw StateError('Printer belum terhubung');
    }
    if (!await PrintBluetoothThermal.writeBytes(bytes)) {
      throw StateError('Gagal mengirim struk ke printer');
    }
  }
}
