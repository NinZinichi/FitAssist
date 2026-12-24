import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/back_pill.dart';
import '../../../core/widgets/glow_scaffold.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/secondary_button.dart';
import '../data/report_providers.dart';
import 'reports_screen.dart';

/// The PDF preview (Allen, 2026-12-20): the pages, then Share (Android's
/// share menu: Files, Drive, Gmail, Messenger...) and Print (also "Save as
/// PDF").
class ReportPdfScreen extends ConsumerWidget {
  const ReportPdfScreen({super.key, required this.file});

  final ReportPdfFile file;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final output = ref.watch(pdfOutputProvider);
    return GlowScaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [BackPill(onPressed: () => context.pop())]),
              const SizedBox(height: 14),
              Text(
                'PDF Report · Last ${file.days} days',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                file.fileName,
                key: const Key('report-pdf-name'),
                style: const TextStyle(
                  color: AppColors.glowTextMuted,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: output.preview(file.bytes),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: GradientButton(
                      key: const Key('report-pdf-share'),
                      label: 'Share',
                      icon: Icons.share_outlined,
                      onPressed: () => output.share(file.bytes, file.fileName),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SecondaryButton(
                      key: const Key('report-pdf-print'),
                      label: 'Print',
                      onPressed: () =>
                          output.printPdf(file.bytes, file.fileName),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
