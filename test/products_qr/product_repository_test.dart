import 'package:flutter_test/flutter_test.dart';
import 'package:pos_apk/products_qr/repository/product_repository.dart';

void main() {
  final legacyProduct = <String, Object?>{
    'id': 1,
    'sku': 'SKU-1',
    'barcode': null,
    'internal_qr_code': 'QR-1',
    'name': 'Produk lama',
    'base_price': 50,
    'selling_price': 100,
    'minimum_selling_price': 80,
    'unit': 'pcs',
    'stock_quantity': 10.0,
    'minimum_stock': 0.0,
  };

  test('legacy product maps without category or photo', () {
    final product = Product.fromMap(legacyProduct);

    expect(product.categoryId, isNull);
    expect(product.categoryName, isNull);
    expect(product.photoPath, isNull);
  });

  test('product map retains category and local photo path', () {
    final product = Product.fromMap({
      ...legacyProduct,
      'category_id': 7,
      'category_name': 'Minuman',
      'photo_path': '/app/product_photos/item.jpg',
    });

    expect(product.categoryId, 7);
    expect(product.categoryName, 'Minuman');
    expect(product.photoPath, '/app/product_photos/item.jpg');
  });

  test('category maps its database identity and display name', () {
    final category = ProductCategory.fromMap({'id': 7, 'name': 'Minuman'});

    expect(category.id, 7);
    expect(category.name, 'Minuman');
  });
}
