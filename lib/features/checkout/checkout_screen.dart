// lib/features/checkout/checkout_screen.dart
import '../../core/repositories/table_repository.dart';
import '../table/table_session_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/brandkit/app_breakpoints.dart';
import '../../core/brandkit/app_colors.dart';
import '../../core/brandkit/app_theme_colors.dart';
import '../../core/constants.dart';
import '../../features/cart/cart_provider.dart';
import '../../features/cart/widgets/promo_code_box.dart';
import '../../core/network/api_client.dart';
import '../../core/repositories/order_repository.dart';
import '../../core/utils/app_toast.dart';
import '../../shared/widgets/primary_button.dart';

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  bool _loading = false;
  final _spotCtrl = TextEditingController();
  String _paymentMethod = 'Cash / Card at Table';

  final List<String> _paymentMethods = [
    'Cash / Card at Table',
    'eSewa / Khalti Digital QR',
    'Fonepay QR',
  ];

  @override
  void initState() {
    super.initState();
    // A scanned table fills the spot, which the customer can still change.
    final table = ref.read(tableSessionProvider);
    if (table != null) _spotCtrl.text = table.shortName;
    Future.microtask(
      () => ref.read(cartPromoProvider.notifier).refreshForCart(),
    );
  }

  @override
  void dispose() {
    _spotCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final cart = ref.watch(cartProvider);
    final items = cart.values.toList();
    final promo = ref.watch(cartPromoProvider);

    final subtotal = ref.watch(cartSubtotalProvider);
    final couponSaving = promo.couponDiscount;
    final offerSaving = promo.offerDiscount;
    final effectiveDiscount = ref.watch(cartDiscountProvider);
    final tax = ref.watch(cartVatProvider);
    final total = ref.watch(cartGrandTotalProvider);

    return Scaffold(
      backgroundColor: colors.scaffold,
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Container(
              padding: const EdgeInsets.fromLTRB(16, 16, 20, 16),
              decoration: BoxDecoration(
                color: colors.scaffold,
                border: Border(bottom: BorderSide(color: colors.border)),
              ),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/cart');
                      }
                    },
                    icon: Icon(Icons.arrow_back, color: colors.textPrimary),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Checkout',
                    style: GoogleFonts.outfit(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: colors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),

            // Content
            Expanded(
              child: ListView(
                padding: EdgeInsets.symmetric(horizontal: context.gutter, vertical: 20),
                children: [
                  // Waiter / water / bill, when a table has been scanned
                  const TableSessionBar(margin: EdgeInsets.only(bottom: 14)),
                  // Spot / Location Selection
                  Text(
                    'YOUR SPOT / TABLE',
                    style: GoogleFonts.dmSans(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.0,
                      color: colors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _spotCtrl,
                    style: TextStyle(color: colors.textPrimary),
                    decoration: InputDecoration(
                      hintText: 'e.g. Table 4, Counter...',
                      hintStyle: TextStyle(color: colors.textMuted),
                      filled: true,
                      fillColor: colors.card,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: colors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: colors.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: colors.primaryRed),
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Payment Method
                  Text(
                    'PAYMENT METHOD',
                    style: GoogleFonts.dmSans(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.0,
                      color: colors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Column(
                    children: _paymentMethods.map((pm) {
                      final isSelected = _paymentMethod == pm;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: InkWell(
                          onTap: () => setState(() => _paymentMethod = pm),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? colors.primaryRed.withValues(alpha: 0.1)
                                  : colors.card,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected
                                    ? colors.primaryRed
                                    : colors.border,
                              ),
                              boxShadow: colors.cardShadow,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isSelected
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_off,
                                  color: isSelected
                                      ? colors.primaryRed
                                      : colors.textMuted,
                                  size: 20,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    pm,
                                    style: GoogleFonts.dmSans(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: colors.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 20),

                  // Promo / Coupon Code Box
                  const PromoCodeBox(),

                  const SizedBox(height: 20),

                  // Receipt card
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: colors.card,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: colors.border),
                      boxShadow: colors.cardShadow,
                    ),
                    child: Column(
                      children: [
                        Text(
                          AppConstants.appName,
                          style: GoogleFonts.outfit(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: colors.primaryRed,
                          ),
                        ),
                        Text(
                          'Order Summary',
                          style: GoogleFonts.dmSans(
                            fontSize: 11,
                            color: colors.textMuted,
                          ),
                        ),
                        Divider(color: colors.border, height: 20),

                        ...items.map((item) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${item.displayName} × ${item.quantity}',
                                          style: GoogleFonts.dmSans(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: colors.textPrimary,
                                          ),
                                        ),
                                        if (item.addonsDescription != null)
                                          Text(
                                            '+ ${item.addonsDescription}',
                                            style: GoogleFonts.dmSans(
                                              fontSize: 11,
                                              color: colors.textMuted,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    AppConstants.formatPrice(item.totalPrice),
                                    style: GoogleFonts.dmSans(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: colors.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            )),

                        Divider(color: colors.border, height: 20),

                        _ReceiptRow('Subtotal', AppConstants.formatPrice(subtotal)),
                        if (couponSaving > 0)
                          _ReceiptRow(
                            'Coupon Savings',
                            '-${AppConstants.formatPrice(couponSaving)}',
                            color: AppColors.success,
                          ),
                        if (offerSaving > 0)
                          _ReceiptRow(
                            promo.offerName ?? 'Offer Savings',
                            '-${AppConstants.formatPrice(offerSaving)}',
                            color: AppColors.success,
                          ),
                        if (couponSaving == 0 &&
                            offerSaving == 0 &&
                            effectiveDiscount > 0)
                          _ReceiptRow(
                            'Discount',
                            '-${AppConstants.formatPrice(effectiveDiscount)}',
                            color: AppColors.success,
                          ),
                        _ReceiptRow('VAT', AppConstants.formatPrice(tax)),
                        Divider(color: colors.border, height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Estimated Total',
                              style: GoogleFonts.outfit(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: colors.textPrimary,
                              ),
                            ),
                            Text(
                              AppConstants.formatPrice(total),
                              style: GoogleFonts.outfit(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: colors.primaryRed,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Offers and tax are settled by the venue, so the '
                          'final bill can differ a little.',
                          style: GoogleFonts.dmSans(
                            fontSize: 11.5,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        decoration: BoxDecoration(
          color: colors.scaffold,
          border: Border(top: BorderSide(color: colors.border)),
        ),
        child: SafeArea(
          top: false,
          child: PrimaryButton(
            label: 'Place Order',
            loading: _loading,
            onPressed: () async {
              if (cart.isEmpty) return;
              setState(() => _loading = true);
              try {
                final orderItemsPayload =
                    items.map((item) => item.toApiItem()).toList();

                await ref.read(orderRepositoryProvider).createTicket(
                      items: orderItemsPayload,
                      subtotal: subtotal,
                      totalAmount: total,
                      offerCode: promo.offerCode,
                      couponCodes: promo.couponCodes,
                      spot: _spotCtrl.text.isNotEmpty
                          ? _spotCtrl.text
                          : 'Counter Pickup',
                      paymentMethod: _paymentMethod,
                    );

                if (!mounted) return;
                ref.read(cartProvider.notifier).clear();
                ref.read(cartPromoProvider.notifier).clear();
                context.go('/order-success');
              } on ApiException catch (e) {
                if (!mounted) return;
                // The server's own reason: a code that does not apply, a
                // closed bill, an item no longer sold.
                AppToast.showError(
                  context,
                  e.statusCode == null || e.statusCode! >= 500
                      ? 'Unable to place order. Please try again.'
                      : e.message,
                );
              } catch (_) {
                if (!mounted) return;
                AppToast.showError(context, 'Unable to place order. Please check your connection.');
              } finally {
                if (mounted) setState(() => _loading = false);
              }
            },
          ),
        ),
      ),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  const _ReceiptRow(this.label, this.value, {this.color});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: GoogleFonts.dmSans(fontSize: 13, color: colors.textMuted)),
          Text(
            value,
            style: GoogleFonts.dmSans(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: color ?? colors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
