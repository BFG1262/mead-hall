import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'character.dart';
import 'content.dart';
import 'rules.dart';
import 'sheet_art.dart';

/// Unofficial fan content notice requested by the Wizards Fan Content Policy.
const fanContentNotice =
    'Mead Hall is unofficial Fan Content permitted under the Fan Content Policy. Not approved/endorsed by '
    'Wizards. Portions of the materials used are property of Wizards of the Coast. ©Wizards of the Coast LLC.';

const _ink = PdfColors.black;
const _grey = PdfColor.fromInt(0xFF666666);
const _line = PdfColor.fromInt(0xFF222222);

/// Keeps text inside the PDF fonts' character set.
String _t(String s) {
  const map = {
    '‘': "'", '’': "'", '“': '"', '”': '"', '–': '-', '—': '-',
    '…': '...', '•': '-', '×': 'x', '−': '-', ' ': ' ', '★': '*',
  };
  final b = StringBuffer();
  for (final ch in s.replaceAll('**', '').runes) {
    final c = String.fromCharCode(ch);
    if (map.containsKey(c)) {
      b.write(map[c]);
    } else if (ch < 256) {
      b.write(c);
    }
  }
  return b.toString();
}

String _cut(String s, int max) => s.length <= max ? s : '${s.substring(0, max - 3)}...';

class _Fonts {
  final pw.Font title, body, bold;
  _Fonts(this.title, this.body, this.bold);
}

/// Builds a printable character sheet laid out like the original: main page,
/// details page and (for casters) a spell page. Optionally adds reference pages
/// with the full text of features, traits and spells.
Future<Uint8List> buildSheetPdf(Character c,
    {PdfPageFormat format = PdfPageFormat.a4, bool includeReference = false}) async {
  final f = _Fonts(pw.Font.helveticaBold(), pw.Font.helvetica(), pw.Font.helveticaBold());
  final s = Sheet(c);
  final doc = pw.Document(title: '${c.name} - Mead Hall character sheet', author: 'Mead Hall');
  final theme = pw.ThemeData.withFont(base: f.body, bold: f.bold);

  pw.PageTheme page({double margin = 30}) => pw.PageTheme(
        pageFormat: format,
        margin: pw.EdgeInsets.all(margin),
        theme: theme,
        buildBackground: (_) => pw.FullPage(ignoreMargins: true, child: pw.CustomPaint(painter: pageFrame)),
      );

  // Same three pages as the original sheet: main, details, spells.
  doc.addPage(pw.Page(pageTheme: page(), build: (_) => _mainPage(s, f)));
  doc.addPage(pw.Page(pageTheme: page(), build: (_) => _detailsPage(s, f)));
  if (s.isCaster) {
    doc.addPage(pw.Page(pageTheme: page(), build: (_) => _spellPage(s, f)));
  }
  // Optional rules reference: the full text of every feature, trait and spell.
  if (includeReference) {
    doc.addPage(pw.MultiPage(
      pageTheme: page(margin: 36),
      footer: (ctx) => _footer(f, '${c.name} - reference'),
      build: (_) => _detailPages(s, f),
    ));
  }
  return doc.save();
}

// ---------------------------------------------------------------- pieces

pw.Widget _label(_Fonts f, String text, {double size = 6.5, PdfColor color = _grey}) =>
    pw.Text(_t(text.toUpperCase()), textAlign: pw.TextAlign.center, style: pw.TextStyle(font: f.bold, fontSize: size, color: color, letterSpacing: 0.6));

pw.Widget _box({required pw.Widget child, pw.EdgeInsets padding = const pw.EdgeInsets.all(5), double? height, double? width}) =>
    pw.CustomPaint(
      painter: (g, size) => notchedBox(g, size),
      child: pw.Container(width: width, height: height, padding: padding, child: child),
    );

pw.Widget _titled(_Fonts f, String title, pw.Widget child, {bool fill = false}) => pw.CustomPaint(
      painter: (g, size) => notchedBox(g, size),
      child: pw.Padding(
        padding: const pw.EdgeInsets.fromLTRB(6, 6, 6, 3),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
          if (fill) pw.Expanded(child: child) else child,
          pw.SizedBox(height: 3),
          pw.Center(child: _label(f, title, size: 6.5, color: _ink)),
        ]),
      ),
    );

pw.Widget _dot(bool filled, {double size = 6}) => pw.Container(
      width: size,
      height: size,
      margin: const pw.EdgeInsets.only(right: 4),
      decoration: pw.BoxDecoration(
        shape: pw.BoxShape.circle,
        color: filled ? _ink : null,
        border: pw.Border.all(color: _ink, width: 0.7),
      ),
    );

pw.Widget _field(_Fonts f, String label, String value, {double size = 9}) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.only(bottom: 1),
          decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.6))),
          child: pw.Text(_t(value.isEmpty ? ' ' : value), maxLines: 1, style: pw.TextStyle(fontSize: size)),
        ),
        pw.SizedBox(height: 1),
        _label(f, label, size: 5.5),
      ],
    );

pw.Widget _footer(_Fonts f, String left) => pw.Container(
      margin: const pw.EdgeInsets.only(top: 6),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
        pw.Expanded(child: pw.Text(_t(fanContentNotice), style: pw.TextStyle(fontSize: 5, color: _grey))),
        pw.SizedBox(width: 10),
        pw.Text(_t(left), style: pw.TextStyle(fontSize: 6, color: _grey)),
      ]),
    );

// ---------------------------------------------------------------- page 1

pw.Widget _mainPage(Sheet s, _Fonts f) {
  final c = s.c;
  return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
    // Header: name on the left, details on the right (as on the original sheet).
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
      pw.Expanded(
        flex: 4,
        child: pw.Column(children: [
          pw.CustomPaint(
            painter: scrollBanner,
            child: pw.Container(
              height: 44,
              padding: const pw.EdgeInsets.symmetric(horizontal: 26),
              alignment: pw.Alignment.center,
              child: pw.FittedBox(
                fit: pw.BoxFit.scaleDown,
                child: pw.Text(_t(_cut(c.name, 40)), maxLines: 1, style: pw.TextStyle(font: f.bold, fontSize: 17)),
              ),
            ),
          ),
          pw.SizedBox(height: 2),
          _label(f, 'Character name', color: _ink),
        ]),
      ),
      pw.SizedBox(width: 8),
      pw.Expanded(
        flex: 7,
        child: _box(
          height: 56,
          padding: const pw.EdgeInsets.fromLTRB(8, 6, 8, 4),
          child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Row(children: [
              pw.Expanded(
                  child: _field(f, 'Class & level',
                      s.multiclassed ? '${s.classLabel}${s.subclassLabel.isNotEmpty ? ' (${s.subclassLabel})' : ''}' : '${s.charClass?.name ?? ''} ${c.level}${s.subclass != null ? ' (${s.subclass!.name})' : ''}')),
              pw.SizedBox(width: 8),
              pw.Expanded(child: _field(f, 'Background', s.background?.name ?? '')),
              pw.SizedBox(width: 8),
              pw.Expanded(child: _field(f, 'Player name', '')),
            ]),
            pw.Row(children: [
              pw.Expanded(child: _field(f, s.is2024 ? 'Species' : 'Race', s.speciesName)),
              pw.SizedBox(width: 8),
              pw.Expanded(child: _field(f, 'Alignment', c.detail('alignment'))),
              pw.SizedBox(width: 8),
              pw.Expanded(child: _field(f, 'Experience points', '')),
            ]),
          ]),
        ),
      ),
    ]),
    pw.SizedBox(height: 8),
    pw.Expanded(
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.SizedBox(width: 184, child: _leftSection(s, f)),
        pw.SizedBox(width: 8),
        pw.Expanded(child: _combatColumn(s, f)),
        pw.SizedBox(width: 8),
        pw.SizedBox(width: 156, child: _rightColumn(s, f)),
      ]),
    ),
    _footer(f, '${c.rules} rules  -  Mead Hall'),
  ]);
}

pw.Widget _leftSection(Sheet s, _Fonts f) {
  final c = s.c;
  return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.SizedBox(
        width: 66,
        child: pw.Column(children: [
          for (final a in abilityKeys)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 5),
              child: pw.CustomPaint(
              painter: (g, size) => notchedBox(g, size, r: 8),
              child: pw.SizedBox(
              width: 66,
              height: 64,
              child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly, children: [
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 3),
                  child: pw.FittedBox(fit: pw.BoxFit.scaleDown, child: _label(f, abilityNames[a]!, size: 5.5, color: _ink)),
                ),
                pw.Text('${s.score(a)}', style: pw.TextStyle(font: f.bold, fontSize: 18)),
                pw.Container(
                  width: 30,
                  alignment: pw.Alignment.center,
                  padding: const pw.EdgeInsets.symmetric(vertical: 1),
                  decoration: pw.BoxDecoration(border: pw.Border.all(color: _line, width: 0.8), borderRadius: pw.BorderRadius.circular(6)),
                  child: pw.Text(signed(s.mod(a)), style: const pw.TextStyle(fontSize: 8.5)),
                ),
              ]),
            ))),
        ]),
      ),
      pw.SizedBox(width: 6),
      pw.Expanded(child: _skillColumn(s, f)),
    ]),
    _smallStat(f, 'Passive Wisdom (Perception)', '${s.passivePerception}'),
    pw.Expanded(
      child: _titled(
        f,
        'Other proficiencies & languages',
        pw.Text(
          _t(_cut([
            ...?s.charClass?.proficiencies,
            for (final p in s.parts)
              if (!p.primary) ...p.cls.multiclassProficiencies,
            ...?s.background?.tools,
            if ((s.species?.languages ?? '').isNotEmpty)
              'Languages: ${_cut(s.species!.languages.split('. ').first.replaceAll(RegExp(r'^You can speak, read, and write '), ''), 90)}',
            if ((s.background?.languages ?? '').isNotEmpty) s.background!.languages,
            if (c.expertise.isNotEmpty) 'Expertise: ${c.expertise.map(skillName).join(', ')}',
          ].join(', '), 480)),
          style: const pw.TextStyle(fontSize: 7),
        ),
        fill: true,
      ),
    ),
  ]);
}

pw.Widget _smallStat(_Fonts f, String label, String value) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 5),
      child: pw.CustomPaint(
      painter: (g, size) => notchedBox(g, size, r: 4),
      child: pw.SizedBox(
      height: 22,
      child: pw.Row(children: [
        pw.Container(
          width: 26,
          alignment: pw.Alignment.center,
          decoration: const pw.BoxDecoration(border: pw.Border(right: pw.BorderSide(color: _line, width: 0.8))),
          child: pw.Text(_t(value), style: pw.TextStyle(font: f.bold, fontSize: 10)),
        ),
        pw.SizedBox(width: 5),
        pw.Expanded(child: _label(f, label, size: 5.8, color: _ink)),
      ]),
    )));

pw.Widget _skillColumn(Sheet s, _Fonts f) {
  final c = s.c;
  pw.Widget line(bool prof, bool expert, String value, String name, String ability) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1.3),
        child: pw.Row(children: [
          _dot(prof, size: 5.5),
          pw.Container(
            width: 16,
            decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5))),
            child: pw.Text(value, textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 7)),
          ),
          pw.SizedBox(width: 3),
          pw.Expanded(child: pw.Text(_t(expert ? '$name *' : name), style: const pw.TextStyle(fontSize: 6.8))),
          if (ability.isNotEmpty) pw.Text('($ability)', style: const pw.TextStyle(fontSize: 5.5, color: _grey)),
        ]),
      );
  return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
    _smallStat(f, s.is2024 ? 'Heroic inspiration' : 'Inspiration', c.heroicInspiration ? 'X' : ''),
    _smallStat(f, 'Proficiency bonus', signed(s.profBonus)),
    _titled(
        f,
        'Saving throws',
        pw.Column(children: [
          for (final a in abilityKeys) line(s.saveProf(a), false, signed(s.save(a)), abilityNames[a]!, ''),
        ])),
    pw.SizedBox(height: 5),
    _titled(
        f,
        'Skills',
        pw.Column(children: [
          for (final id in skills.keys)
            line(s.skillProfs.contains(id), c.expertise.contains(id), signed(s.skill(id)), skillName(id),
                _abbr(skills[id]!.$2)),
        ])),
  ]);
}

String _abbr(String a) => a[0].toUpperCase() + a.substring(1);

pw.Widget _bigStat(_Fonts f, String label, String value) => pw.Expanded(
      child: _box(
        height: 50,
        child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
          pw.FittedBox(
            fit: pw.BoxFit.scaleDown,
            child: pw.Text(_t(value), maxLines: 1, style: pw.TextStyle(font: f.bold, fontSize: 17)),
          ),
          pw.SizedBox(height: 2),
          _label(f, label, size: 5.8, color: _ink),
        ]),
      ),
    );

pw.Widget _combatColumn(Sheet s, _Fonts f) {
  final c = s.c;
  final numbers = s.classNumbers.entries.map((e) => '${e.key}: ${e.value}').toList();
  return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
    pw.Row(children: [
      _bigStat(f, 'Armor class', '${s.armorClass}'),
      pw.SizedBox(width: 5),
      _bigStat(f, 'Initiative', signed(s.initiative)),
      pw.SizedBox(width: 5),
      _bigStat(f, 'Speed', '${s.speed} ft'),
    ]),
    pw.SizedBox(height: 6),
    _box(
      height: 58,
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Row(children: [
          pw.Text('Hit Point Maximum', style: const pw.TextStyle(fontSize: 6.5, color: _grey)),
          pw.SizedBox(width: 4),
          pw.Expanded(
            child: pw.Container(
              decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5))),
              child: pw.Text('${s.maxHp}', style: pw.TextStyle(font: f.bold, fontSize: 8)),
            ),
          ),
        ]),
        pw.Spacer(),
        pw.Center(child: _label(f, 'Current hit points', color: _ink)),
      ]),
    ),
    pw.SizedBox(height: 5),
    _box(height: 38, child: pw.Column(children: [pw.Spacer(), pw.Center(child: _label(f, 'Temporary hit points', color: _ink))])),
    pw.SizedBox(height: 5),
    pw.Row(children: [
      pw.Expanded(
        child: _box(
          height: 44,
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
            pw.Row(children: [
              pw.Text('Total', style: const pw.TextStyle(fontSize: 6.5, color: _grey)),
              pw.SizedBox(width: 4),
              pw.Expanded(
                child: pw.Container(
                  decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5))),
                  child: pw.Text(s.hitDiceLabel, style: const pw.TextStyle(fontSize: 7.5)),
                ),
              ),
            ]),
            pw.Spacer(),
            pw.Center(child: _label(f, 'Hit dice', color: _ink)),
          ]),
        ),
      ),
      pw.SizedBox(width: 5),
      pw.Expanded(
        child: _box(
          height: 44,
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
            pw.Row(mainAxisAlignment: pw.MainAxisAlignment.end, children: [
              pw.Text('Successes  ', style: const pw.TextStyle(fontSize: 6)),
              _dot(false), _dot(false), _dot(false),
            ]),
            pw.SizedBox(height: 2),
            pw.Row(mainAxisAlignment: pw.MainAxisAlignment.end, children: [
              pw.Text('Failures  ', style: const pw.TextStyle(fontSize: 6)),
              _dot(false), _dot(false), _dot(false),
            ]),
            pw.Spacer(),
            pw.Center(child: _label(f, 'Death saves', color: _ink)),
          ]),
        ),
      ),
    ]),
    pw.SizedBox(height: 6),
    _titled(
      f,
      'Attacks & spellcasting',
      pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Table(
          columnWidths: const {0: pw.FlexColumnWidth(3), 1: pw.FlexColumnWidth(1.3), 2: pw.FlexColumnWidth(3)},
          border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: PdfColors.grey500, width: 0.4)),
          children: [
            pw.TableRow(children: [_label(f, 'Name', size: 5.5), _label(f, 'Atk bonus', size: 5.5), _label(f, 'Damage/type', size: 5.5)]),
            for (final a in s.attacks.take(5))
              pw.TableRow(children: [
                pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 2), child: pw.Text(_t(a.weapon.name), style: const pw.TextStyle(fontSize: 7.5))),
                pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 2), child: pw.Text(signed(a.toHit), style: const pw.TextStyle(fontSize: 7.5))),
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 2),
                  child: pw.Text(_t('${a.damageExpr()} ${a.weapon.damageType}'), style: const pw.TextStyle(fontSize: 7.5)),
                ),
              ]),
            for (var i = s.attacks.length; i < 3; i++) pw.TableRow(children: [pw.SizedBox(height: 11), pw.SizedBox(), pw.SizedBox()]),
          ],
        ),
        pw.SizedBox(height: 3),
        pw.Text(
          _t([
            if (s.attacksPerAction > 1) 'Attacks per Attack action: ${s.attacksPerAction}.',
            if (s.isCaster) 'Spell save DC ${s.spellSaveDc}, spell attack ${signed(s.spellAttack)} (spells on page 2).',
            if (numbers.isNotEmpty) numbers.join('. '),
            for (final r in s.resources.entries.take(5)) '${r.key}: ${r.value.max} per ${r.value.rest} rest.',
          ].join(' ')),
          style: const pw.TextStyle(fontSize: 6.8),
        ),
      ]),
    ),
    pw.SizedBox(height: 6),
    pw.Expanded(
      child: _titled(
        f,
        'Equipment',
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Column(children: [
            for (final coin in ['CP', 'SP', 'EP', 'GP', 'PP'])
              pw.Container(
                width: 34,
                height: 24,
                margin: const pw.EdgeInsets.only(bottom: 3),
                decoration: pw.BoxDecoration(border: pw.Border.all(color: _line, width: 0.6), borderRadius: pw.BorderRadius.circular(3)),
                child: pw.Row(children: [
                  pw.SizedBox(width: 3),
                  pw.Text(coin, style: pw.TextStyle(font: f.bold, fontSize: 5.5)),
                  pw.Expanded(
                    child: pw.Text(coin == 'GP' && c.gold > 0 ? '${c.gold}' : '',
                        textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 7.5)),
                  ),
                ]),
              ),
          ]),
          pw.SizedBox(width: 6),
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(_t('Armor: ${s.acNote}'), style: const pw.TextStyle(fontSize: 7.2)),
              pw.Text(_t('Weapons: ${s.attacks.map((a) => a.weapon.name).join(', ')}'), style: const pw.TextStyle(fontSize: 7.2)),
              pw.SizedBox(height: 3),
              pw.Text(_t(_cut(c.inventory, 600)), style: const pw.TextStyle(fontSize: 7.2)),
            ]),
          ),
        ]),
        fill: true,
      ),
    ),
  ]);
}

pw.Widget _rightColumn(Sheet s, _Fonts f) {
  final feats = [
    ...s.classFeatures.map((t) => t.name),
    ...s.allSpeciesTraits.map((t) => t.name),
    ...s.feats.map((x) => 'Feat: ${x.name}'),
    if (s.fightingStyleName != null) 'Fighting Style: ${s.fightingStyleName}',
    if (s.background?.feature != null) s.background!.feature!.name,
  ];
  final seen = <String>{};
  final unique = [for (final x in feats) if (seen.add(x) && !x.startsWith('Ability Score Improvement')) x];
  final c = s.c;
  pw.Widget blank(String label, double h, String key) => pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 5),
        child: _titled(
          f,
          label,
          pw.SizedBox(
            height: h,
            child: pw.Text(_t(_cut(c.detail(key).replaceAll('\n', ' / '), (h * 5.2).round())),
                maxLines: (h / 8).floor(), style: const pw.TextStyle(fontSize: 6.8)),
          ),
        ),
      );
  return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
    blank('Personality traits', 44, 'personality'),
    blank('Ideals', 30, 'ideals'),
    blank('Bonds', 30, 'bonds'),
    blank('Flaws', 30, 'flaws'),
    pw.Expanded(
      child: _titled(
        f,
        'Features & traits',
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          for (final x in unique.take(34)) pw.Text(_t('- ${_cut(x, 40)}'), style: const pw.TextStyle(fontSize: 6.8)),
          if (unique.length > 34)
            pw.Text('+ ${unique.length - 34} more', style: const pw.TextStyle(fontSize: 6.5, color: _grey)),
          pw.SizedBox(height: 2),
          pw.Text('Full text on the detail pages.', style: const pw.TextStyle(fontSize: 6, color: _grey)),
        ]),
        fill: true,
      ),
    ),
  ]);
}

// ---------------------------------------------------------------- shared header pieces

pw.Widget _scrollTitle(_Fonts f, String text, String label) => pw.Column(children: [
      pw.CustomPaint(
        painter: scrollBanner,
        child: pw.Container(
          height: 44,
          padding: const pw.EdgeInsets.symmetric(horizontal: 26),
          alignment: pw.Alignment.center,
          child: pw.FittedBox(
            fit: pw.BoxFit.scaleDown,
            child: pw.Text(_t(_cut(text, 40)), maxLines: 1, style: pw.TextStyle(font: f.bold, fontSize: 17)),
          ),
        ),
      ),
      pw.SizedBox(height: 2),
      _label(f, label, color: _ink),
    ]);

pw.Widget _blankLines(int n, {double gap = 13}) => pw.Column(children: [
      for (var i = 0; i < n; i++)
        pw.Container(
          height: gap,
          decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey500, width: 0.4))),
        ),
    ]);

// ---------------------------------------------------------------- page 2: details (like the original)

pw.Widget _detailsPage(Sheet s, _Fonts f) {
  final c = s.c;
  // Short one-line summaries for the "additional features" box.
  String first(String text) {
    final t = _t(text).replaceAll('\n', ' ').trim();
    final dot = t.indexOf('. ');
    final sentence = dot > 0 ? t.substring(0, dot + 1) : t;
    // Too short or just an intro ("You gain the following benefits.")? Use more of the text.
    if (sentence.length < 45 || sentence.contains('following')) return _cut(t, 150);
    return _cut(sentence, 150);
  }

  final extras = <(String, String)>[
    for (final t in s.allSpeciesTraits) (t.name, first(t.text)),
    for (final x in s.feats) ('Feat: ${x.name}', first(x.text)),
    if (s.background?.feature != null) (s.background!.feature!.name, first(s.background!.feature!.text)),
  ];
  return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
      pw.Expanded(flex: 4, child: _scrollTitle(f, c.name, 'Character name')),
      pw.SizedBox(width: 8),
      pw.Expanded(
        flex: 7,
        child: _box(
          height: 56,
          padding: const pw.EdgeInsets.fromLTRB(8, 6, 8, 4),
          child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Row(children: [
              pw.Expanded(child: _field(f, 'Age', c.detail('age'))),
              pw.SizedBox(width: 8),
              pw.Expanded(child: _field(f, 'Height', c.detail('height'))),
              pw.SizedBox(width: 8),
              pw.Expanded(child: _field(f, 'Weight', c.detail('weight'))),
            ]),
            pw.Row(children: [
              pw.Expanded(child: _field(f, 'Eyes', c.detail('eyes'))),
              pw.SizedBox(width: 8),
              pw.Expanded(child: _field(f, 'Skin', c.detail('skin'))),
              pw.SizedBox(width: 8),
              pw.Expanded(child: _field(f, 'Hair', c.detail('hair'))),
            ]),
          ]),
        ),
      ),
    ]),
    pw.SizedBox(height: 10),
    pw.Expanded(
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
            pw.SizedBox(
                height: 250,
                child: _titled(
                    f,
                    'Character appearance',
                    pw.Text(_t(_cut(c.detail('appearance'), 900)), maxLines: 24, style: const pw.TextStyle(fontSize: 7.5)),
                    fill: true)),
            pw.SizedBox(height: 8),
            pw.Expanded(
              child: _titled(
                f,
                'Character backstory',
                pw.Text(_t(_cut(c.notes, 2600)), style: const pw.TextStyle(fontSize: 7.5)),
                fill: true,
              ),
            ),
          ]),
        ),
        pw.SizedBox(width: 8),
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
            pw.SizedBox(
              height: 250,
              child: _titled(
                f,
                'Allies & organizations',
                pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Expanded(
                      child: pw.Text(_t(_cut(c.detail('allies'), 700)),
                          maxLines: 24, style: const pw.TextStyle(fontSize: 7.5))),
                  pw.SizedBox(width: 6),
                  pw.SizedBox(
                    width: 92,
                    child: pw.Column(children: [
                      _field(f, 'Name', ''),
                      pw.SizedBox(height: 4),
                      pw.CustomPaint(
                        painter: (g, size) => notchedBox(g, size, r: 6),
                        child: pw.SizedBox(width: 92, height: 92),
                      ),
                      pw.SizedBox(height: 2),
                      _label(f, 'Symbol', size: 5.5, color: _ink),
                    ]),
                  ),
                ]),
                fill: true,
              ),
            ),
            pw.SizedBox(height: 8),
            pw.Expanded(
              flex: 3,
              child: _titled(
                f,
                'Additional features & traits',
                pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  for (final e in extras.take(14))
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(bottom: 2.5),
                      child: pw.RichText(
                        text: pw.TextSpan(children: [
                          pw.TextSpan(text: '${_t(e.$1)}. ', style: pw.TextStyle(font: f.bold, fontSize: 7)),
                          pw.TextSpan(text: e.$2, style: const pw.TextStyle(fontSize: 7)),
                        ]),
                      ),
                    ),
                ]),
                fill: true,
              ),
            ),
            pw.SizedBox(height: 8),
            pw.Expanded(
                flex: 2,
                child: _titled(f, 'Treasure', pw.Text(_t(_cut(c.detail('treasure'), 500)), style: const pw.TextStyle(fontSize: 7.5)),
                    fill: true)),
          ]),
        ),
      ]),
    ),
    _footer(f, '${c.rules} rules  -  Mead Hall'),
  ]);
}

// ---------------------------------------------------------------- page 3: spells (like the original)

pw.Widget _spellPage(Sheet s, _Fonts f) {
  final cantrips = s.chosenCantrips..sort((a, b) => a.name.compareTo(b.name));
  final spells = s.chosenSpells..sort((a, b) => a.level != b.level ? a.level.compareTo(b.level) : a.name.compareTo(b.name));
  final groups = <int, List<Spell>>{0: cantrips};
  for (final sp in spells) {
    groups.putIfAbsent(sp.level, () => []).add(sp);
  }
  // Same arrangement as the original: 0-2, 3-5, 6-9.
  const layout = [
    [0, 1, 2],
    [3, 4, 5],
    [6, 7, 8, 9],
  ];
  const linesFor = {0: 11, 1: 17, 2: 17, 3: 16, 4: 16, 5: 12, 6: 12, 7: 12, 8: 9, 9: 9};
  pw.Widget headerStat(String label, String value) => pw.Expanded(
        child: pw.Column(children: [
          pw.Text(_t(value), style: pw.TextStyle(font: f.bold, fontSize: 15)),
          pw.SizedBox(height: 2),
          _label(f, label, size: 5.8, color: _ink),
        ]),
      );
  return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
      pw.Expanded(flex: 4, child: _scrollTitle(f, s.casterParts.length > 1 ? s.casterParts.map((p) => p.cls.name).join(' / ') : (s.mainCaster?.cls.name ?? ''), 'Spellcasting class')),
      pw.SizedBox(width: 8),
      pw.Expanded(
        flex: 7,
        child: _box(
          height: 56,
          padding: const pw.EdgeInsets.fromLTRB(8, 10, 8, 6),
          child: pw.Row(children: [
            headerStat('Spellcasting ability', abilityNames[s.spellAbility] ?? ''),
            headerStat('Spell save DC', '${s.spellSaveDc}'),
            headerStat('Spell attack bonus', signed(s.spellAttack)),
          ]),
        ),
      ),
    ]),
    pw.SizedBox(height: 10),
    pw.Expanded(
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) pw.SizedBox(width: 8),
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
              for (final l in layout[i])
                _spellBlock(s, f, l, groups[l] ?? [], linesFor[l]!),
            ]),
          ),
        ],
      ]),
    ),
    _footer(f, '${s.c.name} - spells'),
  ]);
}

pw.Widget _spellBlock(Sheet s, _Fonts f, int level, List<Spell> list, int lines) {
  final slots = level == 0 ? 0 : (level <= s.spellSlots.length ? s.spellSlots[level - 1] : 0);
  final rem = lines - list.length;
  final blank = rem < 0 ? 0 : rem;
  pw.Widget slotBox(String label, String value) => pw.Expanded(
        child: pw.Column(children: [
          pw.CustomPaint(
            painter: (g, size) => notchedBox(g, size, r: 3, width: 0.6),
            child: pw.Container(
              height: 16,
              alignment: pw.Alignment.center,
              child: pw.Text(value, style: pw.TextStyle(font: f.bold, fontSize: 8)),
            ),
          ),
          pw.SizedBox(height: 1),
          _label(f, label, size: 4.8, color: _ink),
        ]),
      );
  pw.Widget row(Spell? sp) => pw.Container(
        height: 12.5,
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey500, width: 0.4))),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          if (level > 0) pw.Padding(padding: const pw.EdgeInsets.only(bottom: 2), child: _dot(sp != null, size: 5)),
          pw.Expanded(
            child: pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 1.5),
              child: pw.Text(sp == null ? '' : _t(sp.name), maxLines: 1, style: const pw.TextStyle(fontSize: 7.3)),
            ),
          ),
          if (sp != null && (sp.concentration || sp.ritual))
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 2),
              child: pw.Text([if (sp.concentration) 'C', if (sp.ritual) 'R'].join(' '),
                  style: const pw.TextStyle(fontSize: 5.5, color: _grey)),
            ),
        ]),
      );
  return pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 7),
    child: pw.CustomPaint(
      painter: (g, size) => notchedBox(g, size),
      child: pw.Padding(
        padding: const pw.EdgeInsets.fromLTRB(6, 5, 6, 5),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.CustomPaint(
              painter: (g, size) => notchedBox(g, size, r: 4),
              child: pw.Container(
                width: 22,
                height: 22,
                alignment: pw.Alignment.center,
                child: pw.Text('$level', style: pw.TextStyle(font: f.bold, fontSize: 12)),
              ),
            ),
            pw.SizedBox(width: 5),
            if (level == 0)
              pw.Expanded(
                child: pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 7),
                  child: pw.Text('CANTRIPS', style: pw.TextStyle(font: f.bold, fontSize: 8, letterSpacing: 1)),
                ),
              )
            else ...[
              slotBox('Slots total', slots > 0 ? '$slots' : ''),
              pw.SizedBox(width: 4),
              slotBox('Slots expended', ''),
            ],
          ]),
          pw.SizedBox(height: 3),
          for (final sp in list.take(lines)) row(sp),
          for (var i = 0; i < blank; i++) row(null),
        ]),
      ),
    ),
  );
}

// ---------------------------------------------------------------- detail pages

List<pw.Widget> _detailPages(Sheet s, _Fonts f) {
  final c = s.c;
  pw.Widget h(String text) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 10, bottom: 4),
        padding: const pw.EdgeInsets.only(bottom: 2),
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _ink, width: 1))),
        child: pw.Text(_t(text.toUpperCase()), style: pw.TextStyle(font: f.bold, fontSize: 10, letterSpacing: 1)),
      );
  List<pw.Widget> entries(List<Trait> list, {bool level = false}) => [
        for (final t in list) ...[
          pw.Text(_t(level ? '${t.name} (level ${t.level})' : t.name), style: pw.TextStyle(font: f.bold, fontSize: 8.5)),
          for (final para in _t(t.text).split('\n').where((p) => p.trim().isNotEmpty))
            pw.Paragraph(text: para.trim(), style: const pw.TextStyle(fontSize: 7.8, lineSpacing: 1), margin: const pw.EdgeInsets.only(bottom: 2)),
          pw.SizedBox(height: 4),
        ],
      ];
  return [
    pw.Text(_t('${c.name} - rules reference'), style: pw.TextStyle(font: f.bold, fontSize: 16, fontWeight: pw.FontWeight.bold)),
    h(s.multiclassed ? 'Class features' : '${s.charClass?.name ?? 'Class'} features'),
    ...entries(s.classFeatures.where((t) => !t.name.startsWith('Ability Score Improvement')).toList(), level: true),
    h('${s.species?.name ?? 'Species'} traits'),
    ...entries(s.allSpeciesTraits),
    if (s.feats.isNotEmpty) ...[h('Feats'), ...entries([for (final x in s.feats) Trait(x.name, x.text)])],
    if (s.background?.feature != null) ...[h('Background'), ...entries([s.background!.feature!])],
    if (s.isCaster && (s.chosenCantrips.isNotEmpty || s.chosenSpells.isNotEmpty)) ...[
      h('Spells'),
      for (final sp in [...s.chosenCantrips, ...s.chosenSpells]) ...[
        pw.Text(_t('${sp.name} (${sp.levelLabel}, ${sp.school})'), style: pw.TextStyle(font: f.bold, fontSize: 8.5)),
        pw.Text(_t('${sp.castingTime} | ${sp.range} | ${sp.components} | ${sp.duration}'),
            style: const pw.TextStyle(fontSize: 7, color: _grey)),
        for (final para in _t(sp.text).split('\n').where((p) => p.trim().isNotEmpty))
          pw.Paragraph(text: para.trim(), style: const pw.TextStyle(fontSize: 7.8, lineSpacing: 1), margin: const pw.EdgeInsets.only(bottom: 2)),
        if (sp.higher.isNotEmpty)
          pw.Paragraph(text: _t('At higher levels: ${sp.higher}'), style: const pw.TextStyle(fontSize: 7.5, color: _grey)),
        pw.SizedBox(height: 4),
      ],
    ],
  ];
}
