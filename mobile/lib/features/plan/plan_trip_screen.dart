import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/inputs.dart';
import '../../shared/widgets/buttons.dart';
import '../../shared/widgets/simulated_map.dart';

class PlanTripScreen extends StatelessWidget {
  const PlanTripScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
        title: Text('Plan Your Trip', style: Theme.of(context).textTheme.titleLarge),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.screenMargin),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Mount Fuji', style: Theme.of(context).textTheme.headlineLarge),
            const SizedBox(height: 4),
            Text('Let\'s build your journey', style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.textMuted)),
            const SizedBox(height: AppSpacing.lg),
            
            // Number of days stepper
            Container(
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.btn),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text('Number of Days'),
                  ),
                  Row(
                    children: [
                      ActionIconButton(
                        icon: Icons.remove,
                        onPressed: () {},
                        isDestructive: true,
                      ),
                      const SizedBox(width: 16),
                      Text('3', style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(width: 16),
                      Padding(
                        padding: const EdgeInsets.only(right: 8.0),
                        child: ActionIconButton(
                          icon: Icons.add,
                          onPressed: () {},
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            
            const CustomTextField(
              hintText: 'Start Location',
              prefixIcon: Icon(Icons.my_location, color: AppColors.textMuted),
            ),
            const SizedBox(height: 16),
            
            const CustomTextField(
              hintText: 'Mount Fuji',
              prefixIcon: Icon(Icons.flag, color: AppColors.success),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Map preview placeholder
            const SimulatedMap(height: 160),
            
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
            text: 'Plan →',
            onPressed: () => context.push('/itinerary'),
          ),
        ),
      ),
    );
  }
}
