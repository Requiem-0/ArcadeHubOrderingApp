// lib/features/table/scan_table_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/brandkit/app_theme_colors.dart';
import '../../core/repositories/table_repository.dart';
import '../../core/utils/app_toast.dart';

/// Scan the QR on a table to tell the venue where you are sitting.
class ScanTableScreen extends ConsumerStatefulWidget {
  const ScanTableScreen({super.key});

  @override
  ConsumerState<ScanTableScreen> createState() => _ScanTableScreenState();
}

class _ScanTableScreenState extends ConsumerState<ScanTableScreen> {
  final _scanner = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  final _manual = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _scanner.dispose();
    _manual.dispose();
    super.dispose();
  }

  Future<void> _handle(String raw) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final table = await ref.read(tableSessionProvider.notifier).scan(raw);
      HapticFeedback.mediumImpact();
      if (!mounted) return;
      AppToast.showSuccess(context, 'You are at ${table.name}');
      context.pop();
    } on TableScanException catch (e) {
      if (mounted) AppToast.showError(context, e.message);
    } finally {
      // A short pause so the same code is not read again at once.
      await Future<void>.delayed(const Duration(seconds: 2));
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Scaffold(
      backgroundColor: colors.scaffold,
      appBar: AppBar(
        backgroundColor: colors.scaffold,
        elevation: 0,
        title: Text(
          'Scan your table',
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.w800,
            color: colors.textPrimary,
          ),
        ),
        iconTheme: IconThemeData(color: colors.textPrimary),
      ),
      body: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MobileScanner(
                      controller: _scanner,
                      onDetect: (capture) {
                        final raw = capture.barcodes
                            .map((b) => b.rawValue)
                            .whereType<String>()
                            .firstOrNull;
                        if (raw != null) _handle(raw);
                      },
                      errorBuilder: (context, error) => Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'The camera is not available. Allow camera access, '
                            'or paste the table code below.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.dmSans(
                              color: colors.textMuted,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Center(
                      child: Container(
                        width: 220,
                        height: 220,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: colors.primaryRed,
                            width: 3,
                          ),
                        ),
                      ),
                    ),
                    if (_busy)
                      const Center(child: CircularProgressIndicator()),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              16 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Column(
              children: [
                Text(
                  'Point the camera at the QR code on your table.',
                  style: GoogleFonts.dmSans(
                    fontSize: 13,
                    color: colors.textMuted,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _manual,
                        decoration: InputDecoration(
                          hintText: 'Or paste the table code',
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed:
                          _busy ? null : () => _handle(_manual.text.trim()),
                      child: const Text('Go'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
