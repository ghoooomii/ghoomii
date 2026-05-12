import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../models/trip_models.dart';
import '../../services/location_service.dart';

class AddPlaceScreen extends StatefulWidget {
  final List<UnscheduledPlace> recommended;

  const AddPlaceScreen({super.key, this.recommended = const []});

  @override
  State<AddPlaceScreen> createState() => _AddPlaceScreenState();
}

class _AddPlaceScreenState extends State<AddPlaceScreen> {
  final TextEditingController _controller = TextEditingController();
  List<Map<String, dynamic>> _suggestions = [];
  Timer? _debounce;
  bool _isResolving = false;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    setState(() => _error = null);
    _debounce = Timer(const Duration(milliseconds: 300), () => _search(text));
  }

  Future<void> _search(String query) async {
    if (query.length < 2) {
      setState(() => _suggestions = []);
      return;
    }
    try {
      final results = await LocationService.autocompleteStart(query);
      if (!mounted) return;
      setState(() => _suggestions = results);
    } catch (_) {
      if (!mounted) return;
      setState(() => _suggestions = []);
    }
  }

  Future<void> _onSuggestionTap(Map<String, dynamic> suggestion) async {
    setState(() {
      _isResolving = true;
      _error = null;
    });
    try {
      final results = await LocationService.searchPlaces(
        placeId: suggestion['place_id']?.toString(),
        query: suggestion['name']?.toString(),
      );
      if (!mounted) return;
      if (results.isEmpty) {
        setState(() => _error = 'No place details found.');
        return;
      }
      context.pop({
        'id': results[0]['id'] as String,
        'name': results[0]['name']?.toString() ?? suggestion['name']?.toString() ?? '',
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isResolving = false);
    }
  }

  bool get _showRecommended =>
      _controller.text.isEmpty && widget.recommended.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
        title: const Text('Add a Place'),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _controller,
              onChanged: _onChanged,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Search for a place...',
                prefixIcon: Icon(Icons.search, color: AppColors.primary),
              ),
            ),
          ),
          if (_isResolving) const LinearProgressIndicator(minHeight: 2),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                _error!,
                style: const TextStyle(color: AppColors.danger),
              ),
            ),
          if (_showRecommended) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                children: [
                  Text(
                    'Recommended',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: widget.recommended.length,
                itemBuilder: (context, index) {
                  final place = widget.recommended[index];
                  return ListTile(
                    title: Text(
                      place.name,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.add_circle_outline,
                          color: AppColors.primary),
                      onPressed: () => context.pop({'id': place.id, 'name': place.name}),
                    ),
                  );
                },
              ),
            ),
          ] else
            Expanded(
              child: ListView.builder(
                itemCount: _suggestions.length,
                itemBuilder: (context, index) {
                  final s = _suggestions[index];
                  return ListTile(
                    title: Text(s['name'] ?? ''),
                    subtitle: Text(s['secondary_text'] ?? ''),
                    enabled: !_isResolving,
                    onTap: _isResolving ? null : () => _onSuggestionTap(s),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
