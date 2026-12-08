import 'dart:typed_data';

typedef ProductChoice = ({String? color, String? size});

class ProductPhoto {
  const ProductPhoto(this.name, this.bytes);

  final String name;
  final Uint8List bytes;
}

class ProductColor {
  const ProductColor(this.name, this.photo, {this.ar, this.en});

  final String name;
  final String? ar, en;
  final ProductPhoto photo;
}

class ProductOptions {
  const ProductOptions({
    this.gallery = const [],
    this.colors = const [],
    this.sizes = const [],
  });

  final List<ProductPhoto> gallery;
  final List<ProductColor> colors;
  final List<String> sizes;

  bool get hasChoices => colors.isNotEmpty || sizes.isNotEmpty;

  ProductColor? colorNamed(String? name) =>
      colors.where((color) => color.name == name).firstOrNull;

  bool supports(ProductChoice choice) =>
      (colors.isEmpty
          ? choice.color == null
          : colorNamed(choice.color) != null) &&
      (sizes.isEmpty ? choice.size == null : sizes.contains(choice.size));
}
