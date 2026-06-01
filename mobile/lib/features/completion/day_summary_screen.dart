import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../models/trip_models.dart';
import '../../shared/widgets/buttons.dart';
import '../../shared/widgets/simulated_map.dart';

class DaySummaryScreen extends StatelessWidget {
  final DaySummaryArgs args;

  const DaySummaryScreen({super.key, required this.args});

  double get _totalDistanceKm =>
      args.day.places.fold(0.0, (sum, p) => sum + (p.distanceKm ?? 0.0));

  int get _totalTimeSeconds =>
      args.day.places.fold(0, (sum, p) => sum + p.travelTimeSeconds);

  ItineraryDay? get _nextNonTransitDay {
    for (var i = args.dayIndex + 1; i < args.allDays.length; i++) {
      if (!args.allDays[i].isTransit) return args.allDays[i];
    }
    return null;
  }

  int get _nextDayIndex {
    for (var i = args.dayIndex + 1; i < args.allDays.length; i++) {
      if (!args.allDays[i].isTransit) return i;
    }
    return -1;
  }

  String _formatDistance(double km) {
    if (km == 0) return '—';
    return '${km.toStringAsFixed(1)} km';
  }

  String _formatDuration(int seconds) {
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    return h > 0 ? '${h}h ${m}m' : '${m}m';
  }

  @override
  Widget build(BuildContext context) {
    final day = args.day;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(
          'Day ${day.day} Complete!',
          style: Theme.of(context).textTheme.displayLarge?.copyWith(
                color: AppColors.success,
                fontSize: 26,
              ),
        ),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SimulatedMap(height: 200, borderRadius: BorderRadius.zero),
            const SizedBox(height: AppSpacing.lg),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppSpacing.screenMargin),
              child: Row(
                children: [
                  Expanded(
                      child: _buildMetricTile(
                          context, '${day.places.length}', 'Places Visited')),
                  const SizedBox(width: 12),
                  Expanded(
                      child: _buildMetricTile(
                          context, _formatDistance(_totalDistanceKm), 'Distance')),
                  const SizedBox(width: 12),
                  Expanded(
                      child: _buildMetricTile(
                          context, _formatDuration(_totalTimeSeconds), 'Travel Time')),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppSpacing.screenMargin),
              child: Text('Stops', style: Theme.of(context).textTheme.titleLarge),
            ),
            const SizedBox(height: 12),
            ...day.places.map((place) => _buildStopRow(context, place)),
            const SizedBox(height: 40),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.all(16),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.border, width: 1)),
        ),
        child: SafeArea(
          child: _nextNonTransitDay != null
              ? CustomButton(
                  text: 'Start Day ${_nextNonTransitDay!.day} →',
                  onPressed: () => context.push(
                    '/start-day',
                    extra: StartDayScreenArgs(
                      day: _nextNonTransitDay!,
                      dayIndex: _nextDayIndex,
                      allDays: args.allDays,
                      rootPlaceName: args.rootPlaceName,
                    ),
                  ),
                )
              : CustomButton(
                  text: 'Finish Trip',
                  variant: CustomButtonVariant.success,
                  onPressed: () => context.push('/final-completion'),
                ),
        ),
      ),
    );
  }

  Widget _buildMetricTile(BuildContext context, String value, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.btn),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  color: AppColors.primary,
                  fontFamily: 'DM Mono',
                  fontSize: 20,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelLarge,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildStopRow(BuildContext context, ItineraryPlace place) {
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.screenMargin, vertical: 8),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.check, color: AppColors.success, size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(place.name,
                style: Theme.of(context).textTheme.bodyLarge),
          ),
          if (place.distanceKm != null)
            Text(
              '${place.distanceKm!.toStringAsFixed(1)} km',
              style: Theme.of(context)
                  .textTheme
                  .labelLarge
                  ?.copyWith(color: AppColors.textMuted),
            ),
        ],
      ),
    );
  }
}
