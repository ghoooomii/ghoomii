import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/buttons.dart';

class LocationReachedScreen extends StatelessWidget {
  const LocationReachedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false, // No back arrow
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
        padding: const EdgeInsets.all(AppSpacing.screenMargin),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: AppSpacing.lg),
            Text('Fushimi Inari Taisha', style: Theme.of(context).textTheme.displayLarge?.copyWith(fontSize: 26)),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.timer_outlined, color: AppColors.textMuted, size: 16),
                const SizedBox(width: 6),
                Text(
                  'Took 23 min',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textMuted,
                        fontSize: 14,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 40),
            Text('Add a Memory', style: Theme.of(context).textTheme.titleLarge),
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
                  hintStyle: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.textMuted),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 80,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                   _buildImagePlaceholder(),
                   _buildImagePlaceholder(),
                   _buildImagePlaceholder(),
                   _buildAddImageButton(),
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
            onPressed: () => context.push('/day-summary'),
          ),
        ),
      ),
    );
  }

  Widget _buildImagePlaceholder() {
    return Container(
      width: 80,
      height: 80,
      margin: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        image: const DecorationImage(
          image: NetworkImage('https://images.unsplash.com/photo-1493976040374-85c8e12f0c0e?w=200&h=200&fit=crop'), // Placeholder scenery
          fit: BoxFit.cover,
        )
      ),
    );
  }

  Widget _buildAddImageButton() {
    return Container(
      width: 80,
      height: 80,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.border,
          style: BorderStyle.solid, // Flutter standard border doesn't support dashed easily without custom painter, solid is fine for MVP
          width: 2,
        ),
      ),
      child: const Center(
        child: Icon(Icons.add, color: AppColors.textMuted, size: 28),
      ),
    );
  }
}
