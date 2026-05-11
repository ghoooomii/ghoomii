import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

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
    setState(() {
      _args = _args.copyWith(
        excludeIds: [..._args.excludeIds, placeId],
      );
    });
    await _regenerate();
  }

  Future<void> _openScopeScreen(ItineraryDay day) async {
    final result = await context.pushNamed(
      'place-scope',
      extra: PlaceScopeArgs(
        parentPlaceId: day.hubId,
        parentName: day.hubName,
        nodeKind: 'city',
        includeIds: List.of(_args.includeIds),
        excludeIds: List.of(_args.excludeIds),
      ),
    );
    if (result is PlaceScopeResult && mounted) {
      setState(() {
        _args = _args.copyWith(
          includeIds: result.includeIds,
          excludeIds: result.excludeIds,
        );
      });
      await _regenerate();
    }
  }

  Future<void> _openAddPlace() async {
    final result = await context.pushNamed<dynamic>('add-place');
    if (!mounted || result is! Map) return;
    final placeId = result['id'] as String?;
    if (placeId == null || placeId.isEmpty) return;
    setState(() {
      _args = _args.copyWith(includeIds: [..._args.includeIds, placeId]);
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
        title: Text(_args.rootPlaceName, style: Theme.of(context).textTheme.titleLarge),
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
                      AppSpacing.screenMargin, 12, AppSpacing.screenMargin, 0),
                  child: Text(
                    _error!,
                    style: Theme.of(context)
                        .textTheme
                        .bodyLarge
                        ?.copyWith(color: AppColors.danger),
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screenMargin, vertical: 16),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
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
                  },
                  childCount: days.length + (unscheduled.isNotEmpty ? 1 : 0),
                ),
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
          const Icon(Icons.airplanemode_active, color: AppColors.primary, size: 20),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Day ${day.day}',
                  style: Theme.of(context)
                      .textTheme
                      .labelLarge
                      ?.copyWith(color: AppColors.textMuted)),
              Text('Travel Day · ${day.hubName}',
                  style: Theme.of(context).textTheme.titleMedium),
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
            title: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => _openScopeScreen(day),
                    child: Text(
                      'Day ${day.day} · ${day.hubName}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            decoration: TextDecoration.underline,
                            decorationColor: AppColors.primary,
                            color: AppColors.primary,
                          ),
                    ),
                  ),
                ),
              ],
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
                borderRadius: BorderRadius.circular(AppRadius.btn)),
          ),
          if (isExpanded && day.tip != null)
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.lightbulb_outline,
                      size: 14, color: AppColors.textMuted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      day.tip!,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AppColors.textMuted,
                            fontStyle: FontStyle.italic,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          if (isExpanded && day.places.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, bottom: 16),
              child: Column(
                children: day.places.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final place = entry.value;
                  return GestureDetector(
                    onLongPress: () => _removePlace(place.id),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Row(
                        children: [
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
                              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              place.name,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyLarge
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
                    ),
                  );
                }).toList(),
              ),
            ),
          if (isExpanded && day.places.isEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, bottom: 8),
              child: Text(
                'No places scheduled for this day.',
                style: Theme.of(context)
                    .textTheme
                    .bodyLarge
                    ?.copyWith(color: AppColors.textMuted),
              ),
            ),
          if (isExpanded)
            _buildReturnToBaseRow(day.hubName),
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
                  style: Theme.of(context)
                      .textTheme
                      .labelLarge
                      ?.copyWith(color: AppColors.textMuted),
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
              title: Text(u.name,
                  style: Theme.of(context).textTheme.bodyLarge),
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
      child: Text(label,
          style: Theme.of(context)
              .textTheme
              .labelLarge
              ?.copyWith(color: fg, fontWeight: FontWeight.w600)),
    );
  }
}
