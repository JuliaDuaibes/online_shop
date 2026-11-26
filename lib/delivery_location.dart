import 'package:latlong2/latlong.dart';

class DeliveryLocation {
  const DeliveryLocation({this.position, this.address = ''});

  final LatLng? position;
  final String address;

  String get label {
    final pin = position;
    if (address.isNotEmpty || pin == null) return address;
    return '${pin.latitude.toStringAsFixed(5)}, ${pin.longitude.toStringAsFixed(5)}';
  }
}
