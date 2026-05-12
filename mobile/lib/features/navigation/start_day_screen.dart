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

  ItineraryDay get _day => widget.args.day;

  Set<Marker> get _markers {
    final markers = <Marker>{};

    markers.add(Marker(
      markerId: const MarkerId('hub'),
      position: LatLng(_day.hubLatitude, _day.hubLongitude),
      icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
      infoWindow: InfoWindow(title: 'Base: ${_day.hubName}'),
    ));

    for (var i = 0; i < _day.places.length; i++) {
      final place = _day.places[i];
      markers.add(Marker(
        markerId: MarkerId(place.id),
        position: LatLng(place.latitude, place.longitude),
        infoWindow: InfoWindow(title: '${i + 1}. ${place.name}'),
      ));
    }

    return markers;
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
                  onPressed: () => context.push('/live-nav'),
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
        _buildPin('0', isHub: true),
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

    return Row(
      children: [
        _buildPin('$number'),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                place.name,
                style: Theme.of(context)
                    .textTheme
                    .bodyLarge
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Text(
                    timeLabel,
                    style: Theme.of(context)
                        .textTheme
                        .labelLarge
                        ?.copyWith(color: AppColors.textMuted),
                  ),
                  Text(
                    '  ·  $distLabel',
                    style: Theme.of(context)
                        .textTheme
                        .labelLarge
                        ?.copyWith(color: AppColors.textMuted),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPin(String label, {bool isHub = false}) {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: isHub ? AppColors.secondary : AppColors.primary,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: (isHub ? AppColors.secondary : AppColors.primary)
                .withValues(alpha: 0.3),
            blurRadius: 6,
            spreadRadius: 1,
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 11,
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
