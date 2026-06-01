import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/config/api_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../models/trip_models.dart';
import '../../shared/widgets/buttons.dart';

class LocationReachedScreen extends StatelessWidget {
  final LocationReachedArgs args;

  const LocationReachedScreen({super.key, required this.args});

  @override
  Widget build(BuildContext context) {
    final place = args.place;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(
          "You've Arrived!",
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                color: AppColors.secondary,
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
            if (place.photoReference != null)
              SizedBox(
                height: 200,
                width: double.infinity,
                child: Image.network(
                  ApiConfig.placePhoto(place.photoReference!),
                  fit: BoxFit.cover,
                  errorBuilder: (ctx, err, stack) => Container(color: AppColors.surface),
                  loadingBuilder: (_, child, progress) => progress == null
                      ? child
                      : Container(
                          color: AppColors.surface,
                          child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                ),
              )
            else
              Container(height: 200, color: AppColors.surface),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.screenMargin),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: AppSpacing.md),
                  Text(place.name,
                      style: Theme.of(context)
                          .textTheme
                          .displayLarge
                          ?.copyWith(fontSize: 26)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.timer_outlined,
                          color: AppColors.textMuted, size: 16),
                      const SizedBox(width: 6),
                      Text(
                        '~${_formatTime(place.travelTimeSeconds)} from base',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: AppColors.textMuted,
                              fontSize: 14,
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 40),
                  Text('Add a Memory',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 16),
                  Container(
                    height: 100,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.btn),
                    ),
                    child: TextField(
                      maxLines: null,
                      style: Theme.of(context).textTheme.bodyLarge,
                      decoration: InputDecoration.collapsed(
                        hintText: 'Write about this place...',
                        hintStyle: Theme.of(context)
                            .textTheme
                            .bodyLarge
                            ?.copyWith(color: AppColors.textMuted),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 80,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _buildAddImageButton(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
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
            text: 'Continue →',
            onPressed: () => context.pop(),
          ),
        ),
      ),
    );
  }

  String _formatTime(int seconds) {
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    return h > 0 ? '${h}h ${m}m' : '${m}m';
  }

  Widget _buildAddImageButton() {
    return Container(
      width: 80,
      height: 80,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 2),
      ),
      child: const Center(
        child: Icon(Icons.add, color: AppColors.textMuted, size: 28),
      ),
    );
  }
}
