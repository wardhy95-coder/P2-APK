import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pos_apk/shared/widgets/app_form_field.dart';

void main() {
  testWidgets('required shared field displays validation message', (
    tester,
  ) async {
    final formKey = GlobalKey<FormState>();
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Form(
            key: formKey,
            child: AppFormField(
              controller: controller,
              label: 'Nama toko',
              requiredField: true,
            ),
          ),
        ),
      ),
    );

    expect(formKey.currentState!.validate(), isFalse);
    await tester.pump();

    expect(find.text('Nama toko wajib diisi'), findsOneWidget);
  });
}
