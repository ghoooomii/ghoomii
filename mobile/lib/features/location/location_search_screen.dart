import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/location_service.dart';
import 'location_details_screen.dart';

class LocationSearchScreen extends StatefulWidget {
  const LocationSearchScreen({super.key});

  @override
  State<LocationSearchScreen> createState() => _LocationSearchScreenState();
}

class _LocationSearchScreenState extends State<LocationSearchScreen> {
  final TextEditingController _controller = TextEditingController();

  List<Map<String, dynamic>> suggestions = [];
  Timer? _debounce;
  bool _isResolvingSelection = false;
  String? _selectionError;

  Future<void> _search(String query) async {
    if (query.length < 2) {
      setState(() {
        suggestions = [];
        _selectionError = null;
      });
      return;
    }

    try {
      final results = await LocationService.autocomplete(query);

      if (!mounted) return;

      setState(() {
        suggestions = results;
        _selectionError = null;
      });
    } catch (err) {
      if (!mounted) return;

      setState(() {
        suggestions = [];
      });

      debugPrint('Autocomplete request failed: $err');
    }
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    setState(() {
      _selectionError = null;
    });
    _debounce = Timer(const Duration(milliseconds: 300), () => _search(text));
  }

  Future<void> _onSuggestionTap(Map<String, dynamic> suggestion) async {
    setState(() {
      _isResolvingSelection = true;
      _selectionError = null;
    });

    try {
      final results = await LocationService.searchPlaces(
        placeId: suggestion['place_id']?.toString(),
        query: suggestion['name']?.toString(),
      );

      if (!mounted) return;

      if (results.isEmpty) {
        setState(() {
          _selectionError = 'No place details were found for that result.';
        });
        return;
      }

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => LocationDetailsScreen(place: results[0]),
        ),
      );
    } catch (err) {
      if (!mounted) return;

      setState(() {
        _selectionError = err.toString().replaceFirst('Exception: ', '');
      });

      debugPrint('Place search failed: $err');
    } finally {
      if (!mounted) return;

      setState(() {
        _isResolvingSelection = false;
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Search location')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _controller,
              onChanged: _onChanged,
              decoration: const InputDecoration(
                hintText: "Search location...",
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          if (_isResolvingSelection) const LinearProgressIndicator(minHeight: 2),
          if (_selectionError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                _selectionError!,
                style: const TextStyle(color: Colors.red),
              ),
            ),
          Expanded(
            child: ListView.builder(
              itemCount: suggestions.length,
              itemBuilder: (context, index) {
                final s = suggestions[index];

                return ListTile(
                  title: Text(s["name"] ?? ""),
                  subtitle: Text(s["secondary_text"] ?? ""),
                  enabled: !_isResolvingSelection,
                  onTap: _isResolvingSelection
                      ? null
                      : () => _onSuggestionTap(s),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
