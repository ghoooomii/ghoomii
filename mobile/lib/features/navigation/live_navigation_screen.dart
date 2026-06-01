import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../models/trip_models.dart';
import '../../shared/widgets/buttons.dart';

class LiveNavigationScreen extends StatefulWidget {
  final LiveNavScreenArgs args;

  const LiveNavigationScreen({super.key, required this.args});

  @override
  State<LiveNavigationScreen> createState() => _LiveNavigationScreenState();
}

class _LiveNavigationScreenState extends State<LiveNavigationScreen> {
  GoogleMapController? _mapController;
  Set<Marker> _markers = {};
  int _currentStopIndex = 0;

  ItineraryDay get _day => widget.args.day;
  ItineraryPlace get _currentStop => _day.places[_currentStopIndex];

  @override
  void initState() {
    super.initState();
    _currentStopIndex = widget.args.initialStopIndex;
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
      final BitmapDescriptor icon;
      if (i < _currentStopIndex) {
        icon = await _drawCircleMarker('${i + 1}',
            fillColor: Colors.grey.shade400, textColor: Colors.white, outlined: false);
      } else if (i == _currentStopIndex) {
        icon = await _drawCircleMarker('${i + 1}',
            fillColor: AppColors.primary, textColor: Colors.white, outlined: false);
      } else {
        icon = await _drawCircleMarker('${i + 1}',
            fillColor: Colors.white, textColor: AppColors.textMuted, outlined: true, borderColor: AppColors.textMuted);
      }
      built.add(Marker(
        markerId: MarkerId(place.id),
        position: LatLng(place.latitude, place.longitude),
        icon: icon,
        infoWindow: InfoWindow(title: place.name),
      ));
    }

    if (mounted) setState(() => _markers = built);
  }

  Set<Polyline> get _polylines => {
        Polyline(
          polylineId: const PolylineId('route'),
          points: [
            LatLng(_day.hubLatitude, _day.hubLongitude),
            ..._day.places.map((p) => LatLng(p.latitude, p.longitude)),
          ],
          color: AppColors.primary.withValues(alpha: 0.4),
          width: 3,
          jointType: JointType.round,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
        ),
      };

  void _onMapCreated(GoogleMapController controller) {
    _mapController = controller;
    _fitCurrentSegment();
  }

  void _fitCurrentSegment() {
    final points = [
      LatLng(_day.hubLatitude, _day.hubLongitude),
      LatLng(_currentStop.latitude, _currentStop.longitude),
    ];

    double minLat = points.first.latitude, maxLat = points.first.latitude;
    double minLng = points.first.longitude, maxLng = points.first.longitude;
    for (final pt in points) {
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
        80.0,
      ),
    );
  }

  Future<void> _onArrived() async {
    final router = GoRouter.of(context);
    await router.push<void>(
      '/location-reached',
      extra: LocationReachedArgs(place: _currentStop),
    );
    if (!mounted) return;

    final next = _currentStopIndex + 1;
    if (next >= _day.places.length) {
      router.pushReplacement('/day-summary', extra: DaySummaryArgs(
        day: _day,
        dayIndex: widget.args.dayIndex,
        allDays: widget.args.allDays,
        rootPlaceName: widget.args.rootPlaceName,
      ));
      return;
    }

    setState(() => _currentStopIndex = next);
    await _buildMarkers();
    if (mounted) _fitCurrentSegment();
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
    final stop = _currentStop;
    final stopNumber = _currentStopIndex + 1;
    final total = _day.places.length;

    return Scaffold(
      body: Stack(
        children: [
          GoogleMap(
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
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: _buildInfoCard(context, stop, stopNumber, total),
            ),
          ),
          Positioned(
            bottom: 40,
            left: 20,
            child: FloatingActionButton(
              backgroundColor: Colors.white,
              onPressed: () => context.pop(),
              child: const Icon(Icons.close, color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.all(16),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: SafeArea(
          child: CustomButton(
            text: 'Arrived at ${stop.name} ✓',
            onPressed: _onArrived,
          ),
        ),
      ),
    );
  }

  Widget _buildInfoCard(
      BuildContext context, ItineraryPlace stop, int stopNumber, int total) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(color: Color(0x1A000000), blurRadius: 16, offset: Offset(0, 4)),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.navigation, color: AppColors.primary, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Stop $stopNumber of $total',
                  style: Theme.of(context)
                      .textTheme
                      .labelLarge
                      ?.copyWith(color: AppColors.textMuted),
                ),
                const SizedBox(height: 2),
                Text(
                  stop.name,
                  style: Theme.of(context).textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '~${_formatTime(stop.travelTimeSeconds)} from base',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.secondary,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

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

    canvas.drawCircle(center.translate(0, 2), radius + 1,
        Paint()..color = Colors.black.withValues(alpha: 0.18));
    canvas.drawCircle(center, radius, Paint()..color = fillColor);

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

    final pb = ui.ParagraphBuilder(ui.ParagraphStyle(
        textAlign: TextAlign.center, fontSize: 10, fontWeight: FontWeight.w700))
      ..pushStyle(ui.TextStyle(color: textColor, fontSize: 10, fontWeight: FontWeight.w700))
      ..addText(label);
    final para = pb.build()..layout(ui.ParagraphConstraints(width: size));
    canvas.drawParagraph(para, Offset(0, (size - para.height) / 2));

    final pic = recorder.endRecording();
    final img = await pic.toImage(size.toInt(), size.toInt());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.bytes(data!.buffer.asUint8List());
  }

  static Future<BitmapDescriptor> _drawDiamondMarker(
      String label, Color fillColor, Color textColor) async {
    const double size = 32;
    const double pad = 3;

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder, Rect.fromLTWH(0, 0, size, size));

    final shadowPath = Path()
      ..moveTo(size / 2, pad + 2)
      ..lineTo(size - pad, size / 2 + 2)
      ..lineTo(size / 2, size - pad + 2)
      ..lineTo(pad, size / 2 + 2)
      ..close();
    canvas.drawPath(shadowPath, Paint()..color = Colors.black.withValues(alpha: 0.18));

    final path = Path()
      ..moveTo(size / 2, pad)
      ..lineTo(size - pad, size / 2)
      ..lineTo(size / 2, size - pad)
      ..lineTo(pad, size / 2)
      ..close();
    canvas.drawPath(path, Paint()..color = fillColor);

    final pb = ui.ParagraphBuilder(ui.ParagraphStyle(
        textAlign: TextAlign.center, fontSize: 10, fontWeight: FontWeight.w700))
      ..pushStyle(ui.TextStyle(color: textColor, fontSize: 10, fontWeight: FontWeight.w700))
      ..addText(label);
    final para = pb.build()..layout(ui.ParagraphConstraints(width: size));
    canvas.drawParagraph(para, Offset(0, (size - para.height) / 2));

    final pic = recorder.endRecording();
    final img = await pic.toImage(size.toInt(), size.toInt());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.bytes(data!.buffer.asUint8List());
  }
}
