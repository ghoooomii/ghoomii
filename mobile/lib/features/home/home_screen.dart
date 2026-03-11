import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/inputs.dart';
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
    const Center(child: Text('Explore')), // Placeholder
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

class HomeContent extends StatelessWidget {
  const HomeContent({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildTopBar(context),
            _buildSearchSection(context),
            const SizedBox(height: AppSpacing.sectionGap),
            _buildContinueTripsSection(context),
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

  Widget _buildTopBar(BuildContext context) {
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
          const CircleAvatar(
            radius: 16,
            backgroundImage: NetworkImage(
              'https://ui-avatars.com/api/?name=User&background=3D6EFF&color=fff',
            ),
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

  Widget _buildContinueTripsSection(BuildContext context) {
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
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: AppColors.primary),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 200,
          child: ListView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.screenMargin,
            ),
            scrollDirection: Axis.horizontal,
            children: const [
              TripCard(
                tripName: 'Kyoto Autumn',
                dateRange: 'Nov 12 - Nov 18',
                progress: 0.4,
              ),
              TripCard(
                tripName: 'Paris Getaway',
                dateRange: 'Dec 05 - Dec 10',
                progress: 0.1,
              ),
            ],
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
          child: Text('Recents', style: Theme.of(context).textTheme.titleLarge),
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
