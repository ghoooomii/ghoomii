import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../models/trip_models.dart';
import '../../services/location_service.dart';
import '../../services/trip_service.dart';
import '../../shared/widgets/buttons.dart';
import '../../shared/widgets/simulated_map.dart';

class TripSetupScreen extends StatefulWidget {
  final Map<String, dynamic> place;

  const TripSetupScreen({super.key, required this.place});

  @override
  State<TripSetupScreen> createState() => _TripSetupScreenState();
}

class _TripSetupScreenState extends State<TripSetupScreen> {
  int _days = 5;
  late final TextEditingController _startController;
  late String _startPlaceId;

  List<Map<String, dynamic>> _suggestions = [];
  Timer? _debounce;
  bool _showSuggestions = false;

  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _startController = TextEditingController(text: widget.place['name']?.toString() ?? '');
    _startPlaceId = widget.place['id']?.toString() ?? '';
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _startController.dispose();
    super.dispose();
  }

  void _onStartChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _searchStart(text));
  }

  Future<void> _searchStart(String query) async {
    if (query.length < 2) {
      setState(() {
        _suggestions = [];
        _showSuggestions = false;
      });
      return;
    }
    try {
      final results = await LocationService.autocomplete(query);
      if (!mounted) return;
      setState(() {
        _suggestions = results;
        _showSuggestions = results.isNotEmpty;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _suggestions = [];
        _showSuggestions = false;
      });
    }
  }

  Future<void> _onSuggestionTap(Map<String, dynamic> suggestion) async {
    setState(() => _showSuggestions = false);
    try {
      final results = await LocationService.searchPlaces(
        placeId: suggestion['place_id']?.toString(),
        query: suggestion['name']?.toString(),
      );
      if (!mounted || results.isEmpty) return;
      setState(() {
        _startController.text = results[0]['name']?.toString() ?? '';
        _startPlaceId = results[0]['id']?.toString() ?? '';
      });
    } catch (_) {}
  }

  Future<void> _generate() async {
    if (_startPlaceId.isEmpty) {
      setState(() => _error = 'Please select a valid start location.');
      return;
    }
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final itinerary = await TripService.generateItinerary(
        rootPlaceId: widget.place['id']?.toString() ?? '',
        startPlaceId: _startPlaceId,
        days: _days,
      );
      if (!mounted) return;
      context.pushNamed(
        'itinerary',
        extra: ItineraryScreenArgs(
          rootPlaceId: widget.place['id']?.toString() ?? '',
          startPlaceId: _startPlaceId,
          rootPlaceName: widget.place['name']?.toString() ?? '',
          days: _days,
          includeIds: const [],
          excludeIds: const [],
          itinerary: itinerary,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
        title: Text('Plan Your Trip', style: Theme.of(context).textTheme.titleLarge),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
        bottom: _isLoading
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(minHeight: 2),
              )
            : null,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.screenMargin),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.place['name']?.toString() ?? '',
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const SizedBox(height: 4),
            Text(
              "Let's build your journey",
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: AppColors.textMuted,
                  ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Day stepper
            Container(
              height: 60,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.btn),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.addBg,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: const Icon(Icons.calendar_today, size: 18, color: AppColors.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('Number of Days',
                            style: Theme.of(context).textTheme.titleMedium),
                        Text('Duration of stay',
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(color: AppColors.textMuted)),
                      ],
                    ),
                  ),
                  ActionIconButton(
                    icon: Icons.remove,
                    onPressed: _days > 1 ? () => setState(() => _days--) : () {},
                    isDestructive: _days <= 1,
                  ),
                  const SizedBox(width: 8),
                  Text('$_days', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(width: 8),
                  ActionIconButton(
                    icon: Icons.add,
                    onPressed: _days < 30 ? () => setState(() => _days++) : () {},
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Start location with autocomplete
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Start Location',
                    style: Theme.of(context)
                        .textTheme
                        .labelLarge
                        ?.copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                const SizedBox(height: 6),
                TextField(
                  controller: _startController,
                  onChanged: _onStartChanged,
                  decoration: InputDecoration(
                    hintText: 'Where does your trip start?',
                    prefixIcon: const Icon(Icons.my_location, color: AppColors.primary),
                    filled: true,
                    fillColor: AppColors.surface,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.btn),
                      borderSide: const BorderSide(color: AppColors.border, width: 1.5),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.btn),
                      borderSide: const BorderSide(color: AppColors.border, width: 1.5),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.btn),
                      borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
                    ),
                  ),
                ),
                if (_showSuggestions && _suggestions.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(AppRadius.btn),
                      border: Border.all(color: AppColors.border),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.06),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      children: _suggestions
                          .map(
                            (s) => ListTile(
                              dense: true,
                              title: Text(s['name'] ?? ''),
                              subtitle: Text(s['secondary_text'] ?? ''),
                              onTap: () => _onSuggestionTap(s),
                            ),
                          )
                          .toList(),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),

            const SimulatedMap(height: 160),

            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: Theme.of(context)
                    .textTheme
                    .bodyLarge
                    ?.copyWith(color: AppColors.danger),
              ),
            ],
            const SizedBox(height: 100),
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
            text: 'Plan →',
            onPressed: _isLoading ? () {} : _generate,
          ),
        ),
      ),
    );
  }
}
