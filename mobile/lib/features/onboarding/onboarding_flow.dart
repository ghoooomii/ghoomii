import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/app_colors.dart';
import '../../core/providers/auth_providers.dart';
import '../../services/location_service.dart';
import '../../services/user_profile_service.dart';

class OnboardingFlow extends ConsumerStatefulWidget {
  const OnboardingFlow({super.key});

  @override
  ConsumerState<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends ConsumerState<OnboardingFlow> {
  final _pageController = PageController();
  int _currentPage = 0;

  // Page 1 — Home City (single select)
  String? _selectedCity;
  String? _selectedCityPlaceId;
  final _citySearchController = TextEditingController();
  List<Map<String, dynamic>> _citySuggestions = [];
  bool _loadingCities = false;

  // Page 2 — Travel Style (multi-select, max 3)
  final List<String> _selectedStyles = [];

  // Page 3 — Travel Persona (multi-select)
  final List<String> _selectedPersonas = [];

  @override
  void dispose() {
    _pageController.dispose();
    _citySearchController.dispose();
    super.dispose();
  }

  Future<void> _searchCities(String query) async {
    if (query.trim().length < 2) {
      setState(() => _citySuggestions = []);
      return;
    }
    setState(() => _loadingCities = true);
    try {
      final results = await LocationService.autocomplete(query);
      if (mounted) setState(() => _citySuggestions = results);
    } catch (_) {
      if (mounted) setState(() => _citySuggestions = []);
    } finally {
      if (mounted) setState(() => _loadingCities = false);
    }
  }

  void _nextPage() {
    _pageController.nextPage(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  Future<void> _saveAndFinish() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    try {
      await UserProfileService.saveOnboardingData(
        user.id,
        homeCity: _selectedCity,
        homeCityPlaceId: _selectedCityPlaceId,
        travelStyle: _selectedStyles.isEmpty ? null : _selectedStyles,
        travelPersona: _selectedPersonas.isEmpty ? null : _selectedPersonas,
      );
      await UserProfileService.completeOnboarding(user.id);
    } catch (_) {
      try {
        await UserProfileService.completeOnboarding(user.id);
      } catch (_) {}
    }

    if (mounted) {
      ref.invalidate(userProfileProvider);
      context.goNamed('home');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(),
            _buildProgressDots(),
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (i) => setState(() => _currentPage = i),
                children: [
                  _buildHomeCityPage(),
                  _buildTravelStylePage(),
                  _buildTravelPersonaPage(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (_currentPage > 0)
            IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => _pageController.previousPage(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
              ),
            )
          else
            const SizedBox(width: 48),
          TextButton(
            onPressed: _saveAndFinish,
            child: Text(
              'Skip for Now',
              style: TextStyle(color: AppColors.textMuted, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressDots() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(3, (i) {
          return AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 4),
            width: i == _currentPage ? 24 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: i == _currentPage
                  ? AppColors.primary
                  : AppColors.primary.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(4),
            ),
          );
        }),
      ),
    );
  }

  // ── Page 1: Home City ──────────────────────────────────────────────────────

  Widget _buildHomeCityPage() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 24),
          Text(
            'Where do you call home?',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 8),
          Text(
            'We\'ll tailor trip suggestions based on your home city.',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: AppColors.textSecondary,
                ),
          ),
          const SizedBox(height: 24),
          if (_selectedCity != null)
            Chip(
              label: Text(_selectedCity!),
              deleteIcon: const Icon(Icons.close, size: 16),
              onDeleted: () => setState(() {
                _selectedCity = null;
                _selectedCityPlaceId = null;
                _citySearchController.clear();
                _citySuggestions = [];
              }),
              backgroundColor: AppColors.primary.withValues(alpha: 0.1),
              labelStyle: TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            )
          else ...[
            TextField(
              controller: _citySearchController,
              decoration: InputDecoration(
                hintText: 'Search city...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _loadingCities
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : null,
              ),
              onChanged: _searchCities,
            ),
            if (_citySuggestions.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _citySuggestions.length.clamp(0, 5),
                  separatorBuilder: (_, __) =>
                      Divider(height: 1, color: AppColors.border),
                  itemBuilder: (context, i) {
                    final s = _citySuggestions[i];
                    final name = s['name'] as String? ??
                        s['display_name'] as String? ??
                        '';
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.location_on_outlined, size: 18),
                      title: Text(name),
                      onTap: () {
                        setState(() {
                          _selectedCity = name;
                          _selectedCityPlaceId = s['place_id'] as String?;
                          _citySuggestions = [];
                          _citySearchController.clear();
                        });
                      },
                    );
                  },
                ),
              ),
          ],
          const Spacer(),
          ElevatedButton(
            onPressed: _nextPage,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Next →',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // ── Page 2: Travel Style ───────────────────────────────────────────────────

  static const _travelStyles = [
    ('adventure', 'Adventure', Icons.terrain),
    ('relaxed', 'Relaxed', Icons.beach_access),
    ('cultural', 'Cultural', Icons.museum),
    ('foodie', 'Foodie', Icons.restaurant),
    ('nature', 'Nature', Icons.park),
    ('spiritual', 'Spiritual', Icons.self_improvement),
  ];

  Widget _buildTravelStylePage() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 24),
          Text(
            'How do you like to travel?',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 8),
          Text(
            'Select up to 3 styles that match you.',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: AppColors.textSecondary,
                ),
          ),
          const SizedBox(height: 24),
          Expanded(
            child: GridView.count(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.3,
              children: _travelStyles.map((s) {
                final (value, label, icon) = s;
                final selected = _selectedStyles.contains(value);
                return GestureDetector(
                  onTap: () => setState(() {
                    if (selected) {
                      _selectedStyles.remove(value);
                    } else if (_selectedStyles.length < 3) {
                      _selectedStyles.add(value);
                    }
                  }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.primary.withValues(alpha: 0.1)
                          : AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: selected ? AppColors.primary : AppColors.border,
                        width: selected ? 2 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          icon,
                          size: 32,
                          color: selected
                              ? AppColors.primary
                              : AppColors.textMuted,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: selected
                                ? AppColors.primary
                                : AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          ElevatedButton(
            onPressed: _nextPage,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Next →',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // ── Page 3: Travel Persona ─────────────────────────────────────────────────

  static const _travelPersonas = [
    ('solo', 'Solo Explorer', 'Just me and the road', Icons.person),
    ('couple', 'Couple', 'Travel makes us closer', Icons.favorite),
    ('family', 'Family', 'Creating memories together', Icons.family_restroom),
    ('group', 'Group', 'Better with the squad', Icons.group),
  ];

  Widget _buildTravelPersonaPage() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 24),
          Text(
            'Who do you usually travel with?',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 8),
          Text(
            'Select all that apply.',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: AppColors.textSecondary,
                ),
          ),
          const SizedBox(height: 24),
          Expanded(
            child: ListView(
              children: _travelPersonas.map((p) {
                final (value, label, description, icon) = p;
                final selected = _selectedPersonas.contains(value);
                return GestureDetector(
                  onTap: () => setState(() {
                    if (selected) {
                      _selectedPersonas.remove(value);
                    } else {
                      _selectedPersonas.add(value);
                    }
                  }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.primary.withValues(alpha: 0.1)
                          : AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: selected ? AppColors.primary : AppColors.border,
                        width: selected ? 2 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: selected
                                ? AppColors.primary.withValues(alpha: 0.15)
                                : AppColors.background,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            icon,
                            size: 24,
                            color: selected
                                ? AppColors.primary
                                : AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                label,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: selected
                                      ? AppColors.primary
                                      : AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                description,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (selected)
                          Icon(
                            Icons.check_circle,
                            color: AppColors.primary,
                            size: 20,
                          ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          ElevatedButton(
            onPressed: _saveAndFinish,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              "Let's Go →",
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
