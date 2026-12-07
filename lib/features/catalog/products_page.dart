import 'package:material_ui/material_ui.dart';

import '../../shared/localization/shop_localizations.dart';
import '../admin/preview_admin.dart';
import 'products_api.dart';
import 'shop_preview.dart' show PreviewProduct;

class ProductsPage extends StatefulWidget {
  const ProductsPage({
    super.key,
    required this.language,
    required this.profileAvatar,
    required this.footer,
    required this.buildEditorFooter,
    required this.api,
  });

  final Widget language;
  final Widget profileAvatar, footer;
  final Widget Function(bool enabled) buildEditorFooter;
  final ProductsApi api;

  @override
  State<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<ProductsPage> {
  late Future<List<PreviewProduct>> products = widget.api.list(admin: true);

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: products,
    builder: (context, snapshot) {
      if (snapshot.hasData) {
        return PreviewAdmin(
          language: widget.language,
          profileAvatar: widget.profileAvatar,
          products: snapshot.data!,
          api: widget.api,
          footer: widget.footer,
          buildEditorFooter: widget.buildEditorFooter,
        );
      }
      return AdminProductPage(
        title: shopText(context, 'admin.productManagement'),
        language: widget.language,
        leading: widget.profileAvatar,
        footer: widget.footer,
        body: Center(
          child: snapshot.hasError
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(shopText(context, 'common.couldNotLoadProducts')),
                    TextButton(
                      onPressed: () => setState(() {
                        products = widget.api.list(admin: true);
                      }),
                      child: Text(shopText(context, 'common.retry')),
                    ),
                  ],
                )
              : const CircularProgressIndicator(),
        ),
      );
    },
  );
}
