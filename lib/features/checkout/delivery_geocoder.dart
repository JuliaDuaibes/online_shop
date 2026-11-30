import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'delivery_location.dart';

const _endpoint = String.fromEnvironment(
  'DELIVERY_GEOCODER_URL',
  defaultValue: 'https://photon.komoot.io',
);
final _cache = <Uri, List<DeliveryLocation>>{};

Future<List<DeliveryLocation>> geocodeDeliveryLocation({
  String? query,
  LatLng? position,
  required String language,
}) async {
  final endpoint = Uri.parse(_endpoint);
  final uri = endpoint.replace(
    path: '${endpoint.path}${query == null ? '/reverse' : '/api'}',
    queryParameters: {
      if (language == 'en') 'lang': 'en',
      if (query != null) ...{
        'q': query,
        'limit': '4',
      } else ...{
        'lat': position!.latitude.toString(),
        'lon': position.longitude.toString(),
        'limit': '1',
      },
    },
  );
  if (_cache[uri] case final cached?) return cached;

  final response = await http.get(uri).timeout(const Duration(seconds: 6));
  if (response.statusCode != 200) {
    throw http.ClientException('Photon returned ${response.statusCode}', uri);
  }
  final data =
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  final results = <DeliveryLocation>[];
  for (final feature in data['features'] as List) {
    final coordinates = feature['geometry']['coordinates'] as List;
    final properties = feature['properties'] as Map<String, dynamic>;
    final street = [
      properties['street'],
      properties['housenumber'],
    ].whereType<String>().join(' ');
    final address = {
      properties['name'],
      street,
      properties['district'],
      properties['city'],
      properties['state'],
      properties['country'],
    }.whereType<String>().where((part) => part.isNotEmpty).join(', ');
    results.add(
      DeliveryLocation(
        position: LatLng(
          (coordinates[1] as num).toDouble(),
          (coordinates[0] as num).toDouble(),
        ),
        address: address,
      ),
    );
  }
  if (_cache.length >= 100) _cache.remove(_cache.keys.first);
  return _cache[uri] = results;
}
