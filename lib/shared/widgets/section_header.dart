// lib/shared/widgets/section_header.dart
import 'package:flutter/material.dart';
import '../../core/brandkit/app_text_styles.dart';
import '../../core/brandkit/app_theme_colors.dart';

class SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const SectionHeader({super.key, required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(title, style: AppTextStyles.headingS(colors.textPrimary)),
        ?trailing,
      ],
    );
  }
}
