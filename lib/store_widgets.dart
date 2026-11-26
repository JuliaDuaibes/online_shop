import 'package:flutter/material.dart';

import 'store_data.dart';

class StoreBody extends StatelessWidget {
  const StoreBody({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
          children: [
            for (final child in children)
              Padding(padding: const EdgeInsets.only(bottom: 12), child: child),
          ],
        ),
      ),
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40),
    child: Text(
      message,
      textAlign: TextAlign.center,
      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

class RetryMessage extends StatelessWidget {
  const RetryMessage({super.key, required this.message, required this.retry});
  final String message;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(message),
      TextButton(onPressed: retry, child: const Text('إعادة المحاولة')),
    ],
  );
}

class PriceText extends StatelessWidget {
  const PriceText(this.price, {super.key});
  final int price;

  @override
  Widget build(BuildContext context) => Text(
    money(price),
    textDirection: TextDirection.ltr,
    style: const TextStyle(fontWeight: FontWeight.w700),
  );
}

class StoreField extends StatelessWidget {
  const StoreField({
    super.key,
    required this.controller,
    required this.label,
    this.limit,
    this.lines = 1,
    this.enabled = true,
    this.secret = false,
    this.keyboard,
    this.direction,
    this.validator,
  });

  final TextEditingController controller;
  final String label;
  final int? limit;
  final int lines;
  final bool enabled, secret;
  final TextInputType? keyboard;
  final TextDirection? direction;
  final FormFieldValidator<String>? validator;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    enabled: enabled,
    maxLines: lines,
    obscureText: secret,
    maxLength: limit,
    keyboardType: keyboard,
    textDirection: direction,
    decoration: InputDecoration(labelText: label, counterText: ''),
    validator:
        validator ??
        (value) => (value?.trim().isEmpty ?? true) ? 'هذا الحقل مطلوب' : null,
  );
}

class ProductPhoto extends StatefulWidget {
  const ProductPhoto({
    super.key,
    required this.data,
    required this.path,
    this.height = 280,
  });
  final StoreData data;
  final String path;
  final double height;

  @override
  State<ProductPhoto> createState() => _ProductPhotoState();
}

class _ProductPhotoState extends State<ProductPhoto> {
  late Future<String> _url;

  @override
  void initState() {
    super.initState();
    _url = widget.data.photoUrl(widget.path);
  }

  @override
  void didUpdateWidget(ProductPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path || oldWidget.data != widget.data) {
      _url = widget.data.photoUrl(widget.path);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: _url,
    builder: (context, snapshot) {
      final url = snapshot.data;
      if (url == null) return const SizedBox.shrink();
      return Image.network(
        url,
        height: widget.height,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );
    },
  );
}
