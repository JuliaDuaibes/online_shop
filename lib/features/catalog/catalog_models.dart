import 'dart:typed_data';

import '../../shared/utils/price_input.dart';
import 'product_options.dart';

class Category {
  const Category(this.id, this.ar, this.en);

  final String id, ar, en;
}

String _normalizeSearch(String value) =>
    latinDigits(value.toLowerCase())
        .replaceAll(RegExp(r'[\u0610-\u061a\u0640\u064b-\u065f\u0670]'), '')
        .replaceAll(RegExp('[أإآٱ]'), 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه');

List<String> catalogSearchTerms(String value) =>
    _normalizeSearch(value)
        .trim()
        .split(RegExp(r'\s+'))
        .where((term) => term.isNotEmpty)
        .toList();

class PreviewProduct {
  const PreviewProduct(
    this.ar,
    this.en,
    this.description,
    this.price,
    this.stock,
    this.category, {
    this.id,
    this.imageName,
    this.image,
    this.descriptionAr,
    this.descriptionEn,
    this.options = const ProductOptions(),
    this.availableForSale = true,
    this.published = true,
    this.deleted = false,
  });

  final String ar, en, description;
  final String? descriptionAr, descriptionEn;
  final int? id;
  final int price, stock;
  final String category;
  final String? imageName;
  final Uint8List? image;
  final ProductOptions options;
  final bool availableForSale, published, deleted;

  bool matchesSearch(List<String> terms) {
    if (terms.isEmpty) return true;
    final searchable = _normalizeSearch(
      [
        ar,
        en,
        description,
        ?descriptionAr,
        ?descriptionEn,
        for (final color in options.colors) ...[
          ?color.ar,
          ?color.en,
          if (color.ar == null && color.en == null) color.name,
        ],
      ].join(' '),
    );
    return terms.every(searchable.contains);
  }

  Uint8List? get coverImage =>
      image ??
      options.gallery.firstOrNull?.bytes ??
      options.colors.firstOrNull?.photo.bytes;

  PreviewProduct withAvailability(bool available) => PreviewProduct(
    ar,
    en,
    description,
    price,
    stock,
    category,
    id: id,
    imageName: imageName,
    image: image,
    descriptionAr: descriptionAr,
    descriptionEn: descriptionEn,
    options: options,
    availableForSale: available,
    published: published,
    deleted: deleted,
  );
}
