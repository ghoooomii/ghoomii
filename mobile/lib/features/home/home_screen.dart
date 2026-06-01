import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/providers/auth_providers.dart';
import '../../models/saved_trip.dart';
import '../../shared/widgets/cards.dart';
import '../memories/memories_screen.dart';
import '../profile/profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;

  final List<Widget> _pages = [
    const HomeContent(),
    const Center(child: Text('Explore')),
    const MemoriesScreen(),
    const ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _pages[_currentIndex],
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildBottomNav() {
    return Container(
      height: MediaQuery.of(context).padding.bottom + 64,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.border, width: 1)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildNavItem(0, Icons.home_filled, 'Home'),
          _buildNavItem(1, Icons.explore_outlined, 'Explore'),
          _buildNavItem(2, Icons.map_outlined, 'Memories'),
          _buildNavItem(3, Icons.person_outline, 'Profile'),
        ],
      ),
    );
  }

  Widget _buildNavItem(int index, IconData icon, String label) {
    final isSelected = _currentIndex == index;
    return GestureDetector(
      onTap: () => setState(() => _currentIndex = index),
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            color: isSelected ? AppColors.primary : AppColors.textMuted,
            size: 26,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: isSelected ? AppColors.primary : AppColors.textMuted,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }
}

class HomeContent extends ConsumerWidget {
  const HomeContent({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(userProfileProvider);
    final tripsAsync = ref.watch(savedTripsProvider);

    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildTopBar(context, profileAsync),
            _buildSearchSection(context),
            const SizedBox(height: AppSpacing.sectionGap),
            _buildContinueTripsSection(context, tripsAsync),
            const SizedBox(height: AppSpacing.sectionGap),
            _buildRecommendedSection(context),
            const SizedBox(height: AppSpacing.sectionGap),
            _buildRecentsSection(context),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, AsyncValue profileAsync) {
    final avatarUrl = profileAsync.value?.avatarUrl;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.screenMargin,
        vertical: 16,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'ghoomii',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
          ),
          CircleAvatar(
            radius: 16,
            backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl) : null,
            backgroundColor: AppColors.primary.withValues(alpha: 0.1),
            child: avatarUrl == null
                ? const Icon(Icons.person, size: 18, color: AppColors.primary)
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildSearchSection(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenMargin),
      child: TextField(
        readOnly: true,
        onTap: () => context.push('/location'),
        decoration: const InputDecoration(
          hintText: 'Where to?',
          prefixIcon: Icon(Icons.search),
        ),
      ),
    );
  }

  Widget _buildContinueTripsSection(
    BuildContext context,
    AsyncValue<List<SavedTrip>> tripsAsync,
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
                'Continue Trips',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                'See all',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: AppColors.primary),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 200,
          child: tripsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => const SizedBox.shrink(),
            data: (trips) {
              if (trips.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.screenMargin,
                  ),
                  child: Center(
                    child: Text(
                      'No trips yet — plan your first!',
                      style: TextStyle(color: AppColors.textMuted, fontSize: 14),
                    ),
                  ),
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screenMargin,
                ),
                scrollDirection: Axis.horizontal,
                itemCount: trips.length,
                itemBuilder: (context, i) {
                  final trip = trips[i];
                  return TripCard(
                    tripName: trip.title ?? 'Unnamed Trip',
                    dateRange: trip.totalDays != null
                        ? '${trip.totalDays} days'
                        : 'Draft',
                    progress: trip.status == 'active' ? 0.5 : 0.0,
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRecommendedSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.screenMargin,
          ),
          child: Text(
            'Recommended',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 240,
          child: ListView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.screenMargin,
            ),
            scrollDirection: Axis.horizontal,
            children: [
              GestureDetector(
                onTap: () => context.push('/location'),
                child: const LocationCard(
                  locationName: 'Mount Fuji',
                  country: 'Japan',
                  rating: '4.9',
                  reviews: '12k',
                ),
              ),
              const LocationCard(
                locationName: 'Santorini',
                country: 'Greece',
                rating: '4.8',
                reviews: '8.5k',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRecentsSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.screenMargin,
          ),
          child: Text(
            'Recents',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 170,
          child: ListView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.screenMargin,
            ),
            scrollDirection: Axis.horizontal,
            children: const [
              LocationCard(
                locationName: 'Bali',
                country: 'Indonesia',
                rating: '4.7',
                reviews: '5k',
                isSmall: true,
              ),
              LocationCard(
                locationName: 'Rome',
                country: 'Italy',
                rating: '4.9',
                reviews: '18k',
                isSmall: true,
              ),
              LocationCard(
                locationName: 'New York',
                country: 'USA',
                rating: '4.6',
                reviews: '22k',
                isSmall: true,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
