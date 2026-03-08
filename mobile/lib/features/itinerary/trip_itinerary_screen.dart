import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/buttons.dart';
import '../../shared/widgets/cards.dart';

class TripItineraryScreen extends StatefulWidget {
  const TripItineraryScreen({super.key});

  @override
  State<TripItineraryScreen> createState() => _TripItineraryScreenState();
}

class _TripItineraryScreenState extends State<TripItineraryScreen> {
  final List<bool> _isExpanded = [true, false, false];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
        title: Text('Kyoto Autumn', style: Theme.of(context).textTheme.titleLarge),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () {},
          ),
        ],
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenMargin),
              child: Column(
                children: [
                  _buildDayAccordion(0, 'Day 1 • Kyoto', 'Nov 12', [
                    'Kyoto Station',
                    'Fushimi Inari Taisha',
                    'Kiyomizu-dera',
                  ]),
                  const SizedBox(height: 12),
                  _buildDayAccordion(1, 'Day 2 • Arashiyama', 'Nov 13', []),
                  const SizedBox(height: 12),
                  _buildDayAccordion(2, 'Day 3 • Nara', 'Nov 14', []),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenMargin),
              child: Text('Discover Other Places', style: Theme.of(context).textTheme.titleLarge),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 160,
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenMargin),
                scrollDirection: Axis.horizontal,
                children: const [
                  LocationCard(
                    locationName: 'Nijo Castle',
                    country: 'Kyoto',
                    rating: '4.6',
                    reviews: '4k',
                    isSmall: true,
                  ),
                  LocationCard(
                    locationName: 'Gion District',
                    country: 'Kyoto',
                    rating: '4.8',
                    reviews: '10k',
                    isSmall: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 40),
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
            text: 'Let\'s Go →',
            variant: CustomButtonVariant.success,
            onPressed: () => context.push('/start-day'),
          ),
        ),
      ),
    );
  }

  Widget _buildDayAccordion(int index, String title, String date, List<String> stops) {
    bool isExpanded = _isExpanded[index];

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.btn),
      ),
      child: Column(
        children: [
          ListTile(
            onTap: () {
              setState(() {
                _isExpanded[index] = !_isExpanded[index];
              });
            },
            title: Text(title, style: Theme.of(context).textTheme.titleMedium),
            subtitle: Text(date, style: Theme.of(context).textTheme.labelLarge),
            trailing: Icon(
              isExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
              color: AppColors.textPrimary,
            ),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.btn)),
          ),
          if (isExpanded && stops.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, bottom: 16),
              child: Column(
                children: stops.asMap().entries.map((entry) {
                  int idx = entry.key;
                  String stopName = entry.value;
                  return Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Row(
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          decoration: const BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '${idx + 1}',
                            style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            stopName,
                            style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
                          ),
                        ),
                        ActionIconButton(
                          icon: Icons.remove,
                          onPressed: () {},
                          isDestructive: true,
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }
}
