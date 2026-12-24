import 'package:flutter/material.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';

class TablePaginationBar extends StatelessWidget {
  const TablePaginationBar({
    super.key,
    required this.totalItems,
    required this.currentPage,
    required this.rowsPerPage,
    required this.onPageChanged,
  });

  final int totalItems;
  final int currentPage;
  final int rowsPerPage;
  final ValueChanged<int> onPageChanged;

  @override
  Widget build(BuildContext context) {
    final totalPages = (totalItems / rowsPerPage).ceil().clamp(1, 9999);
    final start = totalItems == 0 ? 0 : (currentPage * rowsPerPage) + 1;
    final end = ((currentPage + 1) * rowsPerPage).clamp(0, totalItems);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceSubtle,
        border: Border(top: BorderSide(color: AppTheme.border)),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(14)),
      ),
      child: Row(
        children: [
          Text(
            'Showing $start–$end of $totalItems records',
            style: const TextStyle(
              fontSize: 12.5,
              color: AppTheme.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
          const Spacer(),
          Text(
            'Page ${currentPage + 1} of $totalPages',
            style: const TextStyle(
              fontSize: 12.5,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(width: 12),
          IconButton(
            tooltip: 'Previous Page',
            onPressed:
                currentPage > 0 ? () => onPageChanged(currentPage - 1) : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          IconButton(
            tooltip: 'Next Page',
            onPressed: currentPage + 1 < totalPages
                ? () => onPageChanged(currentPage + 1)
                : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

