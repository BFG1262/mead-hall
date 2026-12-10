import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../character.dart';
import '../sheet_pdf.dart';
import '../theme.dart';
import '../widgets/game.dart';

/// Preview of the printable character sheet, with Print and Save buttons.
class SheetScreen extends StatefulWidget {
  final Character character;
  const SheetScreen({super.key, required this.character});

  @override
  State<SheetScreen> createState() => _SheetScreenState();
}

class _SheetScreenState extends State<SheetScreen> {
  bool reference = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.character;
    final safeName = c.name.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').trim();
    return GameScaffold(
      title: 'Character sheet - ${c.name}',
      actions: [
        const Text('ADD RULES REFERENCE PAGES', style: TextStyle(fontFamily: titleFont, fontSize: 12)),
        Switch(value: reference, onChanged: (v) => setState(() => reference = v)),
        const SizedBox(width: 12),
      ],
      body: PdfPreview(
        key: ValueKey(reference),
        build: (format) => buildSheetPdf(c, format: format, includeReference: reference),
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
