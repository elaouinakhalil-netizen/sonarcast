enum UnitSystem { metric, imperial }

/// Formats raw metric values (°C, km/h, m, hPa) into the user's unit system.
class UnitFormatter {
  const UnitFormatter(this.system);

  final UnitSystem system;

  bool get isMetric => system == UnitSystem.metric;

  String temp(double celsius) =>
      isMetric ? '${celsius.round()}°C' : '${(celsius * 9 / 5 + 32).round()}°F';

  String speed(double kmh) =>
      isMetric ? '${kmh.round()} km/h' : '${(kmh * 0.621371).round()} mph';

  String height(double meters) => isMetric
      ? '${meters.toStringAsFixed(1)} m'
      : '${(meters * 3.28084).toStringAsFixed(1)} ft';

  String depth(double meters) =>
      isMetric ? '${meters.round()} m' : '${(meters * 3.28084).round()} ft';

  String pressure(double hPa) => isMetric
      ? '${hPa.round()} hPa'
      : '${(hPa * 0.0295300).toStringAsFixed(2)} inHg';

  String pressureDelta(double hPa) {
    final sign = hPa > 0 ? '+' : '';
    return isMetric
        ? '$sign${hPa.toStringAsFixed(1)} hPa / 3h'
        : '$sign${(hPa * 0.0295300).toStringAsFixed(2)} inHg / 3h';
  }

  String distance(double km) {
    if (isMetric) {
      return km < 10 ? '${km.toStringAsFixed(1)} km' : '${km.round()} km';
    }
    final mi = km * 0.621371;
    return mi < 10 ? '${mi.toStringAsFixed(1)} mi' : '${mi.round()} mi';
  }

  static String percent(double value) => '${value.round()}%';

  static String uv(double value) => value.toStringAsFixed(value < 10 ? 1 : 0);
}
