import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/buttons.dart';
import '../../shared/widgets/simulated_map.dart';

class DaySummaryScreen extends StatelessWidget {
  const DaySummaryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(
          'Day Complete! 🎉',
          style: Theme.of(context).textTheme.displayLarge?.copyWith(
                color: AppColors.success,
                fontSize: 26,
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
            const SimulatedMap(
              height: 200,
              borderRadius: BorderRadius.zero,
            ),
            const SizedBox(height: AppSpacing.lg),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenMargin),
              child: Row(
                children: [
                  Expanded(child: _buildMetricTile(context, '3', 'Places Visited')),
                  const SizedBox(width: 12),
                  Expanded(child: _buildMetricTile(context, '8.6', 'km Distance')),
                  const SizedBox(width: 12),
                  Expanded(child: _buildMetricTile(context, '5h', 'Time Taken')),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenMargin),
              child: Text('Memories', style: Theme.of(context).textTheme.titleLarge),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 120,
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenMargin),
                scrollDirection: Axis.horizontal,
                children: [
                  _buildMemoryCard(),
                  _buildMemoryCard(),
                  _buildMemoryCard(),
                  _buildMemoryCard(),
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
            text: 'Finish Trip',
            variant: CustomButtonVariant.success,
            onPressed: () => context.push('/final-completion'),
          ),
        ),
      ),
    );
  }

  Widget _buildMetricTile(BuildContext context, String value, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.btn),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  color: AppColors.primary,
                  fontFamily: 'DM Mono',
                  fontSize: 22,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelLarge,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildMemoryCard() {
    return Container(
      width: 120,
      margin: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFDBEAFE), Color(0xFFFDE8D8)],
        ),
      ),
    );
  }
}
