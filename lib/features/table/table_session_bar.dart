// lib/features/table/table_session_bar.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/brandkit/app_theme_colors.dart';
import '../../core/repositories/table_repository.dart';
import '../../core/utils/app_toast.dart';

/// Shows the table the customer is at, with the three things they usually
/// want from staff. Nothing at all when no table has been scanned.
class TableSessionBar extends ConsumerWidget {
  final EdgeInsetsGeometry margin;

  const TableSessionBar({
    super.key,
    this.margin = const EdgeInsets.fromLTRB(16, 0, 16, 12),
  });

  Future<void> _ask(
    BuildContext context,
    WidgetRef ref,
    String type,
    String done,
  ) async {
    HapticFeedback.lightImpact();
    try {
      await ref.read(tableSessionProvider.notifier).request(type);
      if (context.mounted) AppToast.showSuccess(context, done);
    } on TableScanException catch (e) {
      if (context.mounted) AppToast.showError(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final table = ref.watch(tableSessionProvider);
    if (table == null) return const SizedBox.shrink();
    final colors = context.appColors;

    Widget action(IconData icon, String label, String type, String done) {
      return Expanded(
        child: OutlinedButton.icon(
          onPressed: () => _ask(context, ref, type, done),
          icon: Icon(icon, size: 16),
          label: Text(label),
          style: OutlinedButton.styleFrom(
            foregroundColor: colors.textPrimary,
            side: BorderSide(color: colors.border),
            padding: const EdgeInsets.symmetric(vertical: 8),
            textStyle: GoogleFonts.dmSans(
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    return Container(
      margin: margin,
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 12),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.primaryRed.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.table_restaurant_rounded,
                  size: 18, color: colors.primaryRed),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'You are at ${table.name}',
                  style: GoogleFonts.outfit(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
              ),
              TextButton(
                onPressed: () =>
                    ref.read(tableSessionProvider.notifier).leave(),
                child: Text(
                  'Leave table',
                  style: GoogleFonts.dmSans(
                    fontSize: 12,
                    color: colors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              action(Icons.notifications_active_outlined, 'Waiter', 'waiter',
                  'A waiter is on the way'),
              const SizedBox(width: 8),
              action(Icons.water_drop_outlined, 'Water', 'water',
                  'Water is on the way'),
              const SizedBox(width: 8),
              action(Icons.receipt_long_outlined, 'Bill', 'bill',
                  'The bill is coming'),
            ],
          ),
        ],
      ),
    );
  }
}
