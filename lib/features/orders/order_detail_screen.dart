// lib/features/orders/order_detail_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/brandkit/app_breakpoints.dart';
import '../../core/brandkit/app_colors.dart';
import '../../core/brandkit/app_text_styles.dart';
import '../../core/brandkit/app_theme.dart';
import '../../core/brandkit/app_theme_colors.dart';
import '../../core/constants.dart';
import '../../core/repositories/order_repository.dart';
import 'data/order_model.dart';

class OrderDetailScreen extends ConsumerWidget {
  final String orderId;
  final OrderModel? initialOrder;

  const OrderDetailScreen({
    super.key,
    required this.orderId,
    this.initialOrder,
  });

  Color _statusColor(OrderStatus status) {
    switch (status) {
      case OrderStatus.completed:
        return AppColors.success;
      case OrderStatus.pending:
        return AppColors.pending;
      case OrderStatus.cancelled:
        return AppColors.error;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;

    return Scaffold(
      backgroundColor: colors.scaffold,
      body: SafeArea(
        child: FutureBuilder<OrderModel>(
          future: ref.read(orderRepositoryProvider).getTicketById(orderId),
          initialData: initialOrder,
          builder: (context, snapshot) {
            final order = snapshot.data ?? initialOrder;

            if (order == null && snapshot.connectionState == ConnectionState.waiting) {
              return Center(
                child: CircularProgressIndicator(color: colors.primaryRed),
              );
            }

            if (order == null) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Order not found', style: TextStyle(color: colors.textPrimary)),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: () => context.pop(),
                      child: const Text('Go Back'),
                    ),
                  ],
                ),
              );
            }

            final statusColor = _statusColor(order.status);

            return Column(
              children: [
                // ── App Bar ───────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 24, 12),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go('/orders');
                          }
                        },
                        icon: Icon(Icons.arrow_back_ios_new_rounded, color: colors.textPrimary),
                        style: IconButton.styleFrom(
                          backgroundColor: colors.card,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                            side: BorderSide(color: colors.border),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Order Details',
                              style: AppTextStyles.headingM(colors.textPrimary),
                            ),
                            Text(
                              order.id,
                              style: AppTextStyles.bodyXS(colors.textMuted),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                          border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                        ),
                        child: Text(
                          order.statusLabel.toUpperCase(),
                          style: AppTextStyles.bodyXS(statusColor).copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Body Scroll ─────────────────────────────────────────
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(context.gutter, 8, context.gutter, 40),
                    children: [
                      // ── Location & Metadata Card ──────────────────────
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: colors.card,
                          borderRadius: BorderRadius.circular(AppTheme.radiusL),
                          border: Border.all(color: colors.border),
                          boxShadow: colors.cardShadow,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(Icons.storefront_rounded, size: 20, color: colors.primaryRed),
                                    const SizedBox(width: 8),
                                    Text(
                                      order.businessName ?? 'Arcade Hub',
                                      style: AppTextStyles.semibold(colors.textPrimary, size: 15),
                                    ),
                                  ],
                                ),
                                if (order.invoice != null)
                                  Text(
                                    'Invoice #${order.invoice}',
                                    style: AppTextStyles.bodyXS(colors.textMuted),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Divider(color: colors.border, height: 1),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('TABLE / SPOT', style: AppTextStyles.label(colors.textMuted)),
                                    const SizedBox(height: 4),
                                    Text(
                                      order.spot != null && order.spot!.isNotEmpty ? 'Table ${order.spot}' : 'Dine-In',
                                      style: AppTextStyles.semibold(colors.textPrimary, size: 14),
                                    ),
                                  ],
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text('ORDER DATE', style: AppTextStyles.label(colors.textMuted)),
                                    const SizedBox(height: 4),
                                    Text(
                                      order.date,
                                      style: AppTextStyles.bodyS(colors.textPrimary),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      // ── Itemized Order Receipt ────────────────────────
                      Text('ITEMIZED RECEIPT', style: AppTextStyles.label(colors.textMuted)),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: colors.card,
                          borderRadius: BorderRadius.circular(AppTheme.radiusL),
                          border: Border.all(color: colors.border),
                          boxShadow: colors.cardShadow,
                        ),
                        child: Column(
                          children: [
                            for (int i = 0; i < order.items.length; i++) ...[
                              _buildReceiptItem(colors, order.items[i]),
                              if (i < order.items.length - 1)
                                Divider(color: colors.border, height: 16),
                            ],
                            const SizedBox(height: 16),
                            Divider(color: colors.border, thickness: 1.5),
                            const SizedBox(height: 14),

                            // Total summary rows
                            if (order.discount != null && order.discount! > 0) ...[
                              _buildSummaryRow(
                                colors,
                                'Discount',
                                '- ${AppConstants.currencySymbol} ${order.discount!.toStringAsFixed(0)}',
                                color: AppColors.success,
                              ),
                              const SizedBox(height: 8),
                            ],
                            _buildSummaryRow(
                              colors,
                              'Grand Total',
                              '${AppConstants.currencySymbol} ${AppConstants.amount(order.total)}',
                              isTotal: true,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 28),

                      // ── Payment Badge ─────────────────────────────────
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        decoration: BoxDecoration(
                          color: colors.cardElevated,
                          borderRadius: BorderRadius.circular(AppTheme.radiusM),
                          border: Border.all(color: colors.border),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.payment_rounded, color: colors.primaryRed, size: 20),
                            const SizedBox(width: 12),
                            Text(
                              'Payment Method',
                              style: AppTextStyles.bodyM(colors.textMuted),
                            ),
                            const Spacer(),
                            Text(
                              (order.paymentMethod ?? 'Cash').toUpperCase(),
                              style: AppTextStyles.semibold(colors.textPrimary, size: 14),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildReceiptItem(AppThemeColors colors, OrderItem item) {
    final priceStr = item.price != null
        ? '${AppConstants.currencySymbol} ${AppConstants.amount(item.price! * item.qty)}'
        : '';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: colors.primaryRed.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(AppTheme.radiusSM),
          ),
          child: Text(
            '${item.qty}x',
            style: AppTextStyles.semibold(colors.primaryRed, size: 12),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.name,
                style: AppTextStyles.semibold(colors.textPrimary, size: 14),
              ),
              if (item.variant != null)
                Text(
                  item.variant!,
                  style: AppTextStyles.bodyXS(colors.textMuted),
                ),
            ],
          ),
        ),
        if (priceStr.isNotEmpty)
          Text(
            priceStr,
            style: AppTextStyles.semibold(colors.textPrimary, size: 14),
          ),
      ],
    );
  }

  Widget _buildSummaryRow(AppThemeColors colors, String label, String value, {bool isTotal = false, Color? color}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: isTotal
              ? AppTextStyles.headingS(colors.textPrimary)
              : AppTextStyles.bodyM(colors.textMuted),
        ),
        Text(
          value,
          style: isTotal
              ? AppTextStyles.bold(color ?? colors.primaryRed, size: 20)
              : AppTextStyles.semibold(color ?? colors.textPrimary, size: 14),
        ),
      ],
    );
  }
}
