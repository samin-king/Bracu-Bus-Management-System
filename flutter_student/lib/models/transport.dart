import 'booking.dart';

class RoutePattern {
  RoutePattern(this.json);
  final Json json;
  String get routeId => (json['route_id'] ?? json['variant_id']).toString();
  String get routeName =>
      (json['route_name'] ?? json['variant_name']) as String;
  String get routeCode =>
      (json['route_code'] ?? json['variant_code']) as String;
  String get id => json['pattern_id'].toString();
  String get variantId => json['variant_id'].toString();
  String get code => json['variant_code'] as String;
  String get name => json['variant_name'] as String;
  String get direction => json['direction'] as String;
  bool get verified => json['verified'] == true;
}

class RouteFamily {
  RouteFamily(this.members);
  final List<RoutePattern> members;
  String get id => members.first.routeId;
  String get name => members.first.routeName;
  String get code => members.first.routeCode;
  Map<String, List<RoutePattern>> get variants {
    final result = <String, List<RoutePattern>>{};
    for (final route in members) {
      result.putIfAbsent(route.variantId, () => []).add(route);
    }
    return result;
  }
}

List<RouteFamily> groupRouteFamilies(List<RoutePattern> patterns) {
  final groups = <String, List<RoutePattern>>{};
  for (final route in patterns) {
    groups.putIfAbsent(route.routeId, () => []).add(route);
  }
  return groups.values.map(RouteFamily.new).toList();
}
