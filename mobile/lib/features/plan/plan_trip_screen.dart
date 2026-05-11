import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../models/trip_models.dart';
import '../../services/location_service.dart';
import '../../services/trip_service.dart';
import '../../shared/widgets/buttons.dart';
import '../../shared/widgets/simulated_map.dart';

enum _StartMode { place, gps }

class TripSetupScreen extends StatefulWidget {
  final Map<String, dynamic> place;

  const TripSetupScreen({super.key, required this.place});

  @override
  State<TripSetupScreen> createState() => _TripSetupScreenState();
}

class _TripSetupScreenState extends State<TripSetupScreen> {
  int _days = 5;
  late final TextEditingController _startController;

  _StartMode _startMode = _StartMode.place;
  String _startPlaceId = '';
  double? _startLatitude;
  double? _startLongitude;

  List<Map<String, dynamic>> _suggestions = [];
  Timer? _debounce;
  bool _showSuggestions = false;

  final List<String> _includeIds = [];
  final List<String> _includedPlaceNames = [];

  bool _isLoading = false;
  bool _isLocating = false;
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
    if (_startMode == _StartMode.gps) {
      setState(() {
        _startMode = _StartMode.place;
        _startLatitude = null;
        _startLongitude = null;
        _startPlaceId = '';
      });
    }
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
      final results = await LocationService.autocompleteStart(query);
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
        _startMode = _StartMode.place;
        _startLatitude = null;
        _startLongitude = null;
      });
    } catch (_) {}
  }

  Future<void> _useCurrentLocation() async {
    setState(() {
      _isLocating = true;
      _error = null;
    });
    try {
      final permission = await Geolocator.checkPermission();
      LocationPermission resolved = permission;
      if (permission == LocationPermission.denied) {
        resolved = await Geolocator.requestPermission();
      }
      if (resolved == LocationPermission.denied || resolved == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() => _error = 'Location permission denied. Please enable it in settings.');
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      if (!mounted) return;
      setState(() {
        _startMode = _StartMode.gps;
        _startLatitude = pos.latitude;
        _startLongitude = pos.longitude;
        _startPlaceId = '';
        _startController.text = 'Current location';
        _suggestions = [];
        _showSuggestions = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not get location. Please try again.');
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  void _clearGps() {
    setState(() {
      _startMode = _StartMode.place;
      _startLatitude = null;
      _startLongitude = null;
      _startPlaceId = '';
      _startController.text = '';
    });
  }

  Future<void> _openAddPlace() async {
    final result = await context.pushNamed<dynamic>('add-place');
    if (!mounted || result is! Map) return;
    final placeId = result['id'] as String?;
    final placeName = result['name'] as String?;
    if (placeId == null || placeId.isEmpty) return;
    if (_includeIds.contains(placeId)) return;
    setState(() {
      _includeIds.add(placeId);
      _includedPlaceNames.add(placeName ?? placeId);
    });
  }

  void _removeIncludedPlace(int index) {
    setState(() {
      _includeIds.removeAt(index);
      _includedPlaceNames.removeAt(index);
    });
  }

  Future<void> _generate() async {
    final hasPlace = _startMode == _StartMode.place && _startPlaceId.isNotEmpty;
    final hasGps = _startMode == _StartMode.gps && _startLatitude != null && _startLongitude != null;

    if (!hasPlace && !hasGps) {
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
        startPlaceId: hasPlace ? _startPlaceId : null,
        startLatitude: hasGps ? _startLatitude : null,
        startLongitude: hasGps ? _startLongitude : null,
        days: _days,
        includeIds: List.of(_includeIds),
      );
      if (!mounted) return;
      context.pushNamed(
        'itinerary',
        extra: ItineraryScreenArgs(
          rootPlaceId: widget.place['id']?.toString() ?? '',
          startPlaceId: hasPlace ? _startPlaceId : null,
          startLatitude: hasGps ? _startLatitude : null,
          startLongitude: hasGps ? _startLongitude : null,
          rootPlaceName: widget.place['name']?.toString() ?? '',
          days: _days,
          includeIds: List.of(_includeIds),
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

            // Start location
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Start Location',
                    style: Theme.of(context)
                        .textTheme
                        .labelLarge
                        ?.copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                const SizedBox(height: 6),

                // "Use current location" row
                InkWell(
                  onTap: _isLocating ? null : (_startMode == _StartMode.gps ? _clearGps : _useCurrentLocation),
                  borderRadius: BorderRadius.circular(AppRadius.btn),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: _startMode == _StartMode.gps ? AppColors.addBg : AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.btn),
                      border: Border.all(
                        color: _startMode == _StartMode.gps ? AppColors.primary : AppColors.border,
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _startMode == _StartMode.gps ? Icons.gps_fixed : Icons.gps_not_fixed,
                          size: 18,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _isLocating
                              ? const Text('Getting location…')
                              : Text(
                                  _startMode == _StartMode.gps
                                      ? 'Using current location — tap to clear'
                                      : 'Use current location',
                                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                        color: _startMode == _StartMode.gps
                                            ? AppColors.primary
                                            : AppColors.textMuted,
                                      ),
                                ),
                        ),
                        if (_isLocating)
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 8),

                // Search field (disabled when GPS is active)
                TextField(
                  controller: _startController,
                  onChanged: _onStartChanged,
                  readOnly: _startMode == _StartMode.gps,
                  decoration: InputDecoration(
                    hintText: 'Or search a hotel, city, landmark…',
                    prefixIcon: const Icon(Icons.search, color: AppColors.primary),
                    filled: true,
                    fillColor: _startMode == _StartMode.gps
                        ? AppColors.surface.withValues(alpha: 0.5)
                        : AppColors.surface,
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

            // Must-visit places
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Must-visit places',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                  ),
                ),
                ActionIconButton(
                  icon: Icons.add,
                  onPressed: _openAddPlace,
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (_includedPlaceNames.isEmpty)
              Text(
                'Add places you definitely want to visit',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.textMuted),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List.generate(_includedPlaceNames.length, (i) {
                  return Chip(
                    label: Text(_includedPlaceNames[i]),
                    deleteIcon: const Icon(Icons.close, size: 16),
                    onDeleted: () => _removeIncludedPlace(i),
                    backgroundColor: AppColors.addBg,
                    labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(color: AppColors.primary),
                    side: const BorderSide(color: AppColors.primary),
                    deleteIconColor: AppColors.primary,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                  );
                }),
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
