// lib/features/cart/widgets/promo_code_box.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/brandkit/app_colors.dart';
import '../../../core/brandkit/app_theme_colors.dart';
import '../../../core/constants.dart';
import '../cart_provider.dart';

/// Shared Promo / Coupon code input & applied-discount chips used in both
/// [CartScreen] and [CheckoutScreen].
class PromoCodeBox extends ConsumerStatefulWidget {
  final VoidCallback? onChanged;

  const PromoCodeBox({super.key, this.onChanged});

  @override
  ConsumerState<PromoCodeBox> createState() => _PromoCodeBoxState();
}

class _PromoCodeBoxState extends ConsumerState<PromoCodeBox> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    final ok = await ref.read(cartPromoProvider.notifier).applyCode(text);
    if (ok) {
      _ctrl.clear();
      widget.onChanged?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final promo = ref.watch(cartPromoProvider);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
        boxShadow: colors.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PROMO OR COUPON CODE',
            style: GoogleFonts.dmSans(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.9,
              color: colors.textMuted,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  textCapitalization: TextCapitalization.characters,
                  style: GoogleFonts.dmSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                  onChanged: (_) =>
                      ref.read(cartPromoProvider.notifier).clearError(),
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    hintText: 'e.g. SAVE10, DASHAIN10',
                    hintStyle: TextStyle(color: colors.textMuted, fontSize: 13),
                    isDense: true,
                    filled: true,
                    fillColor: colors.scaffold,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: colors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: colors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: colors.primaryRed),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 44,
                child: FilledButton(
                  onPressed: promo.isValidating ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.primaryRed,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  child: promo.isValidating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Apply',
                          style: GoogleFonts.dmSans(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                ),
              ),
            ],
          ),
          if (promo.errorMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              promo.errorMessage!,
              style: GoogleFonts.dmSans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: colors.primaryRed,
              ),
            ),
          ],
          if (promo.appliedCoupons.isNotEmpty ||
              promo.couponCodes.isNotEmpty ||
              promo.offerCode != null ||
              (promo.offerDiscount > 0 && promo.offerName != null)) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (promo.appliedCoupons.isNotEmpty)
                  for (final c in promo.appliedCoupons)
                    _CodeChip(
                      label:
                          '${c.code} (-${AppConstants.currency} ${AppConstants.amount(c.discount)})',
                      onRemove: () async {
                        await ref
                            .read(cartPromoProvider.notifier)
                            .removeCoupon(c.code);
                        widget.onChanged?.call();
                      },
                    )
                else
                  for (final code in promo.couponCodes)
                    _CodeChip(
                      label: code,
                      onRemove: () async {
                        await ref
                            .read(cartPromoProvider.notifier)
                            .removeCoupon(code);
                        widget.onChanged?.call();
                      },
                    ),
                if (promo.offerCode != null)
                  _CodeChip(
                    label:
                        '${promo.offerCode} (-${AppConstants.currency} ${AppConstants.amount(promo.offerDiscount)})',
                    onRemove: () async {
                      await ref
                          .read(cartPromoProvider.notifier)
                          .removeOfferCode();
                      widget.onChanged?.call();
                    },
                  )
                else if (promo.offerDiscount > 0 && promo.offerName != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: AppColors.success.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.bolt_rounded,
                          size: 14,
                          color: AppColors.success,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${promo.offerName} (-${AppConstants.currency} ${AppConstants.amount(promo.offerDiscount)})',
                          style: GoogleFonts.dmSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.success,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CodeChip extends StatelessWidget {
  final String label;
  final VoidCallback onRemove;

  const _CodeChip({required this.label, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 10, right: 6, top: 5, bottom: 5),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.local_offer_rounded,
              size: 13, color: AppColors.success),
          const SizedBox(width: 5),
          Text(
            label,
            style: GoogleFonts.dmSans(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.success,
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onRemove,
            child: const Icon(Icons.close_rounded,
                size: 15, color: AppColors.success),
          ),
        ],
      ),
    );
  }
}
