import 'dart:math';
import '../models/technician_model.dart';

/// Great-circle distance between two lat/lng points, in kilometres.
/// (Same Haversine formula used by `map_screen.dart`, extracted for reuse.)
double distanceKm(double lat1, double lng1, double lat2, double lng2) {
  const earthR = 6371.0;
  double deg(double d) => d * pi / 180;
  final dLat = deg(lat2 - lat1);
  final dLng = deg(lng2 - lng1);
  final h = sin(dLat / 2) * sin(dLat / 2) +
      cos(deg(lat1)) * cos(deg(lat2)) * sin(dLng / 2) * sin(dLng / 2);
  return earthR * 2 * atan2(sqrt(h), sqrt(1 - h));
}

/// A technician paired with their distance (km) from a target point.
class TechDistance {
  final Technician tech;
  final double km;
  const TechDistance(this.tech, this.km);
}

/// Rank active technicians (with a home base set) by distance to [lat]/[lng],
/// nearest first. Technicians that are inactive or have no base are skipped.
List<TechDistance> nearestTechnicians(
  double lat,
  double lng,
  List<Technician> technicians,
) {
  final ranked = <TechDistance>[];
  for (final t in technicians) {
    if (!t.active || !t.hasBase) continue;
    ranked.add(TechDistance(t, distanceKm(lat, lng, t.baseLat!, t.baseLng!)));
  }
  ranked.sort((a, b) => a.km.compareTo(b.km));
  return ranked;
}

/// Google Maps URL in the `?q=lat,lng` form that `map_screen._safeParseLatLng`
/// already knows how to read. Stored on jobs/bookings as `mapUrl`.
String mapUrlFor(double lat, double lng) =>
    'https://www.google.com/maps?q=$lat,$lng';
