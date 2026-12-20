import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../nutrition/data/nutrition_providers.dart';
import '../../workout/data/workout_providers.dart';
import '../domain/report_data.dart';

/// Shows, shares and prints a PDF. The real one uses the printing package
/// (Android's share menu and print screen); tests give a pretend one.
abstract class PdfOutput {
  Widget preview(Uint8List bytes);
  Future<void> share(Uint8List bytes, String fileName);
  Future<void> printPdf(Uint8List bytes, String fileName);
}

class PrintingPdfOutput implements PdfOutput {
  const PrintingPdfOutput();

  @override
  Widget preview(Uint8List bytes) => PdfPreview(
    build: (_) async => bytes,
    useActions: false,
    canChangePageFormat: false,
    canChangeOrientation: false,
    canDebug: false,
    scrollViewDecoration: const BoxDecoration(color: Colors.black),
    pdfPreviewPageDecoration: const BoxDecoration(color: Colors.white),
  );

  @override
  Future<void> share(Uint8List bytes, String fileName) =>
      Printing.sharePdf(bytes: bytes, filename: fileName);

  @override
  Future<void> printPdf(Uint8List bytes, String fileName) =>
      Printing.layoutPdf(onLayout: (_) async => bytes, name: fileName);
}

final pdfOutputProvider = Provider<PdfOutput>(
  (ref) => const PrintingPdfOutput(),
);

/// Loads report data from the same servers as the Meals and Workout tabs.
final reportLoaderProvider = Provider<ReportLoader>(
  (ref) => ReportLoader(
    food: ref.watch(nutritionControllerProvider).repo,
    workouts: ref.watch(workoutControllerProvider).repo,
  ),
);
