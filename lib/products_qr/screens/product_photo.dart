import 'dart:io';

import 'package:material_ui/material_ui.dart';

class ProductPhoto extends StatelessWidget {
  const ProductPhoto({
    super.key,
    required this.photoPath,
    this.width = 64,
    this.height = 64,
  });

  final String? photoPath;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final path = photoPath;
    final fallback = Icon(
      Icons.inventory_2_outlined,
      size: width * 0.55,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return Container(
      width: width,
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: path == null || path.isEmpty
          ? fallback
          : Image.file(
              File(path),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback,
            ),
    );
  }
}
