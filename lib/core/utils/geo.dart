import 'dart:math' as math;

enum ProximityTier { nearby, regional, worldwide }

abstract final class Geo {
  static const double earthRadiusKm = 6371.0088;
  static const double nearbyKm = 50;
  static const double regionalKm = 500;

  /// Great-circle distance in kilometres (haversine).
  static double distanceKm(double lat1, double lon1, double lat2, double lon2) {
    const rad = math.pi / 180;
    final dLat = (lat2 - lat1) * rad;
    final dLon = (lon2 - lon1) * rad;
    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(lat1 * rad) * math.cos(lat2 * rad) * math.pow(math.sin(dLon / 2), 2);
    return 2 * earthRadiusKm * math.asin(math.min(1.0, math.sqrt(a.toDouble())));
  }

  static ProximityTier tierFor(double km) => km <= nearbyKm
      ? ProximityTier.nearby
      : km <= regionalKm
          ? ProximityTier.regional
          : ProximityTier.worldwide;

  /// Formats decimal coordinates as `33.6012° N, 7.6328° W`.
  static String formatCoordinates(double lat, double lon) {
    final ns = lat >= 0 ? 'N' : 'S';
    final ew = lon >= 0 ? 'E' : 'W';
    return '${lat.abs().toStringAsFixed(4)}° $ns, ${lon.abs().toStringAsFixed(4)}° $ew';
  }
}
