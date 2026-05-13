import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/api_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../models/trip_models.dart';
import '../../services/trip_service.dart';
import '../../shared/widgets/buttons.dart';

class ItineraryScreen extends StatefulWidget {
  final ItineraryScreenArgs args;

  const ItineraryScreen({super.key, required this.args});

  @override
  State<ItineraryScreen> createState() => _ItineraryScreenState();
}

class _ItineraryScreenState extends State<ItineraryScreen> {
  late ItineraryScreenArgs _args;
  final Set<int> _expandedDays = {1};
  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _args = widget.args;
  }

  Future<void> _regenerate() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final itinerary = await TripService.generateItinerary(
        rootPlaceId: _args.rootPlaceId,
        startPlaceId: _args.startPlaceId,
        startLatitude: _args.startLatitude,
        startLongitude: _args.startLongitude,
        days: _args.days,
        includeIds: _args.includeIds,
        excludeIds: _args.excludeIds,
      );
      if (!mounted) return;
      setState(() => _args = _args.copyWith(itinerary: itinerary));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _removePlace(String placeId) async {
    ItineraryPlace? removed;
    final newDays = _args.itinerary.days.map((day) {
      final newPlaces = day.places.where((p) => p.id != placeId).toList();
      if (newPlaces.length < day.places.length) {
        removed = day.places.firstWhere((p) => p.id == placeId);
      }
      return ItineraryDay(
        day: day.day,
        isTransit: day.isTransit,
        hubId: day.hubId,
        hubName: day.hubName,
        places: newPlaces,
      );
    }).toList();

    setState(() {
      _args = _args.copyWith(
        excludeIds: [..._args.excludeIds, placeId],
        itinerary: TripItinerary(
          days: newDays,
          unscheduled: [
            ..._args.itinerary.unscheduled,
            if (removed != null)
              UnscheduledPlace(
                id: placeId,
                name: removed!.name,
                reason: 'no_capacity',
              ),
          ],
        ),
      );
    });
  }

  void _showPlacePhoto(ItineraryPlace place) {
    if (place.googlePlaceId == null) return;
    final url = ApiConfig.placePhoto(place.googlePlaceId!);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => Container(
        decoration: const BoxDecoration(
          color: Colors.black,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white38,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                url,
                fit: BoxFit.cover,
                width: double.infinity,
                height: 260,
                errorBuilder: (context2, e, stack) => const SizedBox(
                  height: 260,
                  child: Center(
                    child: Icon(Icons.image_not_supported_outlined,
                        color: Colors.white38, size: 48),
                  ),
                ),
                loadingBuilder: (_, child, progress) => progress == null
                    ? child
                    : const SizedBox(
                        height: 260,
                        child: Center(
                          child: CircularProgressIndicator(color: Colors.white38),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
              child: Text(
                place.name,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _reorderPlaces(ItineraryDay day, int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex--;
    final places = List<ItineraryPlace>.from(day.places);
    final item = places.removeAt(oldIndex);
    places.insert(newIndex, item);

    final newDays = _args.itinerary.days.map((d) {
      if (d.day != day.day) return d;
      return ItineraryDay(
        day: d.day,
        isTransit: d.isTransit,
        hubId: d.hubId,
        hubName: d.hubName,
        places: places,
      );
    }).toList();

    setState(() {
      _args = _args.copyWith(
        itinerary: TripItinerary(
          days: newDays,
          unscheduled: _args.itinerary.unscheduled,
        ),
      );
    });
  }



  Future<void> _openAddPlace() async {
    final result = await context.pushNamed<dynamic>(
      'add-place',
      extra: _args.itinerary.unscheduled,
    );
    if (!mounted || result is! Map) return;
    final placeId = result['id'] as String?;
    if (placeId == null || placeId.isEmpty) return;
    // Preserve recommendations — backend omits excluded places from unscheduled,
    // so we restore them after regeneration.
    final preserved = _args.itinerary.unscheduled
        .where((u) => u.id != placeId)
        .toList();
    final unscheduledIds = preserved.map((u) => u.id);

    setState(() {
      _args = _args.copyWith(
        includeIds: [..._args.includeIds, placeId],
        excludeIds: [
          ..._args.excludeIds.where((id) => id != placeId),
          ...unscheduledIds,
        ],
      );
    });

    await _regenerate();

    if (!mounted) return;

    // Merge preserved recommendations back into the new itinerary's unscheduled list.
    setState(() {
      final current = _args.itinerary;
      final scheduledIds = current.days
          .expand((d) => d.places)
          .map((p) => p.id)
          .toSet();
      final merged = [
        ...current.unscheduled,
        ...preserved.where(
          (u) =>
              !scheduledIds.contains(u.id) &&
              !current.unscheduled.any((n) => n.id == u.id),
        ),
      ];
      _args = _args.copyWith(
        itinerary: TripItinerary(days: current.days, unscheduled: merged),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final days = _args.itinerary.days;
    final unscheduled = _args.itinerary.unscheduled;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
        title: Text(
          _args.rootPlaceName,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_outline),
            onPressed: _openAddPlace,
            tooltip: 'Add Place',
          ),
        ],
        backgroundColor: Colors.white,
        elevation: 0,
        bottom: _isLoading
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(minHeight: 2),
              )
            : null,
      ),
      body: RefreshIndicator(
        onRefresh: _regenerate,
        child: CustomScrollView(
          slivers: [
            if (_error != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenMargin,
                    12,
                    AppSpacing.screenMargin,
                    0,
                  ),
                  child: Text(
                    _error!,
                    style: Theme.of(
                      context,
                    ).textTheme.bodyLarge?.copyWith(color: AppColors.danger),
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screenMargin,
                vertical: 16,
              ),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  if (index < days.length) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: days[index].isTransit
                          ? _buildTransitDay(days[index])
                          : _buildDayCard(days[index]),
                    );
                  }
                  // Unscheduled section
                  if (unscheduled.isNotEmpty) {
                    return _buildUnscheduledSection(unscheduled);
                  }
                  return const SizedBox.shrink();
                }, childCount: days.length + (unscheduled.isNotEmpty ? 1 : 0)),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 80)),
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
          child: CustomButton(
            text: "Let's Go →",
            variant: CustomButtonVariant.success,
            onPressed: () => context.push('/start-day'),
          ),
        ),
      ),
    );
  }

  Widget _buildTransitDay(ItineraryDay day) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.btn),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.airplanemode_active,
            color: AppColors.primary,
            size: 20,
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Day ${day.day}',
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(color: AppColors.textMuted),
              ),
              Text(
                'Travel Day · ${day.hubName}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDayCard(ItineraryDay day) {
    final isExpanded = _expandedDays.contains(day.day);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.btn),
      ),
      child: Column(
        children: [
          ListTile(
            onTap: () {
              setState(() {
                if (isExpanded) {
                  _expandedDays.remove(day.day);
                } else {
                  _expandedDays.add(day.day);
                }
              });
            },
            title: Text(
              'Day ${day.day} · ${day.hubName}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            subtitle: Text(
              '${day.places.length} place${day.places.length == 1 ? '' : 's'}',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            trailing: Icon(
              isExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
              color: AppColors.textPrimary,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.btn),
            ),
          ),
          if (isExpanded && day.places.isNotEmpty)
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              onReorder: (oldIndex, newIndex) =>
                  _reorderPlaces(day, oldIndex, newIndex),
              itemCount: day.places.length,
              itemBuilder: (context, idx) {
                final place = day.places[idx];
                return Padding(
                  key: ValueKey(place.id),
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(
                    children: [
                      ReorderableDragStartListener(
                        index: idx,
                        child: const Icon(
                          Icons.drag_handle,
                          color: AppColors.textMuted,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 24,
                        height: 24,
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${idx + 1}',
                          style: Theme.of(context)
                              .textTheme
                              .labelLarge
                              ?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: GestureDetector(
                          onTap: place.googlePlaceId != null
                              ? () => _showPlacePhoto(place)
                              : null,
                          child: Text(
                            place.name,
                            style: Theme.of(context)
                                .textTheme
                                .bodyLarge
                                ?.copyWith(fontWeight: FontWeight.w500),
                          ),
                        ),
                      ),
                      _buildTierBadge(place.tier),
                      const SizedBox(width: 8),
                      ActionIconButton(
                        icon: Icons.remove,
                        onPressed: () => _removePlace(place.id),
                        isDestructive: true,
                      ),
                    ],
                  ),
                );
              },
            ),
          if (isExpanded && day.places.isEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, bottom: 8),
              child: Text(
                'No places scheduled for this day.',
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge?.copyWith(color: AppColors.textMuted),
              ),
            ),
          if (isExpanded) _buildReturnToBaseRow(day.hubName),
        ],
      ),
    );
  }

  Widget _buildReturnToBaseRow(String hubName) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Row(
        children: [
          const Icon(Icons.bed_outlined, size: 18, color: AppColors.textMuted),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Return to $hubName',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: AppColors.textMuted,
                  ),
                ),
                Text(
                  'End of Day · Rest & Recharge',
                  style: Theme.of(
                    context,
                  ).textTheme.labelLarge?.copyWith(color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ],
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
        border: Border.all(color: AppColors.primary),
      ),
      child: Text(
        'T$tier',
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: isT2 ? Colors.white : AppColors.primary,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildUnscheduledSection(List<UnscheduledPlace> unscheduled) {
    return ExpansionTile(
      title: Text(
        'Unscheduled (${unscheduled.length})',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      children: unscheduled
          .map(
            (u) => ListTile(
              dense: true,
              title: Text(u.name, style: Theme.of(context).textTheme.bodyLarge),
              trailing: _buildReasonChip(u.reason),
            ),
          )
          .toList(),
    );
  }

  Widget _buildReasonChip(String reason) {
    late String label;
    late Color bg;
    late Color fg;

    switch (reason) {
      case 'no_capacity':
        label = 'Day Full';
        bg = AppColors.surface;
        fg = AppColors.textMuted;
        break;
      case 'unreachable':
        label = 'Unreachable';
        bg = AppColors.dangerBg;
        fg = AppColors.danger;
        break;
      case 'excluded':
        label = 'Excluded';
        bg = AppColors.surface;
        fg = AppColors.textSecondary;
        break;
      default:
        label = reason;
        bg = AppColors.surface;
        fg = AppColors.textSecondary;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: fg,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
