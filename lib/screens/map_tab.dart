import 'dart:async';
import 'dart:math';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/device.dart';
import '../data/report_events.dart';
import '../data/session.dart';
import '../data/settings.dart';
import '../texts/texts.dart';
import '../widgets/map_tiles.dart';
import '../widgets/messages.dart';
import '../widgets/pin_card.dart';
import '../widgets/pin_groups.dart';
import '../widgets/problem.dart';
import '../widgets/status_mark.dart';
import 'report_screen.dart';

typedef _Area = ({double south, double west, double north, double east});

/// The reports on a map, at first those that are still open.
class MapTab extends StatefulWidget {
  const MapTab({super.key});

  @override
  State<MapTab> createState() => _MapTabState();
}

class _MapTabState extends State<MapTab> {
  static const _maxZoom = 18;
  static const _pinSize = 48.0;
  static const _padding = EdgeInsets.all(12);

  /// The statuses to choose from. Rejected reports are not on the map.
  static const _statuses = {ReportStatus.pending, ReportStatus.inProgress, ReportStatus.resolved};

  /// Malaysia, where the map starts if the phone was never found and the server is for no area.
  static final _country = LatLngBounds(const LatLng(0.8, 99.6), const LatLng(7.4, 119.3));

  /// The server gives no more than this.
  static const _maxPins = 1000;

  /// How long the map has to be still before it asks for the pins.
  static const _still = Duration(milliseconds: 300);

  /// Where the user is only moves the map while they are still about to look at it.
  static const _soon = Duration(seconds: 10);

  late final ReportEvents _events = context.read();
  final _map = MapController();
  Timer? _wait;

  /// The statuses that the user doesn't want to see.
  final _hidden = {ReportStatus.resolved};
  List<ReportPin>? _pins;
  List<PinGroup> _groups = const [];
  int? _groupedAt;

  /// What the last request was for.
  _Area? _area;
  Object? _error;
  bool _loading = false;
  int _asked = 0;

  /// Counts how often the network came back. The pictures that failed meanwhile load again then.
  int _back = 0;

  LatLng? _me;
  bool _locating = false;
  bool _touched = false;

  @override
  void initState() {
    super.initState();
    _events.addListener(_reportChanged);
  }

  @override
  void dispose() {
    _events.removeListener(_reportChanged);
    _wait?.cancel();
    _map.dispose();
    super.dispose();
  }

  void _ready() {
    if (!mounted) return;
    // If the phone knows its place at once, this asks only for the pins there.
    _loadSoon();
    if (context.read<Settings>().lastPlace == null) _showArea();
    _locate(asked: false);
  }

  /// Goes to the area that the server is for, if it has one.
  Future<void> _showArea() async {
    final Area? area;
    try {
      area = (await context.read<Session>().client.about()).area;
    } on Exception {
      // Nobody asked.
      return;
    }
    if (area == null || !mounted || _touched || _me != null) return;
    final Area(:south, :west, :north, :east) = area;
    _map.fitCamera(
      CameraFit.coordinates(
        // It may lie across the date line.
        coordinates: [LatLng(south, west), LatLng(north, west <= east ? east : east + 360)],
        padding: _padding,
      ),
    );
  }

  void _show(ReportStatus status, {required bool on}) {
    setState(() {
      on ? _hidden.remove(status) : _hidden.add(status);
      _group();
    });
    _load();
  }

  void _moved(MapEvent event) {
    _touched |= switch (event.source) {
      MapEventSource.mapController ||
      MapEventSource.fitCamera ||
      MapEventSource.nonRotatedSizeChange => false,
      _ => true,
    };
    if (_groupedAt != null && _groupedAt != event.camera.zoom.floor()) setState(_group);
    _loadSoon();
  }

  void _zoom(double steps) {
    _touched = true;
    _map.move(_map.camera.center, _map.camera.zoom + steps);
  }

  void _loadSoon() {
    _wait?.cancel();
    _wait = Timer(_still, () {
      if (_visible() != _area || _error != null) _load();
    });
  }

  /// What is in view. East of the date line, it goes from 170 to -170.
  _Area _visible() {
    final bounds = _map.camera.visibleBounds;
    final whole = bounds.longitudeWidth >= 360;
    double turn(double longitude) => (longitude + 180) % 360 - 180;
    return (
      south: bounds.south,
      west: whole ? -180 : turn(bounds.longitudeCenter - bounds.longitudeWidth / 2),
      north: bounds.north,
      east: whole ? 180 : turn(bounds.longitudeCenter + bounds.longitudeWidth / 2),
    );
  }

  void _reportChanged() {
    if (_events.hasNewStatus) _load();
  }

  Future<void> _load() async {
    _wait?.cancel();
    final asked = ++_asked;
    final area = _area = _visible();
    setState(() => _loading = true);
    try {
      final pins = await context.read<Session>().client.pins(
        south: area.south,
        west: area.west,
        north: area.north,
        east: area.east,
        // With all of them on, also one that this version does not know.
        status: _hidden.isEmpty ? null : _statuses.difference(_hidden),
      );
      if (!mounted || asked != _asked) return;
      setState(() {
        // In an order that stays, or the groups would change with every new report.
        _pins = pins..sort((a, b) => a.id.compareTo(b.id));
        if (_error is OfflineException) _back++;
        _error = null;
        _loading = false;
        _group();
      });
    } on Exception catch (error) {
      if (!mounted || asked != _asked) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void _group() {
    final zoom = _map.camera.zoom.floor();
    _groupedAt = zoom;
    // Until the server has answered, there may be some that the user has just turned off.
    final pins = [...?_pins?.where((pin) => !_hidden.contains(pin.status))];
    _groups = groupPins(pins, zoom: zoom, size: _pinSize);
  }

  Future<void> _locate({required bool asked}) async {
    setState(() => _locating = true);
    try {
      final found = context.read<Device>().locate();
      final place = await (asked ? found : found.timeout(_soon));
      if (!mounted) return;
      context.read<Settings>().lastPlace = place;
      setState(() => _me = place);
      if (asked || !_touched) _map.move(place, max(_map.camera.zoom, 15));
    } on TimeoutException {
      // Nobody asked.
    } on NoPlaceException catch (error) {
      if (!asked || !mounted) return;
      final NoPlaceException(:reason) = error;
      final device = context.read<Device>();
      showMessage(
        context,
        reason.message(context.texts),
        isError: true,
        action: reason != NoPlace.notFound && device.hasSettings
            ? SnackBarAction(
                label: context.texts.openSettings,
                textColor: Theme.of(context).colorScheme.onErrorContainer,
                onPressed: () => device.openSettings(reason),
              )
            : null,
      );
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  /// Goes closer until the pins of a group come apart. If they never do, it shows them one by one.
  Future<void> _open(PinGroup group) async {
    _touched = true;
    if (groupPins(group.pins, zoom: _maxZoom, size: _pinSize).length > 1) {
      final fit = CameraFit.coordinates(
        coordinates: [for (final pin in group.pins) PinGroup.placeOf(pin)],
        padding: const EdgeInsets.all(_pinSize),
      ).fit(_map.camera);
      final closer = _map.camera.zoom.floor() + 1;
      _map.move(fit.center, fit.zoom.clamp(closer, _maxZoom).toDouble());
      return;
    }
    final report = await showPinCard(context, group.pins);
    if (report == null || !mounted) return;
    await Navigator.push(context, ReportScreen.route(report.id, report: report));
  }

  @override
  Widget build(BuildContext context) {
    final lastPlace = context.read<Settings>().lastPlace;
    return Scaffold(
      appBar: AppBar(title: Text(context.texts.map)),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                ZoomKeys(
                  onZoom: _zoom,
                  child: FlutterMap(
                    mapController: _map,
                    options: MapOptions(
                      initialCenter: lastPlace ?? _country.center,
                      initialZoom: lastPlace == null ? 5 : 14,
                      initialCameraFit: lastPlace == null
                          ? CameraFit.bounds(bounds: _country, padding: _padding)
                          : null,
                      minZoom: 3,
                      maxZoom: _maxZoom.toDouble(),
                      interactionOptions: const InteractionOptions(
                        // Turned by accident, there would be no way to get it straight again.
                        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                        // Or it would show that it has the keyboard to who only uses a mouse.
                        keyboardOptions: KeyboardOptions(autofocus: false),
                      ),
                      onMapReady: _ready,
                      onMapEvent: _moved,
                    ),
                    children: [
                      MapTiles(key: ValueKey(_back)),
                      if (_me case final me?)
                        MarkerLayer(
                          markers: [Marker(point: me, width: 24, height: 24, child: const _Me())],
                        ),
                      // One for all pins: what lights up when the keyboard is on one.
                      Material(
                        type: MaterialType.transparency,
                        child: MarkerLayer(
                          markers: [
                            for (final group in _groups)
                              Marker(
                                key: ValueKey(group.pins.first.id),
                                point: group.place,
                                width: _pinSize,
                                height: _pinSize,
                                child: _Pin(group, onTap: () => _open(group)),
                              ),
                          ],
                        ),
                      ),
                      const MapCredit(),
                    ],
                  ),
                ),
                if (_loading) const Align(alignment: Alignment.topCenter, child: _Progress()),
                Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: SingleChildScrollView(child: _news()),
                    ),
                  ),
                ),
                Positioned(
                  right: 12,
                  bottom: 48,
                  child: FloatingActionButton.small(
                    heroTag: null,
                    tooltip: context.texts.myLocation,
                    onPressed: _locating ? null : () => _locate(asked: true),
                    child: _locating
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location),
                  ),
                ),
              ],
            ),
          ),
          _Filters(
            shown: _statuses.difference(_hidden),
            hasOther: _pins?.any((pin) => pin.status == ReportStatus.other) ?? false,
            onChanged: _show,
          ),
        ],
      ),
    );
  }

  /// What is to say about the pins, if there is anything.
  Widget? _news() {
    if (_error case final error?) return ProblemLine(error, onRetry: _loading ? null : _load);
    final count = _pins?.length;
    if (count == 0 && !_loading) {
      return _Note(
        _hidden.isEmpty
            ? context.texts.nothingReportedHere
            : context.texts.nothingHereThatIs(_statuses.difference(_hidden)),
      );
    }
    if (count == _maxPins) return _Note(context.texts.onlyNewestOnMap(_maxPins));
    return null;
  }
}

class _Pin extends StatelessWidget {
  const _Pin(this.group, {required this.onTap});

  final PinGroup group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final count = group.pins.length;
    final status = group.pins.first.status;
    return Semantics(
      container: true,
      button: true,
      label: count == 1 ? context.texts.reportOnMap(status) : context.texts.reportsOnMap(count),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        // Around the sign, so it has to be strong.
        focusColor: colors.primary,
        child: Center(
          // The ring keeps it apart from the map and from its neighbors.
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surface,
              shape: BoxShape.circle,
              boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 3)],
            ),
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: ExcludeSemantics(
                child: count == 1 ? StatusMark(status, size: 28) : _Count(count),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.count);

  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: 40,
      height: 40,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(color: colors.inverseSurface, shape: BoxShape.circle),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '$count',
          style: TextStyle(color: colors.onInverseSurface, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// Where the user is.
class _Me extends StatelessWidget {
  const _Me();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      label: context.texts.youAreHere,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.primary,
          shape: BoxShape.circle,
          border: Border.all(color: colors.surface, width: 4),
          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 3)],
        ),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress();

  @override
  Widget build(BuildContext context) => const LinearProgressIndicator(minHeight: 3);
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Material(
      color: Theme.of(context).colorScheme.surface,
      elevation: 1,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text(text, textAlign: TextAlign.center),
      ),
    ),
  );
}

/// Which reports are on the map, and what the signs there mean.
class _Filters extends StatelessWidget {
  const _Filters({required this.shown, required this.hasOther, required this.onChanged});

  final Set<ReportStatus> shown;

  /// Whether there is a pin with a status that this version does not know.
  final bool hasOther;
  final void Function(ReportStatus status, {required bool on}) onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final status in _MapTabState._statuses)
          if (shown.contains(status) case final isOn)
            FilterChip(
              avatar: Opacity(opacity: isOn ? 1 : 0.4, child: StatusMark(status)),
              // So that all fit next to each other on a small phone.
              labelPadding: const EdgeInsets.symmetric(horizontal: 4),
              label: Text(context.texts.status(status)),
              // It would cover the sign.
              showCheckmark: false,
              selected: isOn,
              onSelected: (on) {
                // One stays on, or there would be nothing to see.
                if (on || shown.length > 1) onChanged(status, on: on);
              },
            ),
        if (hasOther) ...[
          const StatusMark(ReportStatus.other),
          Text(context.texts.status(ReportStatus.other)),
        ],
      ],
    ),
  );
}
