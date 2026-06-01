import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../models/trip_models.dart';
import '../../shared/widgets/buttons.dart';

class StartDayScreen extends StatefulWidget {
  final StartDayScreenArgs args;

  const StartDayScreen({super.key, required this.args});

  @override
  State<StartDayScreen> createState() => _StartDayScreenState();
}

class _StartDayScreenState extends State<StartDayScreen> {
  GoogleMapController? _mapController;
  Set<Marker> _markers = {};

  ItineraryDay get _day => widget.args.day;

  @override
  void initState() {
    super.initState();
    _buildMarkers();
  }

  Future<void> _buildMarkers() async {
    final built = <Marker>{};

    final hubIcon = await _drawDiamondMarker('H', AppColors.primary, Colors.white);
    built.add(Marker(
      markerId: const MarkerId('hub'),
      position: LatLng(_day.hubLatitude, _day.hubLongitude),
      icon: hubIcon,
      infoWindow: InfoWindow(title: 'Base: ${_day.hubName}'),
    ));

    for (var i = 0; i < _day.places.length; i++) {
      final place = _day.places[i];
      final isT2 = place.tier == 2;
      final icon = isT2
          ? await _drawCircleMarker(
              '${i + 1}',
              fillColor: AppColors.primary,
              textColor: Colors.white,
              outlined: false,
            )
          : await _drawCircleMarker(
              '${i + 1}',
              fillColor: Colors.white,
              textColor: AppColors.secondary,
              outlined: true,
              borderColor: AppColors.secondary,
            );

      built.add(Marker(
        markerId: MarkerId(place.id),
        position: LatLng(place.latitude, place.longitude),
        icon: icon,
        infoWindow: InfoWindow(title: '${i + 1}. ${place.name}'),
      ));
    }

    if (mounted) setState(() => _markers = built);
  }

  // Solid or outlined circle — used for T2 (solid) and T3 (outlined)
  static Future<BitmapDescriptor> _drawCircleMarker(
    String label, {
    required Color fillColor,
    required Color textColor,
    required bool outlined,
    Color borderColor = AppColors.primary,
  }) async {
    const double size = 32;
    const double radius = 13;
    const double strokeWidth = 2.5;

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder, Rect.fromLTWH(0, 0, size, size));
    final center = Offset(size / 2, size / 2);

    // Shadow
    canvas.drawCircle(
      center.translate(0, 2),
      radius + 1,
      Paint()..color = Colors.black.withValues(alpha: 0.18),
    );

    // Fill
    canvas.drawCircle(center, radius, Paint()..color = fillColor);

    // Border for outlined style (T3)
    if (outlined) {
      canvas.drawCircle(
        center,
        radius - strokeWidth / 2,
        Paint()
          ..color = borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth,
      );
    }

    // Number label
    final pb = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        textAlign: TextAlign.center,
        fontSize: 10,
        fontWeight: FontWeight.w700,
      ),
    )
      ..pushStyle(ui.TextStyle(
        color: textColor,
        fontSize: 10,
        fontWeight: FontWeight.w700,
      ))
      ..addText(label);
    final para = pb.build()..layout(ui.ParagraphConstraints(width: size));
    canvas.drawParagraph(para, Offset(0, (size - para.height) / 2));

    final pic = recorder.endRecording();
    final img = await pic.toImage(size.toInt(), size.toInt());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.bytes(data!.buffer.asUint8List());
  }

  // Diamond shape — used for hub
  static Future<BitmapDescriptor> _drawDiamondMarker(
    String label,
    Color fillColor,
    Color textColor,
  ) async {
    const double size = 32;
    const double pad = 3;

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder, Rect.fromLTWH(0, 0, size, size));

    // Shadow
    final shadowPath = Path()
      ..moveTo(size / 2, pad + 2)
      ..lineTo(size - pad, size / 2 + 2)
      ..lineTo(size / 2, size - pad + 2)
      ..lineTo(pad, size / 2 + 2)
      ..close();
    canvas.drawPath(shadowPath, Paint()..color = Colors.black.withValues(alpha: 0.18));

    // Diamond
    final path = Path()
      ..moveTo(size / 2, pad)
      ..lineTo(size - pad, size / 2)
      ..lineTo(size / 2, size - pad)
      ..lineTo(pad, size / 2)
      ..close();
    canvas.drawPath(path, Paint()..color = fillColor);

    // Label
    final pb = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        textAlign: TextAlign.center,
        fontSize: 10,
        fontWeight: FontWeight.w700,
      ),
    )
      ..pushStyle(ui.TextStyle(
        color: textColor,
        fontSize: 10,
        fontWeight: FontWeight.w700,
      ))
      ..addText(label);
    final para = pb.build()..layout(ui.ParagraphConstraints(width: size));
    canvas.drawParagraph(para, Offset(0, (size - para.height) / 2));

    final pic = recorder.endRecording();
    final img = await pic.toImage(size.toInt(), size.toInt());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.bytes(data!.buffer.asUint8List());
  }

  Set<Polyline> get _polylines {
    final List<LatLng> points = [
      LatLng(_day.hubLatitude, _day.hubLongitude),
    ];
    for (final place in _day.places) {
      points.add(LatLng(place.latitude, place.longitude));
    }
    return {
      Polyline(
        polylineId: const PolylineId('route'),
        points: points,
        color: AppColors.primary,
        width: 4,
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      ),
    };
  }

  void _onMapCreated(GoogleMapController controller) {
    _mapController = controller;
    _fitBounds();
  }

  void _fitBounds() {
    final allPoints = [
      LatLng(_day.hubLatitude, _day.hubLongitude),
      ..._day.places.map((p) => LatLng(p.latitude, p.longitude)),
    ];
    if (allPoints.length < 2) return;

    double minLat = allPoints.first.latitude;
    double maxLat = allPoints.first.latitude;
    double minLng = allPoints.first.longitude;
    double maxLng = allPoints.first.longitude;

    for (final pt in allPoints) {
      if (pt.latitude < minLat) minLat = pt.latitude;
      if (pt.latitude > maxLat) maxLat = pt.latitude;
      if (pt.longitude < minLng) minLng = pt.longitude;
      if (pt.longitude > maxLng) maxLng = pt.longitude;
    }

    _mapController?.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(minLat, minLng),
          northeast: LatLng(maxLat, maxLng),
        ),
        60.0,
      ),
    );
  }

  String _formatTime(int seconds) {
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    return h > 0 ? '${h}h ${m}m' : '${m}m';
  }

  @override
  void dispose() {
    _mapController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
        title: Text(
          'Day ${_day.day} — ${_day.hubName}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: Column(
        children: [
          SizedBox(
            height: MediaQuery.of(context).size.height * 0.45,
            child: GoogleMap(
              initialCameraPosition: CameraPosition(
                target: LatLng(_day.hubLatitude, _day.hubLongitude),
                zoom: 11.0,
              ),
              markers: _markers,
              polylines: _polylines,
              onMapCreated: _onMapCreated,
              myLocationButtonEnabled: false,
              zoomControlsEnabled: false,
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screenMargin,
                vertical: 16,
              ),
              children: [
                _buildHubRow(),
                _buildDivider(),
                ..._buildPlaceRows(),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.all(16),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.border, width: 1)),
        ),
        child: SafeArea(
          child: Row(
            children: [
              Expanded(
                child: CustomButton(
                  text: 'Customize',
                  variant: CustomButtonVariant.secondary,
                  onPressed: () {},
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: CustomButton(
                  text: 'Start →',
                  onPressed: () => context.push('/live-nav', extra: LiveNavScreenArgs(
                        day: _day,
                        dayIndex: widget.args.dayIndex,
                        allDays: widget.args.allDays,
                        rootPlaceName: widget.args.rootPlaceName,
                      )),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHubRow() {
    return Row(
      children: [
        _buildStopPin('H', isHub: true),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Base: ${_day.hubName}',
                style: Theme.of(context)
                    .textTheme
                    .bodyLarge
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              Text(
                'Starting point',
                style: Theme.of(context)
                    .textTheme
                    .labelLarge
                    ?.copyWith(color: AppColors.textMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildPlaceRows() {
    final rows = <Widget>[];
    for (var i = 0; i < _day.places.length; i++) {
      final place = _day.places[i];
      rows.add(_buildPlaceRow(i + 1, place));
      if (i < _day.places.length - 1) rows.add(_buildDivider());
    }
    return rows;
  }

  Widget _buildPlaceRow(int number, ItineraryPlace place) {
    final timeLabel = _formatTime(place.travelTimeSeconds);
    final distLabel = place.distanceKm != null
        ? '${place.distanceKm!.toStringAsFixed(1)} km'
        : '—';
    final isT2 = place.tier == 2;

    return Row(
      children: [
        _buildStopPin('$number', isT2: isT2),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      place.name,
                      style: Theme.of(context)
                          .textTheme
                          .bodyLarge
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  _buildTierBadge(place.tier),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '$timeLabel  ·  $distLabel',
                style: Theme.of(context)
                    .textTheme
                    .labelLarge
                    ?.copyWith(color: AppColors.textMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // Small in-list pin — matches the map marker style
  Widget _buildStopPin(String label, {bool isHub = false, bool isT2 = true}) {
    final bg = isHub
        ? AppColors.primary
        : isT2
            ? AppColors.primary
            : Colors.white;
    final fg = isHub
        ? Colors.white
        : isT2
            ? Colors.white
            : AppColors.secondary;
    final border = (!isHub && !isT2) ? AppColors.secondary : Colors.transparent;

    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: bg,
        shape: isHub ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: isHub ? BorderRadius.circular(4) : null,
        border: Border.all(color: border, width: 2),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.2),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: fg,
              fontWeight: FontWeight.w700,
              fontSize: 11,
            ),
      ),
    );
  }

  Widget _buildTierBadge(int tier) {
    final isT2 = tier == 2;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: isT2 ? AppColors.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(
          color: isT2 ? AppColors.primary : AppColors.secondary,
        ),
      ),
      child: Text(
        'T$tier',
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: isT2 ? Colors.white : AppColors.secondary,
              fontWeight: FontWeight.bold,
            ),
      ),
    );
  }

  Widget _buildDivider() {
    return Padding(
      padding: const EdgeInsets.only(left: 13, top: 4, bottom: 4),
      child: SizedBox(
        height: 20,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Container(width: 2, height: 20, color: AppColors.border),
        ),
      ),
    );
  }
}
