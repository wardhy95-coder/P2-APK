import 'package:flutter_test/flutter_test.dart';
import 'package:pos_apk/pos_checkout/repository/checkout_repository.dart';
import 'package:pos_apk/products_qr/repository/product_repository.dart';
import 'package:pos_apk/shared/constants/app_constants.dart';

void main() {
  final product = Product(
    id: 1,
    sku: 'SKU-1',
    barcode: null,
    internalQrCode: 'QR-1',
    name: 'Produk',
    basePrice: 50,
    sellingPrice: 100,
    minimumSellingPrice: 80,
    unit: 'pcs',
    stockQuantity: 10,
    minimumStock: 0,
  );
  final items = [CartItem(product: product, quantity: 2, unitPrice: 100)];

  test('discount is capped at the minimum selling price floor', () {
    expect(CheckoutRepository.maximumAllowedDiscount(items), 40);
    expect(
      () => CheckoutRepository.validateCheckoutInput(
        items: items,
        clientTxId: 'TX-1',
        subtotal: 200,
        discount: 41,
        total: 159,
        amountPaid: 200,
        paymentMethod: PaymentMethods.cash,
      ),
      throwsArgumentError,
    );
  });

  test(
    'checkout rejects a total that does not match subtotal and discount',
    () {
      expect(
        () => CheckoutRepository.validateCheckoutInput(
          items: items,
          clientTxId: 'TX-1',
          subtotal: 200,
          discount: 10,
          total: 100,
          amountPaid: 200,
          paymentMethod: PaymentMethods.cash,
        ),
        throwsArgumentError,
      );
    },
  );

  test('checkout rejects nonpositive quantities', () {
    final invalidItems = [
      CartItem(product: product, quantity: 0, unitPrice: 100),
    ];
    expect(
      () => CheckoutRepository.validateCheckoutInput(
        items: invalidItems,
        clientTxId: 'TX-1',
        subtotal: 0,
        discount: 0,
        total: 0,
        amountPaid: 0,
        paymentMethod: PaymentMethods.cash,
      ),
      throwsArgumentError,
    );
  });

  test('checkout rejects an item price below its minimum selling price', () {
    final belowFloor = [CartItem(product: product, quantity: 1, unitPrice: 79)];
    expect(
      () => CheckoutRepository.validateCheckoutInput(
        items: belowFloor,
        clientTxId: 'TX-1',
        subtotal: 79,
        discount: 0,
        total: 79,
        amountPaid: 79,
        paymentMethod: PaymentMethods.cash,
      ),
      throwsArgumentError,
    );
  });

  test('add-on quantities are included in each cart item subtotal', () {
    final item = CartItem(
      product: product,
      quantity: 2,
      unitPrice: 100,
      addOns: const [
        CartAddOn(
          addOnId: 3,
          name: 'Ekstra topping',
          unitPrice: 25,
          quantity: 3,
        ),
      ],
    );

    expect(item.addOnTotal, 150);
    expect(item.lineTotal, 350);
    expect(CheckoutRepository.maximumAllowedDiscount([item]), 190);
    expect(
      () => CheckoutRepository.validateCheckoutInput(
        items: [item],
        clientTxId: 'TX-ADD-ON',
        subtotal: 350,
        discount: 10,
        total: 340,
        amountPaid: 340,
        paymentMethod: PaymentMethods.cash,
      ),
      returnsNormally,
    );
  });

  test('checkout rejects invalid add-on quantities', () {
    final item = CartItem(
      product: product,
      quantity: 1,
      unitPrice: 100,
      addOns: const [
        CartAddOn(
          addOnId: 3,
          name: 'Ekstra topping',
          unitPrice: 25,
          quantity: 0,
        ),
      ],
    );

    expect(
      () => CheckoutRepository.validateCheckoutInput(
        items: [item],
        clientTxId: 'TX-INVALID-ADD-ON',
        subtotal: 100,
        discount: 0,
        total: 100,
        amountPaid: 100,
        paymentMethod: PaymentMethods.cash,
      ),
      throwsArgumentError,
    );
  });
}
