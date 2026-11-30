import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../shared/theme/shop_theme.dart';
import '../../shared/widgets/preview_ui.dart';
import 'checkout_ui.dart';
import 'delivery_geocoder.dart';
import 'delivery_location.dart';

class DeliveryLocationPicker extends StatefulWidget {
  const DeliveryLocationPicker({
    super.key,
    required this.languageButton,
    required this.footer,
    this.initialLocation,
  });

  final Widget languageButton;
  final Widget footer;
  final DeliveryLocation? initialLocation;

  @override
  State<DeliveryLocationPicker> createState() => _DeliveryLocationPickerState();
}

enum _LookupState { idle, searching, resolving, empty, failed }

class _DeliveryLocationPickerState extends State<DeliveryLocationPicker> {
  static const _initialCenter = LatLng(31.5326, 35.0998);
  late DeliveryLocation _selection =
      widget.initialLocation ?? const DeliveryLocation();
  late final _address = TextEditingController(text: _selection.address);
  late final _query = TextEditingController(text: _selection.address);
  final _map = MapController();
  _LookupState _lookup = _LookupState.idle;
  List<DeliveryLocation> _results = [];
  int _request = 0;
  bool _manual = false;

  @override
  void dispose() {
    _map.dispose();
    _query.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _query.text.trim();
    if (query.isEmpty ||
        _lookup == _LookupState.searching ||
        _lookup == _LookupState.resolving) {
      return;
    }
    FocusScope.of(context).unfocus();
    final request = ++_request;
    setState(() {
      _lookup = _LookupState.searching;
      _results = [];
    });
    try {
      final results = await geocodeDeliveryLocation(
        query: query,
        language: Localizations.localeOf(context).languageCode,
      );
      if (!mounted || request != _request) return;
      if (results.isEmpty) {
        setState(() => _lookup = _LookupState.empty);
        return;
      }
      _selectResult(results.first, alternatives: results.skip(1).toList());
    } catch (_) {
      if (mounted && request == _request) {
        setState(() => _lookup = _LookupState.failed);
      }
    }
  }

  void _selectResult(
    DeliveryLocation result, {
    List<DeliveryLocation> alternatives = const [],
  }) {
    _request++;
    setState(() {
      _selection = result;
      _address.text = result.address;
      _query.text = result.address;
      _results = alternatives;
      _lookup = _LookupState.idle;
      _manual = false;
    });
    _map.move(result.position!, 15);
  }

  Future<void> _selectPin(LatLng position) async {
    FocusScope.of(context).unfocus();
    final request = ++_request;
    setState(() {
      _selection = DeliveryLocation(position: position);
      _address.clear();
      _manual = false;
      _results = [];
      _lookup = _LookupState.resolving;
    });
    try {
      final results = await geocodeDeliveryLocation(
        position: position,
        language: Localizations.localeOf(context).languageCode,
      );
      if (!mounted || request != _request) return;
      setState(() {
        if (results.isNotEmpty) {
          _selection = DeliveryLocation(
            position: position,
            address: results.first.address,
          );
          _address.text = _selection.address;
        }
        _lookup = _LookupState.idle;
      });
    } catch (_) {
      if (mounted && request == _request) {
        setState(() => _lookup = _LookupState.failed);
      }
    }
  }

  void _editAddress(String value) {
    _request++;
    setState(() {
      _lookup = _LookupState.idle;
      _results = [];
      _selection = DeliveryLocation(
        position: _selection.position,
        address: value.trim(),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final resolving = _lookup == _LookupState.resolving;
    final address = _selection.label;
    return CheckoutSurface(
      footer: widget.footer,
      title: tr(context, 'موقع التوصيل', 'Delivery location'),
      language: widget.languageButton,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: constraints.maxHeight * .65,
                    ),
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(16),
                      children: [
                        TextField(
                          controller: _query,
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) => _search(),
                          onChanged: (_) {
                            if (_lookup == _LookupState.resolving) return;
                            _request++;
                            setState(() {
                              _lookup = _LookupState.idle;
                              _results = [];
                            });
                          },
                          decoration: checkoutField(
                            tr(
                              context,
                              'ابحث عن مدينة أو عنوان',
                              'Search city or address',
                            ),
                            fill: catalogSurface,
                            icon: IconButton(
                              color: catalogPrimary,
                              tooltip: tr(context, 'بحث', 'Search'),
                              onPressed:
                                  !resolving &&
                                      _lookup != _LookupState.searching
                                  ? _search
                                  : null,
                              icon: const Icon(Icons.search),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (_lookup == _LookupState.searching)
                          const LinearProgressIndicator(color: catalogPrimary),
                        if (_lookup == _LookupState.empty)
                          Text(
                            tr(
                              context,
                              'لم يتم العثور على نتائج.',
                              'No matching addresses found.',
                            ),
                          ),
                        if (_lookup == _LookupState.failed)
                          Text(
                            tr(
                              context,
                              'تعذّر البحث عن العنوان. يمكنك تحديد دبوس أو كتابة العنوان.',
                              'Address lookup is unavailable. You can place a pin or enter an address.',
                            ),
                          ),
                        for (final result in _results)
                          ListTile(
                            leading: const Icon(
                              Icons.search,
                              color: catalogPrimary,
                            ),
                            title: Text(result.label),
                            onTap: () => _selectResult(result),
                          ),
                        if (!_manual)
                          DecoratedBox(
                            decoration: ShapeDecoration(
                              color: catalogSurface,
                              shape: catalogShape(14),
                            ),
                            child: ListTile(
                              minTileHeight: 64,
                              titleTextStyle: const TextStyle(
                                color: catalogText,
                                fontSize: ShopFontSize.body,
                                fontWeight: FontWeight.w600,
                              ),
                              leading: const Icon(
                                Icons.location_on_outlined,
                                color: catalogPrimary,
                              ),
                              title: Text(
                                resolving
                                    ? tr(
                                        context,
                                        'جارٍ تحديد العنوان…',
                                        'Finding address…',
                                      )
                                    : address.isEmpty
                                    ? tr(
                                        context,
                                        'حدّد نقطة على الخريطة',
                                        'Choose a point on the map',
                                      )
                                    : address,
                              ),
                              trailing: IconButton(
                                tooltip: tr(
                                  context,
                                  'إدخال العنوان يدوياً',
                                  'Enter address manually',
                                ),
                                icon: const Icon(
                                  Icons.edit_outlined,
                                  color: catalogPrimary,
                                ),
                                onPressed: () {
                                  _editAddress(_address.text);
                                  setState(() => _manual = true);
                                },
                              ),
                            ),
                          ),
                        if (_manual)
                          TextField(
                            controller: _address,
                            onChanged: _editAddress,
                            keyboardType: TextInputType.streetAddress,
                            decoration: checkoutField(
                              tr(context, 'عنوان التوصيل', 'Delivery address'),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: FlutterMap(
                      mapController: _map,
                      options: MapOptions(
                        initialCenter: _selection.position ?? _initialCenter,
                        initialZoom: _selection.position == null ? 12 : 16,
                        maxZoom: 19,
                        onTap: (_, position) => _selectPin(position),
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'oline_shop',
                          panBuffer: 0,
                        ),
                        MarkerLayer(
                          markers: [
                            if (_selection.position case final position?)
                              Marker(
                                point: position,
                                width: 36,
                                height: 36,
                                alignment: Alignment.topCenter,
                                child: const Icon(
                                  Icons.location_pin,
                                  size: 36,
                                  color: catalogPrimary,
                                ),
                              ),
                          ],
                        ),
                        Align(
                          alignment: Alignment.bottomRight,
                          child: Material(
                            color: catalogSurface,
                            child: InkWell(
                              onTap: () => launchUrl(
                                Uri.https(
                                  'www.openstreetmap.org',
                                  '/copyright',
                                ),
                              ),
                              child: const Padding(
                                padding: EdgeInsets.all(3),
                                child: Wrap(
                                  children: [
                                    Text('flutter_map | © '),
                                    Text('OpenStreetMap contributors'),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: FilledButton(
              style: checkoutActionStyle,
              onPressed:
                  (_selection.position == null && _selection.address.isEmpty) ||
                      resolving
                  ? null
                  : () => Navigator.pop(context, _selection),
              child: Text(tr(context, 'تأكيد الموقع', 'Confirm location')),
            ),
          ),
        ],
      ),
    );
  }
}
