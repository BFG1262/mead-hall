import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'character.dart';
import 'content.dart';
import 'rules.dart';

/// Unofficial fan content notice requested by the Wizards Fan Content Policy.
const fanContentNotice =
    'Mead Hall is unofficial Fan Content permitted under the Fan Content Policy. Not approved/endorsed by '
    'Wizards. Portions of the materials used are property of Wizards of the Coast. ©Wizards of the Coast LLC.';

const _red = PdfColor.fromInt(0xFFB3101A);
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

/// Builds a printable character sheet: main page, spell page (casters) and
/// pages with the full text of features, traits and notes.
Future<Uint8List> buildSheetPdf(Character c, {PdfPageFormat format = PdfPageFormat.a4}) async {
  final title = pw.Font.ttf(await rootBundle.load('assets/fonts/Cinzel.ttf'));
  final f = _Fonts(title, pw.Font.helvetica(), pw.Font.helveticaBold());
  final s = Sheet(c);
  final doc = pw.Document(title: '${c.name} - Mead Hall character sheet', author: 'Mead Hall');
  final theme = pw.ThemeData.withFont(base: f.body, bold: f.bold);

  doc.addPage(pw.Page(pageFormat: format, margin: const pw.EdgeInsets.all(22), theme: theme, build: (_) => _mainPage(s, f)));
  if (s.isCaster) {
    doc.addPage(pw.Page(pageFormat: format, margin: const pw.EdgeInsets.all(22), theme: theme, build: (_) => _spellPage(s, f)));
  }
  doc.addPage(pw.MultiPage(
    pageFormat: format,
    margin: const pw.EdgeInsets.all(28),
    theme: theme,
    footer: (ctx) => _footer(f, '${c.name} - page ${ctx.pageNumber}'),
    build: (_) => _detailPages(s, f),
  ));
  return doc.save();
}

// ---------------------------------------------------------------- pieces

pw.Widget _label(_Fonts f, String text, {double size = 6.5, PdfColor color = _grey}) =>
    pw.Text(_t(text.toUpperCase()), style: pw.TextStyle(font: f.bold, fontSize: size, color: color, letterSpacing: 0.6));

pw.Widget _box({required pw.Widget child, pw.EdgeInsets padding = const pw.EdgeInsets.all(5), double? height, double? width}) =>
    pw.Container(
      width: width,
      height: height,
      padding: padding,
      decoration: pw.BoxDecoration(border: pw.Border.all(color: _line, width: 0.8), borderRadius: pw.BorderRadius.circular(4)),
      child: child,
    );

pw.Widget _titled(_Fonts f, String title, pw.Widget child, {bool fill = false}) => pw.Container(
      decoration: pw.BoxDecoration(border: pw.Border.all(color: _line, width: 0.8), borderRadius: pw.BorderRadius.circular(4)),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 2.5, horizontal: 5),
          decoration: const pw.BoxDecoration(
            color: _red,
            borderRadius: pw.BorderRadius.only(topLeft: pw.Radius.circular(3.5), topRight: pw.Radius.circular(3.5)),
          ),
          child: pw.Text(_t(title.toUpperCase()),
              style: pw.TextStyle(font: f.title, fontSize: 8, color: PdfColors.white, fontWeight: pw.FontWeight.bold, letterSpacing: 0.8)),
        ),
        if (fill)
          pw.Expanded(child: pw.Padding(padding: const pw.EdgeInsets.all(5), child: child))
        else
          pw.Padding(padding: const pw.EdgeInsets.all(5), child: child),
      ]),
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
  final classLine = '${s.charClass?.name ?? ''} ${c.level}';
  return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
    // Header
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
      pw.Expanded(
        flex: 4,
        child: _box(
          height: 58,
          padding: const pw.EdgeInsets.fromLTRB(8, 6, 8, 4),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.FittedBox(
              fit: pw.BoxFit.scaleDown,
              alignment: pw.Alignment.centerLeft,
              child: pw.Text(_t(_cut(c.name, 40)), maxLines: 1, style: pw.TextStyle(font: f.title, fontSize: 19, fontWeight: pw.FontWeight.bold)),
            ),
            _label(f, 'Character name'),
          ]),
        ),
      ),
      pw.SizedBox(width: 8),
      pw.Expanded(
        flex: 7,
        child: _box(
          height: 58,
          padding: const pw.EdgeInsets.fromLTRB(8, 6, 8, 4),
          child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Row(children: [
              pw.Expanded(child: _field(f, 'Class & level', classLine)),
              pw.SizedBox(width: 8),
              pw.Expanded(child: _field(f, 'Subclass', s.subclass?.name ?? '')),
              pw.SizedBox(width: 8),
              pw.Expanded(child: _field(f, 'Background', s.background?.name ?? '')),
            ]),
            pw.Row(children: [
              pw.Expanded(child: _field(f, s.is2024 ? 'Species' : 'Race', s.speciesName)),
              pw.SizedBox(width: 8),
              pw.Expanded(child: _field(f, 'Player name', '')),
              pw.SizedBox(width: 8),
              pw.Expanded(child: _field(f, 'Rules / XP', '${c.rules} rules')),
            ]),
          ]),
        ),
      ),
    ]),
    pw.SizedBox(height: 8),
    pw.Expanded(
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.SizedBox(width: 112, child: _abilityColumn(s, f)),
        pw.SizedBox(width: 8),
        pw.SizedBox(width: 168, child: _skillColumn(s, f)),
        pw.SizedBox(width: 8),
        pw.Expanded(child: _combatColumn(s, f)),
      ]),
    ),
    _footer(f, 'Mead Hall'),
  ]);
}

pw.Widget _abilityColumn(Sheet s, _Fonts f) {
  final c = s.c;
  return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
    for (final a in abilityKeys)
      pw.Container(
        height: 62,
        margin: const pw.EdgeInsets.only(bottom: 5),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: _line, width: 0.8), borderRadius: pw.BorderRadius.circular(6)),
        child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
          _label(f, abilityNames[a]!, size: 6.5, color: _ink),
          pw.Text(signed(s.mod(a)), style: pw.TextStyle(font: f.title, fontSize: 20, fontWeight: pw.FontWeight.bold)),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 1),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: _red, width: 0.8), borderRadius: pw.BorderRadius.circular(6)),
            child: pw.Text('${s.score(a)}', style: const pw.TextStyle(fontSize: 9)),
          ),
        ]),
      ),
    _smallStat(f, 'Proficiency bonus', signed(s.profBonus)),
    _smallStat(f, s.is2024 ? 'Heroic inspiration' : 'Inspiration', c.heroicInspiration ? 'Yes' : ''),
    _smallStat(f, 'Passive Perception', '${s.passivePerception}'),
    pw.Expanded(
      child: _titled(
        f,
        'Proficiencies',
        pw.Text(
          _t(_cut([
            ...?s.charClass?.proficiencies,
            ...?s.background?.tools,
            if ((s.species?.languages ?? '').isNotEmpty) 'Languages: ${_cut(s.species!.languages.split('. ').first.replaceAll(RegExp(r'^You can speak, read, and write '), ''), 90)}',
            if ((s.background?.languages ?? '').isNotEmpty) s.background!.languages,
          ].join(', '), 420)),
          style: const pw.TextStyle(fontSize: 6.5),
        ),
        fill: true,
      ),
    ),
  ]);
}

pw.Widget _smallStat(_Fonts f, String label, String value) => pw.Container(
      height: 24,
      margin: const pw.EdgeInsets.only(bottom: 5),
      decoration: pw.BoxDecoration(border: pw.Border.all(color: _line, width: 0.8), borderRadius: pw.BorderRadius.circular(4)),
      child: pw.Row(children: [
        pw.Container(
          width: 30,
          alignment: pw.Alignment.center,
          decoration: const pw.BoxDecoration(border: pw.Border(right: pw.BorderSide(color: _line, width: 0.8))),
          child: pw.Text(_t(value), style: pw.TextStyle(font: f.bold, fontSize: 10)),
        ),
        pw.SizedBox(width: 5),
        pw.Expanded(child: _label(f, label, size: 6, color: _ink)),
      ]),
    );

pw.Widget _skillColumn(Sheet s, _Fonts f) {
  final c = s.c;
  pw.Widget line(bool prof, bool expert, String value, String name, String ability) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1.6),
        child: pw.Row(children: [
          _dot(prof),
          if (expert) _dot(true, size: 4),
          pw.Container(
            width: 20,
            decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5))),
            child: pw.Text(value, textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 7.5)),
          ),
          pw.SizedBox(width: 4),
          pw.Expanded(child: pw.Text(_t(name), style: const pw.TextStyle(fontSize: 7.5))),
          pw.Text(ability, style: const pw.TextStyle(fontSize: 6, color: _grey)),
        ]),
      );
  final feats = [
    ...s.classFeatures.map((t) => t.name),
    ...s.allSpeciesTraits.map((t) => t.name),
    ...s.feats.map((x) => 'Feat: ${x.name}'),
    if (s.fightingStyleName != null) 'Fighting Style: ${s.fightingStyleName}',
    if (s.background?.feature != null) s.background!.feature!.name,
  ];
  final seen = <String>{};
  final unique = [for (final x in feats) if (seen.add(x) && !x.startsWith('Ability Score Improvement')) x];
  return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
    _titled(
        f,
        'Saving throws',
        pw.Column(children: [
          for (final a in abilityKeys) line(s.saveProf(a), false, signed(s.save(a)), abilityNames[a]!, ''),
        ])),
    pw.SizedBox(height: 6),
    _titled(
        f,
        'Skills',
        pw.Column(children: [
          for (final id in skills.keys)
            line(s.skillProfs.contains(id), c.expertise.contains(id), signed(s.skill(id)), skillName(id),
                skills[id]!.$2.toUpperCase()),
        ])),
    pw.SizedBox(height: 6),
    pw.Expanded(
      child: _titled(
        f,
        'Features & traits',
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          for (final x in unique.take(26)) pw.Text(_t('- ${_cut(x, 38)}'), style: const pw.TextStyle(fontSize: 6.8)),
          if (unique.length > 26)
            pw.Text('+ ${unique.length - 26} more (see detail pages)', style: const pw.TextStyle(fontSize: 6.5, color: _grey)),
          pw.SizedBox(height: 2),
          pw.Text('Full text on the detail pages.', style: const pw.TextStyle(fontSize: 6, color: _grey)),
        ]),
        fill: true,
      ),
    ),
  ]);
}

pw.Widget _bigStat(_Fonts f, String label, String value) => pw.Expanded(
      child: _box(
        height: 52,
        child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
          pw.Text(_t(value), style: pw.TextStyle(font: f.title, fontSize: 18, fontWeight: pw.FontWeight.bold)),
          _label(f, label, size: 6, color: _ink),
        ]),
      ),
    );

pw.Widget _combatColumn(Sheet s, _Fonts f) {
  final c = s.c;
  final numbers = s.classNumbers.entries.map((e) => '${e.key}: ${e.value}').toList();
  final resources = s.resources.entries.map((e) => '${e.key} ${e.value.max} (${e.value.rest} rest)').toList();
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
      height: 62,
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Row(children: [
          _label(f, 'Hit point maximum', color: _ink),
          pw.SizedBox(width: 6),
          pw.Text('${s.maxHp}', style: pw.TextStyle(font: f.bold, fontSize: 10)),
        ]),
        pw.Expanded(child: pw.Container()),
        pw.Row(children: [
          pw.Expanded(child: _field(f, 'Current hit points', '')),
          pw.SizedBox(width: 10),
          pw.SizedBox(width: 70, child: _field(f, 'Temporary HP', '')),
        ]),
      ]),
    ),
    pw.SizedBox(height: 6),
    pw.Row(children: [
      pw.Expanded(
        child: _box(
          height: 40,
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Text('${c.level}d${s.hitDie}', style: pw.TextStyle(font: f.bold, fontSize: 10)),
            _label(f, 'Hit dice', color: _ink),
          ]),
        ),
      ),
      pw.SizedBox(width: 5),
      pw.Expanded(
        child: _box(
          height: 40,
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Row(children: [
              pw.Text('Successes ', style: const pw.TextStyle(fontSize: 6.5)),
              _dot(false), _dot(false), _dot(false),
            ]),
            pw.Row(children: [
              pw.Text('Failures   ', style: const pw.TextStyle(fontSize: 6.5)),
              _dot(false), _dot(false), _dot(false),
            ]),
            _label(f, 'Death saves', color: _ink),
          ]),
        ),
      ),
    ]),
    pw.SizedBox(height: 6),
    _titled(
      f,
      'Attacks${s.attacksPerAction > 1 ? ' (${s.attacksPerAction} per Attack action)' : ''}',
      pw.Table(
        columnWidths: const {0: pw.FlexColumnWidth(3), 1: pw.FlexColumnWidth(1.2), 2: pw.FlexColumnWidth(3)},
        border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: PdfColors.grey400, width: 0.4)),
        children: [
          pw.TableRow(children: [_label(f, 'Name'), _label(f, 'Bonus'), _label(f, 'Damage / type')]),
          for (final a in s.attacks.take(6))
            pw.TableRow(children: [
              pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 2), child: pw.Text(_t(a.weapon.name), style: const pw.TextStyle(fontSize: 8))),
              pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 2), child: pw.Text(signed(a.toHit), style: const pw.TextStyle(fontSize: 8))),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 2),
                child: pw.Text(
                    _t('${a.damageExpr()} ${a.weapon.damageType}${a.weapon.versatile != null ? ' (${a.damageExpr(twoHanded: true)} 2H)' : ''}'),
                    style: const pw.TextStyle(fontSize: 8)),
              ),
            ]),
          for (var i = s.attacks.length; i < 4; i++)
            pw.TableRow(children: [pw.SizedBox(height: 12), pw.SizedBox(), pw.SizedBox()]),
        ],
      ),
    ),
    if (numbers.isNotEmpty || resources.isNotEmpty) ...[
      pw.SizedBox(height: 6),
      _titled(
        f,
        'Class resources',
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          for (final r in s.resources.entries.take(6))
            pw.Row(children: [
              pw.Expanded(child: pw.Text(_t('${r.key} (${r.value.rest} rest)'), style: const pw.TextStyle(fontSize: 7.5))),
              if (r.value.max <= 10) ...[for (var i = 0; i < r.value.max; i++) _dot(false)] else pw.Text('____ / ${r.value.max}', style: const pw.TextStyle(fontSize: 7.5)),
            ]),
          if (numbers.isNotEmpty) pw.Text(_t(numbers.join('   ')), style: const pw.TextStyle(fontSize: 7.5)),
        ]),
      ),
    ],
    if (s.isCaster) ...[
      pw.SizedBox(height: 6),
      _box(
        child: pw.Row(children: [
          pw.Expanded(child: pw.Text(_t('Spell save DC ${s.spellSaveDc}   Spell attack ${signed(s.spellAttack)}'), style: pw.TextStyle(font: f.bold, fontSize: 8))),
          pw.Text('Spells on page 2', style: const pw.TextStyle(fontSize: 6.5, color: _grey)),
        ]),
      ),
    ],
    pw.SizedBox(height: 6),
    pw.Expanded(
      child: _titled(
        f,
        'Equipment',
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(_t('Armor: ${s.acNote}'), style: const pw.TextStyle(fontSize: 7.5)),
          pw.Text(_t('Weapons: ${s.attacks.map((a) => a.weapon.name).join(', ')}'), style: const pw.TextStyle(fontSize: 7.5)),
          pw.SizedBox(height: 3),
          pw.Text(_t(_cut(c.inventory, 700)), style: const pw.TextStyle(fontSize: 7.5)),
          pw.Spacer(),
          pw.Row(children: [
            for (final coin in ['CP', 'SP', 'EP', 'GP', 'PP'])
              pw.Expanded(
                child: pw.Container(
                  margin: const pw.EdgeInsets.only(right: 3),
                  padding: const pw.EdgeInsets.all(2),
                  decoration: pw.BoxDecoration(border: pw.Border.all(color: _line, width: 0.6), borderRadius: pw.BorderRadius.circular(3)),
                  child: pw.Column(children: [
                    pw.Text(coin == 'GP' && c.gold > 0 ? '${c.gold}' : ' ', style: const pw.TextStyle(fontSize: 8)),
                    _label(f, coin, size: 5.5, color: _ink),
                  ]),
                ),
              ),
          ]),
        ]),
        fill: true,
      ),
    ),
  ]);
}

// ---------------------------------------------------------------- page 2: spells

pw.Widget _spellPage(Sheet s, _Fonts f) {
  final cantrips = s.chosenCantrips..sort((a, b) => a.name.compareTo(b.name));
  final spells = s.chosenSpells..sort((a, b) => a.level != b.level ? a.level.compareTo(b.level) : a.name.compareTo(b.name));
  final groups = <int, List<Spell>>{0: cantrips};
  for (final sp in spells) {
    groups.putIfAbsent(sp.level, () => []).add(sp);
  }
  final maxLevel = s.maxSpellLevel;
  final blocks = <pw.Widget>[
    for (var l = 0; l <= (maxLevel > 0 ? maxLevel : 0); l++) _spellBlock(s, f, l, groups[l] ?? []),
  ];
  // Spread the blocks over three columns.
  final cols = <List<pw.Widget>>[[], [], []];
  for (var i = 0; i < blocks.length; i++) {
    cols[i < 2 ? 0 : (i < 5 ? 1 : 2)].add(blocks[i]);
  }
  return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
    pw.Row(children: [
      pw.Expanded(
        flex: 3,
        child: _box(
          height: 46,
          padding: const pw.EdgeInsets.fromLTRB(8, 6, 8, 4),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.FittedBox(
              fit: pw.BoxFit.scaleDown,
              alignment: pw.Alignment.centerLeft,
              child: pw.Text(_t(s.charClass?.name ?? ''), maxLines: 1, style: pw.TextStyle(font: f.title, fontSize: 16, fontWeight: pw.FontWeight.bold)),
            ),
            _label(f, 'Spellcasting class'),
          ]),
        ),
      ),
      pw.SizedBox(width: 6),
      _bigStat(f, 'Spellcasting ability', (s.spellAbility ?? '').toUpperCase()),
      pw.SizedBox(width: 6),
      _bigStat(f, 'Spell save DC', '${s.spellSaveDc}'),
      pw.SizedBox(width: 6),
      _bigStat(f, 'Spell attack bonus', signed(s.spellAttack)),
    ]),
    pw.SizedBox(height: 4),
    pw.Text(
        _t('${s.spellListLabel}: ${s.spellsAllowed}   Cantrips: ${s.cantripsAllowed}'
            '${s.pactMagic ? '   Pact Magic slots come back on a short rest.' : ''}'),
        style: const pw.TextStyle(fontSize: 7, color: _grey)),
    pw.SizedBox(height: 6),
    pw.Expanded(
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) pw.SizedBox(width: 6),
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: cols[i])),
        ],
      ]),
    ),
    _footer(f, '${s.c.name} - spells'),
  ]);
}

pw.Widget _spellBlock(Sheet s, _Fonts f, int level, List<Spell> list) {
  final slots = level == 0 ? 0 : (level <= s.spellSlots.length ? s.spellSlots[level - 1] : 0);
  final blankLines = level == 0 ? 2 : 3;
  return pw.Container(
    margin: const pw.EdgeInsets.only(bottom: 6),
    child: _titled(
      f,
      level == 0 ? 'Cantrips' : 'Level $level',
      pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        if (level > 0)
          pw.Row(children: [
            _label(f, 'Slots', color: _ink),
            pw.SizedBox(width: 4),
            for (var i = 0; i < slots; i++) _dot(false, size: 7),
          ]),
        for (final sp in list.take(22))
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 1.4),
            decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey400, width: 0.4))),
            child: pw.Row(children: [
              if (level > 0) _dot(true, size: 5),
              pw.Expanded(child: pw.Text(_t(sp.name), style: const pw.TextStyle(fontSize: 7.5))),
              pw.Text(_t([if (sp.concentration) 'C', if (sp.ritual) 'R'].join(' ')), style: const pw.TextStyle(fontSize: 6, color: _grey)),
            ]),
          ),
        for (var i = 0; i < blankLines; i++)
          pw.Container(
            height: 11,
            decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey400, width: 0.4))),
          ),
      ]),
    ),
  );
}

// ---------------------------------------------------------------- detail pages

List<pw.Widget> _detailPages(Sheet s, _Fonts f) {
  final c = s.c;
  pw.Widget h(String text) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 10, bottom: 4),
        padding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 6),
        color: _red,
        child: pw.Text(_t(text.toUpperCase()),
            style: pw.TextStyle(font: f.title, fontSize: 10, color: PdfColors.white, fontWeight: pw.FontWeight.bold, letterSpacing: 1)),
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
    pw.Text(_t('${c.name} - details'), style: pw.TextStyle(font: f.title, fontSize: 16, fontWeight: pw.FontWeight.bold)),
    h('${s.charClass?.name ?? 'Class'} features'),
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
    h('Notes & backstory'),
    if (c.notes.trim().isEmpty)
      for (var i = 0; i < 10; i++)
        pw.Container(height: 16, decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey400, width: 0.5))))
    else
      for (final para in _t(c.notes).split('\n')) pw.Paragraph(text: para.isEmpty ? ' ' : para, style: const pw.TextStyle(fontSize: 8.5)),
  ];
}
