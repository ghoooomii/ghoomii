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

  ItineraryDay? get _firstNonTransitDay =>
      _args.itinerary.days.where((d) => !d.isTransit).firstOrNull;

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
        hubLatitude: day.hubLatitude,
        hubLongitude: day.hubLongitude,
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
        hubLatitude: d.hubLatitude,
        hubLongitude: d.hubLongitude,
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
    final result = await context.pushNamed<dynamic>('add-place');
    if (!mounted || result is! Map) return;
    final placeId = result['id'] as String?;
    if (placeId == null || placeId.isEmpty) return;

    setState(() {
      _args = _args.copyWith(
        includeIds: [..._args.includeIds, placeId],
        excludeIds: _args.excludeIds.where((id) => id != placeId).toList(),
      );
    });

    await _regenerate();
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
        actions: const [],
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
          child: Row(
            children: [
              Expanded(
                child: CustomButton(
                  text: '+ Add Place',
                  variant: CustomButtonVariant.secondary,
                  onPressed: _openAddPlace,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: CustomButton(
                  text: "Let's Go →",
                  variant: CustomButtonVariant.success,
                  onPressed: _firstNonTransitDay == null
                      ? null
                      : () {
                          final idx = _args.itinerary.days.indexOf(_firstNonTransitDay!);
                          context.pushNamed(
                            'start-day',
                            extra: StartDayScreenArgs(
                              day: _firstNonTransitDay!,
                              dayIndex: idx,
                              allDays: _args.itinerary.days,
                              rootPlaceName: _args.rootPlaceName,
                            ),
                          );
                        },
                ),
              ),
            ],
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
          if (isExpanded && day.places.any((p) => p.photoReference != null))
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: _PhotoCarousel(
                items: day.places
                    .where((p) => p.photoReference != null)
                    .map(
                      (p) => (name: p.name, photoReference: p.photoReference!),
                    )
                    .toList(),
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
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          place.name,
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(fontWeight: FontWeight.w500),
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
    final photoItems = unscheduled
        .where((u) => u.photoReference != null)
        .map((u) => (name: u.name, photoReference: u.photoReference!))
        .toList();

    return ExpansionTile(
      title: Text(
        'Recommended Places (${unscheduled.length})',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      children: [
        if (photoItems.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: _PhotoCarousel(items: photoItems),
          ),
        ...unscheduled.map(
          (u) => ListTile(
            dense: true,
            title: Text(u.name, style: Theme.of(context).textTheme.bodyLarge),
            trailing: IconButton(
              icon: const Icon(
                Icons.add_circle_outline,
                color: AppColors.primary,
              ),
              onPressed: () async {
                setState(() {
                  _args = _args.copyWith(
                    includeIds: [..._args.includeIds, u.id],
                    excludeIds: _args.excludeIds
                        .where((id) => id != u.id)
                        .toList(),
                  );
                });
                await _regenerate();
              },
            ),
          ),
        ),
      ],
    );
  }
}

typedef _PhotoItem = ({String name, String photoReference});

class _PhotoCarousel extends StatefulWidget {
  final List<_PhotoItem> items;

  const _PhotoCarousel({required this.items});

  @override
  State<_PhotoCarousel> createState() => _PhotoCarouselState();
}

class _PhotoCarouselState extends State<_PhotoCarousel> {
  late final PageController _controller;
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _controller = PageController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (items.isEmpty) return const SizedBox.shrink();

    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            height: 200,
            child: PageView.builder(
              controller: _controller,
              itemCount: items.length,
              onPageChanged: (i) => setState(() => _currentPage = i),
              itemBuilder: (context, index) {
                final item = items[index];
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.network(
                      ApiConfig.placePhoto(item.photoReference),
                      fit: BoxFit.cover,
                      errorBuilder: (context2, err, stack) => Container(
                        color: AppColors.surface,
                        child: const Center(
                          child: Icon(
                            Icons.image_not_supported_outlined,
                            color: AppColors.textMuted,
                            size: 36,
                          ),
                        ),
                      ),
                      loadingBuilder: (_, child, progress) => progress == null
                          ? child
                          : Container(
                              color: AppColors.surface,
                              child: const Center(
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                    ),
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(12, 24, 12, 10),
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [Colors.black87, Colors.transparent],
                          ),
                        ),
                        child: Text(
                          item.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        if (items.length > 1) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(items.length, (i) {
              final isActive = i == _currentPage;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: isActive ? 16 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: isActive ? AppColors.primary : AppColors.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              );
            }),
          ),
        ],
        const SizedBox(height: 8),
      ],
    );
  }
}
