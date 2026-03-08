import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/buttons.dart';
import '../../shared/widgets/simulated_map.dart';

class StartDayScreen extends StatelessWidget {
  const StartDayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
        title: Text('Day 1 — Kyoto', style: Theme.of(context).textTheme.titleLarge),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: Column(
        children: [
          SimulatedMap(
            height: MediaQuery.of(context).size.height * 0.45,
            borderRadius: BorderRadius.zero,
            overlay: Stack(
              children: [
                Center(
                  child: CustomPaint(
                    size: const Size(200, 200),
                    painter: RouteLinePainter(),
                  ),
                ),
                _buildMapPin(context, '1', 100, 150),
                _buildMapPin(context, '2', 200, 80),
                _buildMapPin(context, '3', 280, 200),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenMargin, vertical: 16),
              children: [
                _buildStopRow(context, '1', 'Kyoto Station', '0 km'),
                _buildStopDivider(),
                _buildStopRow(context, '2', 'Fushimi Inari Taisha', '4.2 km'),
                _buildStopDivider(),
                _buildStopRow(context, '3', 'Kiyomizu-dera', '3.8 km'),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.all(16),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.border, width: 1)),
        ),
        child: SafeArea(
          child: Row(
            children: [
              Expanded(
                child: CustomButton(
                  text: 'Customize',
                  variant: CustomButtonVariant.secondary,
                  onPressed: () {},
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: CustomButton(
                  text: 'Start →',
                  onPressed: () => context.push('/live-nav'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMapPin(BuildContext context, String number, double top, double left) {
    return Positioned(
      top: top,
      left: left,
      child: GestureDetector(
        onTap: () => context.push('/location'),
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: AppColors.primary,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.3),
                blurRadius: 8,
                spreadRadius: 2,
              )
            ],
          ),
          alignment: Alignment.center,
          child: Text(
            number,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
          ),
        ),
      ),
    );
  }

  Widget _buildStopRow(BuildContext context, String number, String name, String distance) {
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: Text(
            number,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            name,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        Text(
          distance,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
        ),
      ],
    );
  }

  Widget _buildStopDivider() {
    return Padding(
      padding: const EdgeInsets.only(left: 11, top: 4, bottom: 4),
      child: SizedBox(
        height: 20,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Container(
            width: 2,
            height: 20,
            color: AppColors.border,
          ),
        ),
      ),
    );
  }
}

class RouteLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.primary
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;

    final path = Path();
    path.moveTo(-50, -20);
    path.quadraticBezierTo(50, 0, 50, -90);
    path.quadraticBezierTo(100, -50, 130, 30);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
