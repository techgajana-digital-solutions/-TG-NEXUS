import 'package:flutter/material.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';

/// Displays the Techgajana (TG) logo from `assets/images/tg logo.jpeg` with
/// rounded corners and a graceful fallback badge if the asset cannot be loaded.
class TgLogo extends StatelessWidget {
  const TgLogo({
    super.key,
    this.size = 44,
    this.borderRadius = 10,
  });

  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.asset(
        'assets/images/tg logo.jpeg',
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: AppTheme.primary,
            borderRadius: BorderRadius.circular(borderRadius),
          ),
          alignment: Alignment.center,
          child: Text(
            'TG',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: size * 0.36,
            ),
          ),
        ),
      ),
    );
  }
}
