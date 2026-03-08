import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';

class MemoriesScreen extends StatelessWidget {
  const MemoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          _buildAppBar(context),
          const SizedBox(height: 8),
          _buildSectionWithHeader(context, 'Notebooks', _buildNotebooksList()),
          const SizedBox(height: AppSpacing.sectionGap),
          _buildSectionWithHeader(context, 'Places', _buildPlacesList(context)),
          const SizedBox(height: AppSpacing.sectionGap),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.screenMargin,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Achievements',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 16),
                _buildAchievementsGrid(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.screenMargin,
        vertical: 16,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const SizedBox(width: 48), // Spacer for center balance
          Text(
            'Memories',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.search, color: AppColors.primary),
            onPressed: () {},
          ),
        ],
      ),
    );
  }

  Widget _buildSectionWithHeader(
    BuildContext context,
    String title,
    Widget content,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.screenMargin,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              TextButton(
                onPressed: () {},
                child: Text(
                  'See all',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        content,
      ],
    );
  }

  Widget _buildNotebooksList() {
    return SizedBox(
      height: 240,
      child: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.screenMargin,
        ),
        scrollDirection: Axis.horizontal,
        children: [
          _buildNotebookCard(
            'Japan Autumn \'23',
            'Oct 12-20',
            'https://images.unsplash.com/photo-1493976040374-85c8e12f0c0e?q=80&w=400',
            true,
          ),
          const SizedBox(width: 16),
          _buildNotebookCard(
            'Paris Adventure',
            'Sep 05-12',
            'https://images.unsplash.com/photo-1502602898657-3e91760cbb34?q=80&w=400',
            true,
          ),
        ],
      ),
    );
  }

  Widget _buildNotebookCard(
    String title,
    String date,
    String imageUrl,
    bool isCompleted,
  ) {
    return SizedBox(
      width: 180,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              Container(
                height: 180,
                width: 180,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: const Icon(Icons.image, color: AppColors.primary),
              ),
              if (isCompleted)
                Positioned(
                  bottom: 12,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'COMPLETED',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          Text(
            date,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlacesList(BuildContext context) {
    return SizedBox(
      height: 200,
      child: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.screenMargin,
        ),
        scrollDirection: Axis.horizontal,
        children: [
          _buildPlaceCard(
            context,
            'Taj Mahal',
            'India',
            'https://images.unsplash.com/photo-1564507592333-c60657eea023?q=80&w=300',
          ),
          const SizedBox(width: 16),
          _buildPlaceCard(
            context,
            'Santorini',
            'Greece',
            'https://images.unsplash.com/photo-1570077188670-e3a8d69ac5ff?q=80&w=300',
          ),
          const SizedBox(width: 16),
          _buildPlaceCard(
            context,
            'Manarola',
            'Italy',
            'https://images.unsplash.com/photo-1534445867742-43195f401b6c?q=80&w=300',
          ),
        ],
      ),
    );
  }

  Widget _buildPlaceCard(
    BuildContext context,
    String name,
    String country,
    String imageUrl,
  ) {
    return GestureDetector(
      onTap: () => context.push('/trip-summary'),
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 140,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 110,
              width: 140,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.place, color: AppColors.primary),
            ),
            const SizedBox(height: 8),
            Text(
              name,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            Text(
              country,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.secondary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                'VISITED',
                style: TextStyle(
                  color: AppColors.secondary,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAchievementsGrid() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _buildAchievementItem('Globetrotter', Icons.flight_takeoff, true),
        _buildAchievementItem('Storyteller', Icons.camera_alt, true),
        _buildAchievementItem('Pathfinder', Icons.lock_outline, false),
        _buildAchievementItem('Explorer', Icons.directions_walk, false),
      ],
    );
  }

  Widget _buildAchievementItem(String label, IconData icon, bool isUnlocked) {
    return Column(
      children: [
        Container(
          height: 64,
          width: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isUnlocked
                ? AppColors.primary.withValues(alpha: 0.1)
                : AppColors.surface,
            border: Border.all(
              color: isUnlocked ? AppColors.primary : AppColors.border,
              width: 2,
            ),
            boxShadow: isUnlocked
                ? [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.2),
                      blurRadius: 10,
                      spreadRadius: 2,
                    ),
                  ]
                : [],
          ),
          child: Icon(
            icon,
            color: isUnlocked ? AppColors.primary : AppColors.textMuted,
            size: 28,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            color: isUnlocked ? AppColors.textPrimary : AppColors.textMuted,
            fontWeight: isUnlocked ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ],
    );
  }
}
