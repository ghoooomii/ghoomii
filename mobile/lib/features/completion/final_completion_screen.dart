import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/buttons.dart';
import '../../shared/widgets/simulated_map.dart';

class FinalCompletionScreen extends StatefulWidget {
  const FinalCompletionScreen({super.key});

  @override
  State<FinalCompletionScreen> createState() => _FinalCompletionScreenState();
}

class _FinalCompletionScreenState extends State<FinalCompletionScreen> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _scaleAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.elasticOut,
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFEFF6FF), Color(0xFFF0FDF4)], // Very light blue to green
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              children: [
                const SizedBox(height: AppSpacing.xl),
                // Trophy Icon
                ScaleTransition(
                  scale: _scaleAnimation,
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x19FF6B3D),
                          blurRadius: 24,
                          spreadRadius: 8,
                        )
                      ],
                    ),
                    child: const Icon(
                      Icons.emoji_events,
                      color: AppColors.secondary,
                      size: 60,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text('Trip Complete!', style: Theme.of(context).textTheme.displayLarge),
                const SizedBox(height: 8),
                Text('Kyoto Autumn', style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontSize: 18, color: AppColors.textSecondary)),
                const SizedBox(height: AppSpacing.xl),
                
                const SimulatedMap(height: 240, borderRadius: BorderRadius.zero),
                
                const SizedBox(height: AppSpacing.xl),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenMargin),
                  child: GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 16,
                    childAspectRatio: 1.5,
                    children: [
                      _buildStatTile(context, '3', 'Days Explored'),
                      _buildStatTile(context, '12', 'Total Places'),
                      _buildStatTile(context, '24 km', 'Total Distance'),
                      _buildStatTile(context, '34', 'Memories Added'),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenMargin),
                  child: GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 16,
                    children: [
                      _buildRotatedImage(2),
                      _buildRotatedImage(-2),
                      _buildRotatedImage(-1),
                      _buildRotatedImage(3),
                    ],
                  ),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.all(16),
        color: Colors.white,
        child: SafeArea(
          child: CustomButton(
            text: 'Back to Home',
            variant: CustomButtonVariant.secondary,
            onPressed: () => context.go('/'),
          ),
        ),
      ),
    );
  }

  Widget _buildStatTile(BuildContext context, String value, String label) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.btn),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 10,
            offset: Offset(0, 2),
          )
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  color: AppColors.primary,
                  fontFamily: 'DM Mono',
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

  Widget _buildRotatedImage(double angleDegrees) {
    return Transform.rotate(
      angle: angleDegrees * 3.14159 / 180,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: const LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFFDBEAFE), Color(0xFFEFF6FF)],
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1A000000),
              blurRadius: 8,
              offset: Offset(0, 4),
            )
          ],
        ),
      ),
    );
  }
}
