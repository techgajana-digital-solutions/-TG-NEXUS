import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Wraps a [DataTable] in vertical and horizontal scroll views while ensuring
/// the table stretches to fill the full available width when the viewport is
/// wider than [minWidth], eliminating blank space on the right side.
class FullWidthTableContainer extends StatelessWidget {
  const FullWidthTableContainer({
    super.key,
    required this.minWidth,
    required this.child,
  });

  final double minWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final effectiveWidth = constraints.hasBoundedWidth
            ? math.max(minWidth, constraints.maxWidth)
            : minWidth;
        return SingleChildScrollView(
          scrollDirection: Axis.vertical,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: effectiveWidth),
              child: child,
            ),
          ),
        );
      },
    );
  }
}
