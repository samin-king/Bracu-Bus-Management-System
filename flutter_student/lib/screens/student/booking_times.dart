import 'dart:async';

// Retain compatibility with existing Flutter hosts.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../models/booking.dart';
import '../../models/booking_times_filter.dart';
import '../../models/transport.dart';
import '../../services/transport_api.dart';
import '../../services/student_api.dart';
import '../../widgets/student_design.dart';

/// Display the server's timestamp in Bangladesh time; never calculate windows.
String bookingTimeLabel(Object? value) {
  final raw = value?.toString();
  if (raw == null ||
      !RegExp(r'(Z|[+-]\d{2}:\d{2})$', caseSensitive: false).hasMatch(raw)) {
    return 'Not provided by server';
  }
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return 'Not provided by server';
  final time = parsed.toUtc().add(const Duration(hours: 6));
  final date = time.toIso8601String().substring(0, 10);
  final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
  return '$date · $hour:${time.minute.toString().padLeft(2, '0')} ${time.hour < 12 ? 'AM' : 'PM'}';
}

class BookingTimesScreen extends StatefulWidget {
  const BookingTimesScreen({
    super.key,
    required this.api,
    this.initialDate,
    this.transportApi,
  });
  final StudentApi api;
  final String? initialDate;
  final TransportApi? transportApi;
  @override
  State<BookingTimesScreen> createState() => _BookingTimesScreenState();
}

class _BookingTimesScreenState extends State<BookingTimesScreen>
    with WidgetsBindingObserver {
  late String date = widget.initialDate ?? dhakaDate();
  late final TransportApi? transport =
      widget.transportApi ??
      (widget.api is HttpStudentApi
          ? HttpTransportApi(widget.api as HttpStudentApi)
          : null);
  final search = TextEditingController();
  List<Trip> trips = [];
  List<RoutePattern> patterns = [];
  String? direction, routeId, variantId, departure, error, groupingError;
  bool loading = false, foreground = true;
  DateTime? checked;
  int version = 0;
  Timer? timer;
  List<BookingTimeRoute> get routes =>
      direction == null ? [] : bookingTimeRoutes(trips, patterns, direction!);
  BookingTimeRoute? get route =>
      routes.where((r) => r.id == routeId).firstOrNull;
  BookingTimeVariant? get variant =>
      route?.variants.where((v) => v.id == variantId).firstOrNull;
  String get directionLabel =>
      direction == 'inbound' ? 'To campus' : 'From campus';
  void clearRoute() {
    routeId = null;
    variantId = null;
    departure = null;
    search.clear();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    reload();
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (foreground && !loading) reload();
    });
  }

  @override
  void dispose() {
    version++;
    timer?.cancel();
    search.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState value) {
    foreground = value == AppLifecycleState.resumed;
    if (foreground && !loading) reload();
  }

  Future<void> reload() async {
    final current = ++version;
    setState(() {
      loading = true;
      error = null;
      groupingError = null;
    });
    String? metadataError;
    Future<List<RoutePattern>> metadata() async {
      if (transport == null) return patterns;
      try {
        return await transport!.routes();
      } catch (_) {
        metadataError = 'Route grouping could not refresh. Exact route names remain available.';
        return patterns;
      }
    }

    try {
      final results = await Future.wait<Object>([
        widget.api.trips(date),
        metadata(),
      ]);
      if (!mounted || current != version) return;
      setState(() {
        trips = List<Trip>.of(results[0] as List<Trip>);
        patterns = results[1] as List<RoutePattern>;
        groupingError = metadataError;
        checked = DateTime.now();
        if (routeId != null && route == null) clearRoute();
        if (route != null) search.text = route!.name;
        if (variantId != null && variant == null) {
          variantId = null;
          departure = null;
        }
        if (departure != null &&
            !(variant?.departures.contains(departure) ?? false))
          departure = null;
      });
    } catch (e) {
      if (mounted && current == version) setState(() => error = e.toString());
    } finally {
      if (mounted && current == version) setState(() => loading = false);
    }
  }

  Future<void> chooseDate() async {
    final today = DateTime.parse(dhakaDate()), selected = DateTime.parse(date);
    final chosen = await showDatePicker(
      context: context,
      initialDate: selected.isBefore(today) ? today : selected,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      date = chosen.toIso8601String().substring(0, 10);
      trips = [];
      checked = null;
      clearRoute();
    });
    await reload();
  }

  Widget windowCard(Trip trip) => StudentFormCard(
    children: [
      Text(
        '$directionLabel · ${trip.route}',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      Text('${trip.bus} · Departure: ${trip.time} · $date'),
      StudentStatus(
        trip.json['bookingOpen'] is bool
            ? (trip.json['bookingOpen'] == true
                  ? 'Open at last check'
                  : 'Closed at last check')
            : 'Status unavailable',
      ),
      const Divider(),
      Text('Booking opens', style: Theme.of(context).textTheme.labelLarge),
      Text(bookingTimeLabel(trip.json['opensAt'])),
      Text('Booking closes', style: Theme.of(context).textTheme.labelLarge),
      Text(bookingTimeLabel(trip.json['closesAt'])),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final families = routes, selectedRoute = route, selectedVariant = variant;
    final matches = families
        .where(
          (r) =>
              r.name.toLowerCase().contains(search.text.trim().toLowerCase()),
        )
        .toList();
    final results =
        selectedVariant?.trips.where((t) => t.time == departure).toList() ??
        <Trip>[];
    final unknown = trips
        .where((t) => t.direction != 'inbound' && t.direction != 'outbound')
        .length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Booking Times'),
        actions: [
          IconButton(
            tooltip: 'Refresh booking times',
            onPressed: loading ? null : reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            const FeatureIntro(
              icon: Icons.schedule_rounded,
              title: 'Find your booking window',
              caption: 'Choose a date, travel direction, route and departure. All times are Bangladesh time (UTC+6).',
            ),
            StudentFormCard(
              children: [
                Text(
                  '1 · Travel date',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                OutlinedButton.icon(
                  onPressed: loading ? null : chooseDate,
                  icon: const Icon(Icons.calendar_month),
                  label: Text('Travel date: $date'),
                ),
              ],
            ),
            StudentFormCard(
              children: [
                Text(
                  '2 · Travel direction',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                SegmentedButton<String>(
                  emptySelectionAllowed: true,
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: 'inbound',
                      icon: Icon(Icons.school_outlined),
                      label: Text('To campus'),
                    ),
                    ButtonSegment(
                      value: 'outbound',
                      icon: Icon(Icons.home_outlined),
                      label: Text('From campus'),
                    ),
                  ],
                  selected: direction == null ? {} : {direction!},
                  onSelectionChanged: loading
                      ? null
                      : (v) {
                          FocusScope.of(context).unfocus();
                          setState(() {
                            direction = v.firstOrNull;
                            clearRoute();
                          });
                        },
                ),
                if (direction != null)
                  Text(
                    direction == 'inbound'
                        ? 'Stoppage → BRAC University'
                        : 'BRAC University → Route destination',
                  ),
              ],
            ),
            if (loading) const LinearProgressIndicator(),
            if (error != null) ...[
              StudentNotice(error!, error: true),
              if (trips.isNotEmpty)
                const Text(
                  'Previously loaded times are shown. Refresh to check the current status.',
                ),
              TextButton(
                onPressed: loading ? null : reload,
                child: const Text('Retry'),
              ),
            ],
            if (groupingError != null)
              StudentNotice(groupingError!, error: true),
            if (unknown > 0)
              Text(
                '$unknown trips have no declared travel direction and are excluded from these direction filters.',
              ),
            if (!loading && error == null && trips.isEmpty)
              const StudentEmptyState(
                icon: Icons.schedule_outlined,
                title: 'No trips for this date',
                caption: 'Choose another travel date or refresh the schedule.',
              ),
            if (direction != null && trips.isNotEmpty)
              StudentFormCard(
                children: [
                  Text(
                    '3 · $directionLabel route',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  TextField(
                    key: const Key('booking-times-route-search'),
                    controller: search,
                    readOnly: routeId != null,
                    decoration: InputDecoration(
                      labelText: 'Search route',
                      hintText: 'e.g. Mohammadpur',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Change route',
                              onPressed: () => setState(clearRoute),
                              icon: const Icon(Icons.close),
                            ),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  if (selectedRoute == null)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 180),
                      child: ListView(
                        shrinkWrap: true,
                        primary: false,
                        children: [
                          if (matches.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(
                                families.isEmpty
                                    ? 'No $directionLabel trips for this date.'
                                    : 'No matching routes.',
                              ),
                            ),
                          for (final family in matches)
                            Material(
                              color: Colors.transparent,
                              child: ListTile(
                                title: Text(family.name),
                                subtitle: Text(
                                  '$directionLabel · ${family.variants.length} variant(s)',
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: loading
                                    ? null
                                    : () {
                                        FocusScope.of(context).unfocus();
                                        setState(() {
                                          routeId = family.id;
                                          variantId = null;
                                          departure = null;
                                          search.text = family.name;
                                        });
                                      },
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (selectedRoute != null) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: ValueKey('variant:$direction:$routeId:$variantId'),
                      initialValue: variantId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: '4 · Route variant',
                      ),
                      hint: const Text('Choose A/B variant'),
                      items: [
                        for (final v in selectedRoute.variants)
                          DropdownMenuItem(value: v.id, child: Text(v.name)),
                      ],
                      onChanged: loading
                          ? null
                          : (v) => setState(() {
                              variantId = v;
                              departure = null;
                            }),
                    ),
                  ],
                  if (selectedVariant != null) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: ValueKey(
                        'departure:$direction:$variantId:$departure',
                      ),
                      initialValue: departure,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: '5 · Departure time',
                      ),
                      hint: const Text('Choose departure time'),
                      items: [
                        for (final t in selectedVariant.departures)
                          DropdownMenuItem(
                            value: t,
                            child: Text('$t · $directionLabel'),
                          ),
                      ],
                      onChanged: loading
                          ? null
                          : (v) => setState(() => departure = v),
                    ),
                  ],
                ],
              ),
            if (departure != null) ...[
              const SizedBox(height: 12),
              for (final trip in results) windowCard(trip),
            ],
            if (checked != null)
              Text(
                'Last checked: ${bookingTimeLabel(checked!.toUtc().toIso8601String())}',
              ),
            const SizedBox(height: 12),
            const StudentNotice(
              'Server-controlled booking times · Status refreshes every 30 seconds. Opening may be on the previous day. Final eligibility is checked by the server.',
            ),
          ],
        ),
      ),
    );
  }
}
