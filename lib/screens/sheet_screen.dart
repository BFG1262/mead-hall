import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../character.dart';
import '../sheet_pdf.dart';
import '../widgets/game.dart';

/// Preview of the printable character sheet, with Print and Save buttons.
class SheetScreen extends StatelessWidget {
  final Character character;
  const SheetScreen({super.key, required this.character});

  @override
  Widget build(BuildContext context) {
    final safeName = character.name.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').trim();
    return GameScaffold(
      title: 'Character sheet - ${character.name}',
      body: PdfPreview(
        build: (format) => buildSheetPdf(character, format: format),
        initialPageFormat: PdfPageFormat.a4,
        pageFormats: const {'A4': PdfPageFormat.a4, 'Letter': PdfPageFormat.letter},
        canChangeOrientation: false,
        canDebug: false,
        pdfFileName: '${safeName.isEmpty ? 'character' : safeName} - Mead Hall.pdf',
        scrollViewDecoration: const BoxDecoration(color: Colors.transparent),
      ),
    );
  }
}
