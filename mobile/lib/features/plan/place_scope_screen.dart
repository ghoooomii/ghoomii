import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../models/trip_models.dart';
import '../../services/trip_service.dart';
import '../../shared/widgets/buttons.dart';

class PlaceScopeScreen extends StatefulWidget {
  final PlaceScopeArgs args;

  const PlaceScopeScreen({super.key, required this.args});

  @override
  State<PlaceScopeScreen> createState() => _PlaceScopeScreenState();
}

class _PlaceScopeScreenState extends State<PlaceScopeScreen> {
  List<PlaceChild> _children = [];
  late Set<String> _checkedIds;
  bool _isLoading = true;
  bool _needsDiscovery = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _checkedIds = Set.of(widget.args.includeIds);
    _fetchChildren();
  }

  Future<void> _fetchChildren() async {
    setState(() {
      _isLoading = true;
      _error = null;
      _needsDiscovery = false;
    });
    try {
      final children = await TripService.fetchChildren(
        parentPlaceId: widget.args.parentPlaceId,
        nodeKind: widget.args.nodeKind,
      );
      if (!mounted) return;
      if (children.isEmpty && widget.args.nodeKind == 'state') {
        setState(() => _needsDiscovery = true);
      } else {
        setState(() => _children = children);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _apply() {
    final childIds = _children.map((c) => c.id).toSet();

    final newIncludes = [
      ...widget.args.includeIds.where((id) => !childIds.contains(id)),
      ..._checkedIds,
    ];
    final newExcludes = [
      ...widget.args.excludeIds,
      ...childIds.where((id) => !_checkedIds.contains(id)),
    ];

    context.pop(
      PlaceScopeResult(
        includeIds: newIncludes.toSet().toList(),
        excludeIds: newExcludes.toSet().toList(),
      ),
    );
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
          widget.args.parentName,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: _buildBody(),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.all(16),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.border, width: 1)),
        ),
        child: SafeArea(
          child: CustomButton(
            text: 'Apply',
            onPressed: (_isLoading || _needsDiscovery || _error != null) ? () {} : _apply,
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.screenMargin),
          child: Text(
            _error!,
            style:
                Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.danger),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    if (_needsDiscovery) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.screenMargin),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.explore_outlined, size: 48, color: AppColors.textMuted),
              const SizedBox(height: 12),
              Text(
                'Cities are being discovered — try again later.',
                style: Theme.of(context)
                    .textTheme
                    .bodyLarge
                    ?.copyWith(color: AppColors.textSecondary),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    if (_children.isEmpty) {
      return Center(
        child: Text(
          'No places found.',
          style: Theme.of(context)
              .textTheme
              .bodyLarge
              ?.copyWith(color: AppColors.textMuted),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: _children.length,
      itemBuilder: (context, index) {
        final child = _children[index];
        return CheckboxListTile(
          value: _checkedIds.contains(child.id),
          onChanged: (checked) {
            setState(() {
              if (checked == true) {
                _checkedIds.add(child.id);
              } else {
                _checkedIds.remove(child.id);
              }
            });
          },
          title: Text(child.name, style: Theme.of(context).textTheme.bodyLarge),
          activeColor: AppColors.primary,
          controlAffinity: ListTileControlAffinity.trailing,
        );
      },
    );
  }
}
