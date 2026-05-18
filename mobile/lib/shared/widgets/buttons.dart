import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';

enum CustomButtonVariant { primary, secondary, success }

class CustomButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final CustomButtonVariant variant;
  final bool fullWidth;
  final double height;

  const CustomButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.variant = CustomButtonVariant.primary,
    this.fullWidth = true,
    this.height = 52.0,
  });

  @override
  Widget build(BuildContext context) {
    Color bgColor;
    Color textColor;

    switch (variant) {
      case CustomButtonVariant.primary:
        bgColor = AppColors.primary;
        textColor = Colors.white;
        break;
      case CustomButtonVariant.secondary:
        bgColor = AppColors.surface;
        textColor = AppColors.textPrimary;
        break;
      case CustomButtonVariant.success:
        bgColor = AppColors.success;
        textColor = Colors.white;
        break;
    }

    Widget child = ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: bgColor,
        foregroundColor: textColor,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.btn),
        ),
        minimumSize: Size(fullWidth ? double.infinity : 0, height),
        textStyle: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: textColor,
              fontWeight: FontWeight.w600,
              fontSize: 16,
            ),
      ),
      child: Text(text),
    );

    return child;
  }
}

class ActionIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onPressed;
  final bool isDestructive;

  const ActionIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.isDestructive = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: isDestructive ? AppColors.dangerBg : AppColors.addBg,
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Icon(
          icon,
          size: 18,
          color: isDestructive ? AppColors.danger : AppColors.primary,
        ),
      ),
    );
  }
}
