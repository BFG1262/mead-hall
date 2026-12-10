"""Converts the 5e-bits/5e-database SRD JSON (https://github.com/5e-bits/5e-database)
into Mead Hall's content format.

Usage: python3 tools/convert_srd.py <path-to-5e-database/src>
Writes assets/content/srd-2014.json and assets/content/srd-2024.json.

The SRD 5.1 and 5.2 are by Wizards of the Coast LLC and licensed under CC-BY-4.0.
"""
import json
import os
import re
import sys

SRC = sys.argv[1] if len(sys.argv) > 1 else '/tmp/5edb/src'
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'content')

ABIL = {'STR': 'str', 'DEX': 'dex', 'CON': 'con', 'INT': 'int', 'WIS': 'wis', 'CHA': 'cha'}
ABIL_WORDS = {'strength': 'str', 'dexterity': 'dex', 'constitution': 'con',
              'intelligence': 'int', 'wisdom': 'wis', 'charisma': 'cha'}

ATTRIBUTION = ('This work includes material from the System Reference Document 5.1 and 5.2 '
               '("SRD 5.1" and "SRD 5.2") by Wizards of the Coast LLC, available at '
               'https://www.dndbeyond.com/srd. The SRD 5.1 and SRD 5.2 are licensed under the '
               'Creative Commons Attribution 4.0 International License, available at '
               'https://creativecommons.org/licenses/by/4.0/legalcode. Converted from the '
               '5e-bits/5e-database project (MIT).')


def load(rules, name):
    with open(os.path.join(SRC, rules, 'en', f'5e-SRD-{name}.json'), encoding='utf-8') as f:
        return json.load(f)


def text(obj):
    """Description text from either edition's format."""
    if obj is None:
        return ''
    if isinstance(obj, str):
        return obj.strip()
    if isinstance(obj, list):
        return '\n'.join(s.strip() for s in obj if isinstance(s, str))
    d = obj.get('description') if isinstance(obj, dict) else None
    if d is None and isinstance(obj, dict):
        d = obj.get('desc')
    return text(d)


def skill_of(prof_index):
    return prof_index[len('skill-'):] if prof_index.startswith('skill-') else None


def options_list(choice):
    frm = choice.get('from', {})
    return frm.get('options', []) if isinstance(frm, dict) else []


def save_from_text(t):
    m = re.search(r'(Strength|Dexterity|Constitution|Intelligence|Wisdom|Charisma) saving throw', t, re.I)
    return ABIL_WORDS[m.group(1).lower()] if m else None


# ---------------------------------------------------------------- species

def species_2014():
    races = load('2014', 'Races')
    subraces = {s['index']: s for s in load('2014', 'Subraces')}
    traits = {t['index']: t for t in load('2014', 'Traits')}
    out = []

    def trait_block(refs):
        res, skills, skill_choices = [], [], 0
        for ref in refs:
            t = traits.get(ref['index'])
            if not t:
                continue
            res.append({'name': t['name'], 'text': text(t.get('desc'))})
            for p in t.get('proficiencies', []):
                s = skill_of(p['index'])
                if s:
                    skills.append(s)
            pc = t.get('proficiency_choices')
            if pc and any(skill_of(o.get('item', {}).get('index', '')) for o in options_list(pc)):
                skill_choices += pc.get('choose', 0)
        return res, skills, skill_choices

    for r in races:
        tr, skills, choices = trait_block(r.get('traits', []))
        ability_choice = None
        abo = r.get('ability_bonus_options')
        if abo:
            opts = [o['ability_score']['name'] for o in options_list(abo)]
            ability_choice = {'count': abo['choose'], 'bonus': 1,
                              'from': [ABIL[o] for o in opts]}
        subs = []
        for ref in r.get('subraces', []):
            s = subraces[ref['index']]
            st, ss, sc = trait_block(s.get('racial_traits', []))
            subs.append({
                'id': s['index'], 'name': s['name'], 'text': text(s.get('desc')),
                'abilityBonus': {ABIL[b['ability_score']['name']]: b['bonus'] for b in s.get('ability_bonuses', [])},
                'traits': st, 'skills': ss,
            })
        out.append({
            'id': r['index'], 'name': r['name'], 'speed': r['speed'], 'size': r['size'],
            'abilityBonus': {ABIL[b['ability_score']['name']]: b['bonus'] for b in r.get('ability_bonuses', [])},
            'abilityChoice': ability_choice,
            'skills': skills, 'skillChoices': choices, 'originFeat': False,
            'languages': r.get('language_desc', ''),
            'text': ' '.join(x for x in [r.get('age', ''), r.get('size_description', '')] if x),
            'traits': tr, 'subraces': subs,
        })
    return out


def species_2024():
    species = load('2024', 'Species')
    subs = {s['index']: s for s in load('2024', 'Subspecies')}
    traits = {t['index']: t for t in load('2024', 'Traits')}
    out = []
    for sp in species:
        tr = [{'name': traits[t['index']]['name'], 'text': text(traits[t['index']])}
              for t in sp.get('traits', []) if t['index'] in traits]
        subl = []
        for ref in sp.get('subspecies', []):
            s = subs.get(ref['index'])
            if not s:
                continue
            st = [{'name': traits[t['index']]['name'], 'text': text(traits[t['index']]),
                   'level': t.get('level', 1)}
                  for t in s.get('traits', []) if t['index'] in traits]
            spells = []
            for t in st:
                m = re.search(r'You (?:know|learn) the (?:spell|cantrip) ([^.]+)\.', t['text'])
                if m:
                    spells.append({'name': m.group(1).strip(), 'level': t.get('level', 1), 'prepared': True})
            subl.append({'id': s['index'], 'name': s['name'], 'text': '', 'abilityBonus': {},
                         'traits': st, 'skills': [], 'spells': spells})
        human = sp['index'] == 'human'
        opts = sp.get('size_options')
        if isinstance(opts, dict):
            opts = [o if isinstance(o, str) else o.get('name', '') for o in (opts.get('from', {}).get('options') or [])]
            opts = [o for o in opts if o] or ['Medium', 'Small']
        size = sp.get('size') or ' or '.join(opts or ['Medium'])
        out.append({
            'id': sp['index'], 'name': sp['name'], 'speed': sp.get('speed', 30), 'size': size,
            'abilityBonus': {}, 'abilityChoice': None,
            'skills': [], 'skillChoices': 1 if human else 0, 'originFeat': human,
            'languages': 'Common plus two languages of your choice',
            'text': sp.get('type', ''), 'traits': tr, 'subraces': subl,
        })
    return out


# ---------------------------------------------------------------- classes

RESOURCES_2014 = {
    'rage_count': ('Rage', 'long'),
    'ki_points': ('Ki Points', 'short'),
    'sorcery_points': ('Sorcery Points', 'long'),
    'channel_divinity_charges': ('Channel Divinity', 'short'),
    'action_surges': ('Action Surge', 'short'),
    'indomitable_uses': ('Indomitable', 'long'),
}
RESOURCES_2024 = {
    'rage_count': ('Rage', 'long'),
    'focus_points': ('Focus Points', 'short'),
    'sorcery_points': ('Sorcery Points', 'long'),
    'channel_divinity_charges': ('Channel Divinity', 'short'),
    'wild_shape_uses': ('Wild Shape', 'short'),
    'second_wind_uses': ('Second Wind', 'short'),
}


def dice_str(v):
    if isinstance(v, dict) and 'dice_count' in v:
        return f"{v['dice_count']}d{v['dice_value']}"
    return v


def _opt_level(f):
    for pr in f.get('prerequisites') or []:
        if pr.get('type') == 'level' and pr.get('level'):
            return pr['level']
    return 1


def _prereq_text(f):
    out = []
    for pr in f.get('prerequisites') or []:
        if pr.get('type') == 'level' and pr.get('level'):
            out.append(f"level {pr['level']}")
        elif pr.get('type') == 'spell':
            out.append(pr['spell'].split('/')[-1].replace('-', ' ') + ' cantrip')
        elif pr.get('type') == 'feature':
            out.append(pr['feature'].split('/')[-1].replace('-', ' '))
    return ('Prerequisite: ' + ', '.join(out) + '. ') if out else ''


def choice_groups_2014(feats, levels, cid):
    """'Choose N' features (Metamagic, Invocations, Hunter's Prey...), by
    subclass index (None for the class itself)."""
    groups = {}
    for f in feats.values():
        if f.get('class', {}).get('index') != cid:
            continue
        fs = f.get('feature_specific') or {}
        idx = f['index']
        if idx in ('fighter-fighting-style', 'paladin-fighting-style', 'ranger-fighting-style'):
            continue
        options, choose = None, 1
        if 'subfeature_options' in fs:
            so = fs['subfeature_options']
            choose = so.get('choose', 1)
            options = []
            for o in so['from']['options']:
                of = feats.get(o.get('item', {}).get('index'))
                if of:
                    options.append({'id': of['index'], 'name': of['name'].split(': ')[-1],
                                    'text': _prereq_text(of) + text(of), 'minLevel': _opt_level(of)})
        else:
            for k, v in fs.items():
                if k.endswith('_type_options'):
                    choose = v.get('choose', 1)
                    options = [{'id': re.sub(r'[^a-z0-9]+', '-', x.lower()), 'name': x.title(), 'text': ''}
                               for x in v['from']['options'] if isinstance(x, str)]
            if 'invocations' in fs:
                options = []
                for o in fs['invocations']:
                    of = feats.get(o['index'])
                    if of:
                        options.append({'id': of['index'], 'name': of['name'].split(': ')[-1],
                                        'text': _prereq_text(of) + text(of), 'minLevel': _opt_level(of)})
                choose = 0  # counts come from the class table
        if options is None:
            continue
        key = re.sub(r'-\d+(-[a-z-]+)?$', '', idx)
        sub = (f.get('subclass') or {}).get('index')
        g = groups.setdefault((sub, key), {'id': key, 'name': re.sub(r'\s*\(.*\)$', '', f['name']).split(': ')[0],
                                           'gains': {}, 'options': []})
        if choose:
            g['gains'][str(f['level'])] = g['gains'].get(str(f['level']), 0) + choose
        for o in options:
            if not any(x['id'] == o['id'] for x in g['options']):
                g['options'].append(o)
        if 'invocations' in fs:
            prev = 0
            for lv in sorted([l for l in levels if l.get('class', {}).get('index') == cid and 'subclass' not in l],
                             key=lambda l: l['level']):
                n = (lv.get('class_specific') or {}).get('invocations_known') or 0
                if n > prev:
                    g['gains'][str(lv['level'])] = n - prev
                    prev = n
    return groups


def choice_groups_2024(levels, cid):
    """The 2024 SRD names these features but doesn't list their options, so
    the player writes in what they picked."""
    out = []
    if cid == 'warlock':
        gains, prev = {}, 0
        for lv in sorted([l for l in levels if l.get('class', {}).get('index') == cid and 'subclass' not in l],
                         key=lambda l: l['level']):
            n = (lv.get('class_specific') or {}).get('eldritch_invocations') or 0
            if n > prev:
                gains[str(lv['level'])] = n - prev
                prev = n
        out.append({'id': 'eldritch-invocations', 'name': 'Eldritch Invocations', 'gains': gains, 'options': []})
    if cid == 'sorcerer':
        out.append({'id': 'metamagic', 'name': 'Metamagic', 'gains': {'2': 2, '10': 2, '17': 2}, 'options': []})
    return out


def classes(rules):
    cls_data = load(rules, 'Classes')
    levels = load(rules, 'Levels')
    feats = {f['index']: f for f in load(rules, 'Features')}
    sub_data = load(rules, 'Subclasses')
    res_map = RESOURCES_2014 if rules == '2014' else RESOURCES_2024
    fighting_feats = []
    if rules == '2024':
        fighting_feats = [{'id': f['index'], 'name': f['name'], 'text': text(f)}
                          for f in load('2024', 'Feats') if f.get('type') == 'fighting-style']
    out = []
    for c in cls_data:
        cid = c['index']
        skill_count, skill_opts = 0, []
        for pc in c.get('proficiency_choices', []):
            opts = [skill_of(o.get('item', {}).get('index', '')) for o in options_list(pc)]
            opts = [o for o in opts if o]
            if opts:
                skill_count, skill_opts = pc['choose'], opts
        profs = [p['name'] for p in c.get('proficiencies', []) if not p['index'].startswith('saving-throw')]
        armor = [p['index'] for p in c.get('proficiencies', [])
                 if p['index'] in ('light-armor', 'medium-armor', 'heavy-armor', 'shields', 'all-armor')]
        if 'all-armor' in armor:
            armor = ['light-armor', 'medium-armor', 'heavy-armor']
        sc = c.get('spellcasting')
        lv_out = []
        fighting_level, fighting_opts, expertise = None, [], []
        asi_levels = []
        subclass_level = None
        for lv in sorted([l for l in levels if l.get('class', {}).get('index') == cid and 'subclass' not in l],
                         key=lambda l: l['level']):
            f_list = []
            for fr in lv.get('features', []):
                f = feats.get(fr['index'])
                if not f:
                    continue
                if f.get('parent'):
                    continue
                name = f['name']
                f_list.append({'name': name, 'text': text(f)})
                if name.startswith('Ability Score Improvement'):
                    asi_levels.append(lv['level'])
                if name.startswith('Fighting Style') and fighting_level is None:
                    fighting_level = lv['level']
                    if rules == '2014':
                        fighting_opts = [{'id': x['index'], 'name': x['name'].split(': ')[-1], 'text': text(x)}
                                         for x in feats.values() if x.get('parent', {}).get('index') == f['index']]
                    else:
                        fighting_opts = fighting_feats
                if name.startswith('Expertise'):
                    expertise.append(lv['level'])
                if subclass_level is None and (
                        'Subclass' in name or name in ('Primal Path', 'Bard College', 'Divine Domain',
                                                        'Druid Circle', 'Martial Archetype', 'Monastic Tradition',
                                                        'Sacred Oath', 'Ranger Archetype', 'Roguish Archetype',
                                                        'Sorcerous Origin', 'Otherworldly Patron', 'Arcane Tradition')):
                    subclass_level = lv['level']
            spell = lv.get('spellcasting')
            slots = [spell.get(f'spell_slots_level_{i}', 0) for i in range(1, 10)] if spell else []
            cs = lv.get('class_specific') or {}
            resources = {}
            for k, (label, rest) in res_map.items():
                if cs.get(k):
                    resources[label] = {'max': cs[k], 'rest': rest}
            extra = {}
            for k, v in cs.items():
                if k in res_map:
                    continue
                if isinstance(v, (int, str)) or (isinstance(v, dict) and 'dice_count' in v):
                    extra[k] = dice_str(v)
            lv_out.append({
                'level': lv['level'], 'prof': lv.get('prof_bonus', 2), 'features': f_list,
                'cantrips': (spell or {}).get('cantrips_known', 0),
                'spellsKnown': (spell or {}).get('spells_known'),
                'prepared': (spell or {}).get('prepared_spells'),
                'slots': slots, 'resources': resources, 'extra': extra,
            })
        # 2014 subclass pick level for some classes is level 1/2
        if subclass_level is None:
            subclass_level = 3
        groups = choice_groups_2014(feats, levels, cid) if rules == '2014' else {}
        class_choices = ([g for (sb, _), g in groups.items() if sb is None] if rules == '2014'
                         else choice_groups_2024(levels, cid))
        subs = []
        for s in sub_data:
            if s['class']['index'] != cid:
                continue
            if rules == '2014':
                sf = []
                for lv in levels:
                    if lv.get('subclass', {}).get('index') == s['index']:
                        for fr in lv.get('features', []):
                            f = feats.get(fr['index'])
                            if f and not f.get('parent'):
                                sf.append({'level': lv['level'], 'name': f['name'], 'text': text(f)})
                sub_text = text(s.get('desc'))
            else:
                sf = [{'level': f['level'], 'name': f['name'], 'text': text(f)} for f in s.get('features', [])]
                sub_text = text(s)
            sf.sort(key=lambda x: x['level'])
            granted = []
            for sp in s.get('spells') or []:
                lvl, req = 1, None
                for pr in sp.get('prerequisites') or []:
                    m = re.search(r'-(\d+)$', pr.get('index', ''))
                    if pr.get('type') == 'level' and m:
                        lvl = int(m.group(1))
                    if pr.get('type') == 'feature':
                        req = pr.get('index')
                g = {'name': sp['spell']['name'], 'level': lvl, 'prepared': cid != 'warlock'}
                if req:
                    g['requires'] = req
                granted.append(g)
            subs.append({'id': s['index'], 'name': s['name'], 'text': sub_text, 'features': sf,
                         'choices': [g for (sb, _), g in groups.items() if sb == s['index']],
                         'spells': granted})
        caster = 'none'
        if sc:
            full = lv_out[-1]['slots']
            if cid == 'warlock':
                caster = 'pact'
            elif full and full[8] > 0:
                caster = 'full'
            elif full and full[4] > 0:
                caster = 'half'
            else:
                caster = 'third'
        prepares = cid in ('cleric', 'druid', 'paladin', 'wizard') if rules == '2014' else bool(sc)
        out.append({
            'id': cid, 'name': c['name'], 'hitDie': c['hit_die'],
            'saves': [ABIL[s['name']] for s in c.get('saving_throws', [])],
            'skillCount': skill_count, 'skillOptions': skill_opts,
            'proficiencies': profs, 'armor': armor,
            'spellAbility': ABIL[sc['spellcasting_ability']['name']] if sc else None,
            'spellStartLevel': sc.get('level', 1) if sc else None,
            'caster': caster, 'prepares': prepares,
            'subclassLevel': subclass_level, 'asiLevels': asi_levels,
            'fightingStyleLevel': fighting_level, 'fightingStyles': fighting_opts,
            'expertiseLevels': expertise,
            'levels': lv_out, 'subclasses': subs, 'choices': class_choices,
        })
    return out


# ---------------------------------------------------------------- backgrounds, feats

def bg_tables(b):
    out = {}
    for key, name in [('personality_traits', 'Personality Trait'), ('ideals', 'Ideal'),
                      ('bonds', 'Bond'), ('flaws', 'Flaw')]:
        opts = ((b.get(key) or {}).get('from') or {}).get('options') or []
        items = [o.get('string') or o.get('desc') for o in opts]
        items = [i for i in items if i]
        if items:
            out[name] = items
    return out


def backgrounds(rules):
    out = []
    for b in load(rules, 'Backgrounds'):
        profs = b.get('starting_proficiencies') or b.get('proficiencies') or []
        skills = [skill_of(p['index']) for p in profs if skill_of(p['index'])]
        tools = [p['name'].replace('Tool: ', '') for p in profs if not skill_of(p['index'])]
        feat = b.get('feat')
        feature = b.get('feature')
        lang = b.get('language_options')
        out.append({
            'id': b['index'], 'name': b['name'], 'skills': skills, 'tools': tools,
            'languages': f"{lang['choose']} languages of your choice" if lang else '',
            'abilityOptions': [ABIL[a['name']] for a in b.get('ability_scores', [])],
            'feat': feat['index'] if feat else None,
            'featNote': feat.get('note') if feat else None,
            'feature': {'name': feature['name'], 'text': text(feature.get('desc'))} if feature else None,
            'tables': bg_tables(b),
        })
    return out


def feats(rules):
    out = []
    for f in load(rules, 'Feats'):
        out.append({'id': f['index'], 'name': f['name'], 'category': f.get('type', 'general'),
                    'text': text(f)})
    return out


# ---------------------------------------------------------------- equipment

def equipment(rules):
    weapons, armor = [], []
    masteries = {}
    if rules == '2024':
        masteries = {m['name']: text(m) for m in load('2024', 'Weapon-Mastery-Properties')}
    for e in load(rules, 'Equipment'):
        cats = [c['index'] for c in e.get('equipment_categories', [])]
        if rules == '2014':
            is_weapon = e.get('equipment_category', {}).get('index') == 'weapon'
            is_armor = e.get('equipment_category', {}).get('index') == 'armor'
        else:
            is_weapon = 'weapons' in cats
            is_armor = 'armor' in cats
        if is_weapon and e.get('damage'):
            if rules == '2014':
                ranged = e.get('weapon_range') == 'Ranged'
                category = (e.get('weapon_category') or 'Simple').lower()
            else:
                ranged = 'ranged-weapons' in cats
                category = 'martial' if 'martial-weapons' in cats else 'simple'
            rng = e.get('range') or {}
            thrown = e.get('throw_range') or {}
            r_text = None
            if rng.get('long'):
                r_text = f"{rng['normal']}/{rng['long']}"
            elif thrown.get('long'):
                r_text = f"{thrown['normal']}/{thrown['long']}"
            two = e.get('two_handed_damage')
            weapons.append({
                'id': e['index'], 'name': e['name'], 'category': category, 'ranged': ranged,
                'damage': e['damage']['damage_dice'], 'damageType': e['damage']['damage_type']['name'].lower(),
                'properties': [p['index'] for p in e.get('properties', [])],
                'range': r_text, 'versatile': two['damage_dice'] if two else None,
                'mastery': e.get('mastery', {}).get('name') if e.get('mastery') else None,
            })
        elif is_armor and e.get('armor_class'):
            if rules == '2014':
                kind = (e.get('armor_category') or '').lower()
            else:
                kind = 'shield' if 'shields' in cats else next(
                    (c.replace('-armor', '') for c in cats if c in ('light-armor', 'medium-armor', 'heavy-armor')), '')
            ac = e['armor_class']
            if kind == 'light' and ac.get('max_bonus') == 2:
                kind = 'medium'  # e.g. Hide is medium armor
            dex_max = 0 if not ac.get('dex_bonus') else (ac.get('max_bonus') if ac.get('max_bonus') is not None else 99)
            armor.append({'id': e['index'], 'name': e['name'], 'type': kind, 'ac': ac['base'],
                          'dexMax': dex_max, 'strReq': e.get('str_minimum', 0) or 0,
                          'stealthDis': bool(e.get('stealth_disadvantage'))})
    return weapons, armor, masteries


# ---------------------------------------------------------------- spells

def spells(rules):
    out = []
    for s in load(rules, 'Spells'):
        desc = text(s)
        dmg = s.get('damage')
        damage = None
        if isinstance(dmg, list):
            dmg = dmg[0] if dmg else None
        if dmg:
            by_char = dmg.get('damage_at_character_level')
            by_slot = dmg.get('damage_at_slot_level')
            damage = {
                'type': (dmg.get('damage_type') or {}).get('name', '').lower(),
                'byCharLevel': by_char,
                'bySlot': by_slot,
            }
        dc = s.get('dc')
        save = ABIL[dc['dc_type']['name']] if dc else save_from_text(desc)
        higher = text(s.get('higher_level'))
        up = re.search(r'increases by (\d+d\d+) for each (?:spell )?slot level above', higher)
        heal = s.get('heal_at_slot_level')
        if not heal:
            hm = re.search(r'regains? (?:a number of )?Hit Points equal to (\d+d\d+)( plus your spellcasting ability modifier)?', desc, re.I)
            if hm:
                heal = {str(s['level']): hm.group(1) + (' + MOD' if hm.group(2) else '')}
        out.append({
            'id': s['index'], 'name': s['name'], 'level': s['level'],
            'school': s.get('school', {}).get('name', ''),
            'castingTime': s.get('casting_time', ''), 'range': s.get('range', ''),
            'components': ', '.join(s.get('components', [])) + (f" ({s['material']})" if s.get('material') else ''),
            'duration': s.get('duration', ''), 'concentration': bool(s.get('concentration')),
            'ritual': bool(s.get('ritual')),
            'text': desc, 'higher': higher,
            'classes': [c['index'] for c in s.get('classes', [])],
            'attack': s.get('attack_type'), 'save': save,
            'damage': damage, 'heal': heal,
            'upcast': up.group(1) if up else None,
        })
    return out


# ---------------------------------------------------------------- monsters

def monsters(rules):
    out = []
    for m in load(rules, 'Monsters'):
        ac = m.get('armor_class') or [{}]
        saves, skills = [], []
        for p in m.get('proficiencies', []):
            n = p['proficiency']['name']
            if n.startswith('Saving Throw: '):
                saves.append(f"{n.replace('Saving Throw: ', '')} +{p['value']}")
            elif n.startswith('Skill: '):
                skills.append(f"{n.replace('Skill: ', '')} +{p['value']}")

        def blocks(key):
            res = []
            for a in m.get(key, []) or []:
                item = {'name': a['name'], 'text': text(a)}
                if a.get('attack_bonus') is not None:
                    item['toHit'] = a['attack_bonus']
                dm = a.get('damage') or []
                dice = [d['damage_dice'] + ' ' + d['damage_type']['name'].lower()
                        for d in dm if isinstance(d, dict) and d.get('damage_dice') and d.get('damage_type')]
                if dice:
                    item['damage'] = dice
                if 'toHit' not in item:
                    mm = re.search(r'(?:to hit|Attack Roll:)\s*\+?(-?\d+)|Attack Roll: \+(\d+)', item['text'])
                    if mm:
                        item['toHit'] = int(mm.group(1) or mm.group(2))
                if 'damage' not in item:
                    hm = re.findall(r'\((\d+d\d+(?:\s*[+-]\s*\d+)?)\)\s*([A-Za-z]+) damage', item['text'])
                    if hm:
                        item['damage'] = [f"{d.replace(' ', '')} {t.lower()}" for d, t in hm]
                res.append(item)
            return res

        speed = ', '.join(f"{k} {v}" if k != 'walk' else v for k, v in (m.get('speed') or {}).items()
                          if isinstance(v, str))
        senses = ', '.join(f"{k.replace('_', ' ')} {v}" for k, v in (m.get('senses') or {}).items())
        out.append({
            'id': m['index'], 'name': m['name'], 'size': m.get('size', ''), 'type': m.get('type', ''),
            'alignment': m.get('alignment', ''), 'ac': ac[0].get('value', 10),
            'hp': m.get('hit_points', 1), 'hitDice': m.get('hit_points_roll') or m.get('hit_dice', ''),
            'speed': speed,
            'scores': {'str': m['strength'], 'dex': m['dexterity'], 'con': m['constitution'],
                       'int': m['intelligence'], 'wis': m['wisdom'], 'cha': m['charisma']},
            'cr': m.get('challenge_rating', 0), 'xp': m.get('xp', 0),
            'saves': ', '.join(saves), 'skills': ', '.join(skills),
            'resist': ', '.join(m.get('damage_resistances', []) or []),
            'immune': ', '.join(m.get('damage_immunities', []) or []),
            'vulnerable': ', '.join(m.get('damage_vulnerabilities', []) or []),
            'conditionImmune': ', '.join(c['name'] if isinstance(c, dict) else c
                                         for c in m.get('condition_immunities', []) or []),
            'senses': senses, 'languages': m.get('languages', ''),
            'traits': blocks('special_abilities'), 'actions': blocks('actions'),
            'bonusActions': blocks('bonus_actions'), 'reactions': blocks('reactions'),
            'legendary': blocks('legendary_actions'),
        })
    return out


def items(rules):
    """Adventuring gear, tools, packs and magic items for the gear catalog."""
    out = []
    for e in load(rules, 'Equipment'):
        cats = [c['index'] for c in e.get('equipment_categories', [])]
        cat = (e.get('equipment_category') or {}).get('index') or (cats[0] if cats else '')
        if cat in ('weapon', 'armor', 'weapons') or 'weapons' in cats or 'armor' in cats:
            continue
        cost = e.get('cost') or {}
        out.append({
            'id': e['index'], 'name': e['name'],
            'category': (e.get('gear_category') or e.get('equipment_category') or {}).get('name')
                        or (e.get('equipment_categories') or [{}])[0].get('name', 'Gear'),
            'cost': f"{cost.get('quantity')} {cost.get('unit')}" if cost else '',
            'weight': e.get('weight') or 0,
            'rarity': '',
            'text': text(e),
        })
    for m in load(rules, 'Magic-Items'):
        if m.get('variant'):
            continue
        out.append({
            'id': 'magic-' + m['index'], 'name': m['name'],
            'category': 'Magic item' + (f" ({m['equipment_category']['name']})" if m.get('equipment_category') else ''),
            'cost': '', 'weight': 0,
            'rarity': (m.get('rarity') or {}).get('name', ''),
            'text': text(m),
        })
    return out


def conditions(rules):
    return [{'name': c['name'], 'text': text(c)} for c in load(rules, 'Conditions')]


def build(rules):
    weapons, armor, masteries = equipment(rules)
    data = {
        '_attribution': ATTRIBUTION,
        'rules': rules,
        'species': species_2014() if rules == '2014' else species_2024(),
        'classes': classes(rules),
        'backgrounds': backgrounds(rules),
        'feats': feats(rules),
        'weapons': weapons,
        'armor': armor,
        'masteries': masteries,
        'spells': spells(rules),
        'monsters': monsters(rules),
        'conditions': conditions(rules),
        'items': items(rules),
    }
    path = os.path.join(OUT, f'srd-{rules}.json')
    with open(path, 'w', encoding='utf-8') as f:
        json.dump(data, f, ensure_ascii=False, separators=(',', ':'))
    print(path, {k: len(v) for k, v in data.items() if isinstance(v, (list, dict))})


if __name__ == '__main__':
    build('2014')
    build('2024')
