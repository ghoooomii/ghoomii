import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';

class SimulatedMap extends StatelessWidget {
  final double height;
  final Widget? overlay;
  final BorderRadiusGeometry? borderRadius;

  const SimulatedMap({
    super.key,
    required this.height,
    this.overlay,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: borderRadius ?? BorderRadius.circular(AppRadius.card),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFEFF6FF), Color(0xFFDBEAFE)], // Blue tinted gradient
        ),
      ),
      child: overlay ?? const DefaultMapOverlay(),
    );
  }
}

class DefaultMapOverlay extends StatelessWidget {
  const DefaultMapOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.2),
              blurRadius: 10,
              spreadRadius: 2,
            )
          ],
        ),
        child: const Icon(
          Icons.location_on,
          color: AppColors.primary,
          size: 24,
        ),
      ),
    );
  }
}
