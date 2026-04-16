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

  List suggestions = [];
  Timer? _debounce;

  Future<void> _search(String query) async {
    if (query.length < 2) {
      setState(() => suggestions = []);
      return;
    }

    final results = await LocationService.autocomplete(query);

    setState(() {
      suggestions = results;
    });
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _search(text));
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

          Expanded(
            child: ListView.builder(
              itemCount: suggestions.length,
              itemBuilder: (context, index) {
                final s = suggestions[index];

                return ListTile(
                  title: Text(s["name"] ?? ""),
                  subtitle: Text(s["secondary_text"] ?? ""),
                  onTap: () async {
                    final query = s["name"];

                    final results = await LocationService.searchPlaces(query);

                    if (!mounted) return;
                    if (results.isEmpty) return;

                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            LocationDetailsScreen(place: results[0]),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
