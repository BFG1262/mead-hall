"""Builds assets/starter/starter.json: four level 10 heroes and the
original starter adventure "The Drowned Lantern" for a first-time DM.

Everything here is original writing. Monsters, spells and items are
referenced by their SRD 5.1 ids, so no book text is copied.

Run:  python3 tools/make_starter.py
"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRD = json.load(open(os.path.join(ROOT, 'assets/content/srd-2014.json')))
MONSTERS = {m['id']: m for m in SRD['monsters']}
SPELLS = {s['id']: s for s in SRD['spells']}
ITEMS = {i['name'] for i in SRD['items']}
CREATED = '2026-12-10'

# ---------------------------------------------------------------- heroes


def hero(**kw):
    base = {
        'version': 2,
        'rules': '2014',
        'level': 10,
        'abilityMethod': 'standard',
        'backgroundId': 'acolyte',
        'backgroundBonus': {},
        'speciesAbilityPicks': [],
        'speciesSkills': [],
        'expertise': [],
        'fightingStyleId': None,
        'originFeatId': None,
        'masteries': [],
        'cantrips': [],
        'spells': [],
        'spellbook': [],
        'shield': False,
        'hpCurrent': None,
        'hpTemp': 0,
        'resourcesUsed': {},
        'heroicInspiration': False,
        'conditions': [],
        'extraClasses': [],
        'choices': {},
        'xp': 64000,
        'levelsPending': 0,
        'hpAdjust': 0,
        'companions': [],
        'effects': [],
        'beginnerMode': True,
        'diceMode': 'app',
    }
    base.update(kw)
    return base


def asi(**bonus):
    return {'kind': 'asi', 'bonus': bonus, 'featId': None}


HEROES = [
    hero(
        id='starter-torvald',
        name='Torvald Emberbeard',
        speciesId='dwarf', subraceId='hill-dwarf',
        classId='fighter', subclassId='champion',
        baseScores={'str': 15, 'dex': 13, 'con': 14, 'int': 8, 'wis': 12, 'cha': 10},
        classSkills=['athletics', 'perception'],
        fightingStyleId='fighter-fighting-style-great-weapon-fighting',
        choices={'fighter:champion:additional-fighting-style': ['fighter-fighting-style-defense']},
        asi={'4': asi(str=2), '6': asi(str=2), '8': asi(str=1, con=1)},
        armorId='plate-armor',
        weaponIds=['greatsword', 'handaxe', 'handaxe', 'crossbow-heavy'],
        inventory='Backpack, bedroll, mess kit, tinderbox, 10 torches, 10 days of rations, waterskin, '
                  '50 ft of hempen rope, 20 crossbow bolts, a whetstone, his grandmother\'s iron holy symbol',
        gold=140,
        details={
            'alignment': 'Lawful Good', 'age': '96', 'height': '4 ft 5 in', 'weight': '190 lb',
            'eyes': 'Grey', 'skin': 'Ruddy', 'hair': 'Red, braided, singed at the ends',
            'personality': 'Loud, warm and first through every door. Laughs when he gets hit.\n'
                           'Treats every meal as if it might be his last.',
            'ideals': 'Protection. The strong stand in front so the weak can stand behind.',
            'bonds': 'He swore an oath at the Temple of the Lantern to guard its lights, wherever they burn.',
            'flaws': 'He will not retreat, even when he really, really should.',
            'appearance': 'A barrel of a dwarf in battered plate, with a greatsword taller than he is.',
            'allies': 'The Order of the Lantern (temple guards and priests in the city of Varrow).',
        },
        notes='BACKSTORY: Torvald was a temple guard at the Temple of the Lantern in Varrow for forty years '
              'before he went adventuring. The priests there raised him after his clan hall burned. '
              'He still carries a lantern-shaped holy symbol and still thinks of the temple as home.\n\n'
              'HOW TO PLAY HIM: walk up to the biggest monster and hit it with the greatsword (two attacks '
              'each turn). Use Action Surge for a burst of extra attacks, and Second Wind when you get low. '
              'You score a critical hit on a 19 or 20.',
    ),
    hero(
        id='starter-mirela',
        name='Sister Mirela Vance',
        speciesId='human',
        classId='cleric', subclassId='life',
        baseScores={'str': 14, 'dex': 10, 'con': 13, 'int': 8, 'wis': 15, 'cha': 12},
        classSkills=['medicine', 'persuasion'],
        asi={'4': asi(wis=2), '8': asi(wis=2)},
        armorId='splint-armor', shield=True,
        weaponIds=['mace', 'crossbow-light'],
        cantrips=['sacred-flame', 'guidance', 'spare-the-dying', 'light', 'thaumaturgy'],
        spells=['guiding-bolt', 'healing-word', 'sanctuary', 'command', 'shield-of-faith',
                'aid', 'hold-person', 'prayer-of-healing',
                'spirit-guardians', 'mass-healing-word', 'dispel-magic',
                'banishment', 'freedom-of-movement',
                'greater-restoration', 'flame-strike'],
        inventory='Holy symbol (a silver lantern), prayer book, 5 sticks of incense, vestments, '
                  'healer\'s kit (10 uses), 20 crossbow bolts, a diamond worth 300 gp (for Revivify), '
                  'backpack, bedroll, 5 days of rations, waterskin',
        gold=210,
        details={
            'alignment': 'Neutral Good', 'age': '34', 'height': '5 ft 7 in', 'weight': '150 lb',
            'eyes': 'Brown', 'skin': 'Olive', 'hair': 'Black, cropped short',
            'personality': 'Calm in a crisis and fussy about everything else.\n'
                           'Collects other people\'s problems like some people collect coins.',
            'ideals': 'Mercy. Everyone deserves a second chance, even the ones who don\'t want it.',
            'bonds': 'Brother Calder taught her to read. She has not seen him in ten years.',
            'flaws': 'She trusts anyone in a priest\'s robe far more than she should.',
            'appearance': 'A broad-shouldered priestess in dented armour, with a silver lantern on a chain.',
            'allies': 'The Order of the Lantern.',
        },
        notes='BACKSTORY: Mirela grew up as an orphan at the Temple of the Lantern. Brother Calder, who '
              'later went to serve at the little chapel in Saltmere, taught her to read and to pray. '
              'She is the healer of the group and the one the others look to when things go wrong.\n\n'
              'HOW TO PLAY HER: keep everyone alive. Healing Word heals from far away as a bonus action. '
              'Spirit Guardians hurts every enemy that comes near you. Channel Divinity: Preserve Life '
              'heals the whole party a lot in one go. Your domain spells (Bless, Cure Wounds and others) '
              'are always prepared.',
    ),
    hero(
        id='starter-pip',
        name='Pip Underbough',
        speciesId='halfling', subraceId='lightfoot-halfling',
        classId='rogue', subclassId='thief',
        baseScores={'str': 8, 'dex': 15, 'con': 14, 'int': 10, 'wis': 12, 'cha': 13},
        classSkills=['stealth', 'perception', 'sleight-of-hand', 'investigation'],
        expertise=['stealth', 'perception', 'sleight-of-hand', 'investigation'],
        asi={'4': asi(dex=2), '8': asi(dex=1, con=1), '10': asi(wis=1, cha=1)},
        armorId='studded-leather-armor',
        weaponIds=['rapier', 'shortbow', 'dagger', 'dagger'],
        inventory='Thieves\' tools, burglar\'s pack (ball bearings, string, bell, candles, crowbar, hammer, '
                  'pitons, hooded lantern, oil, rations, tinderbox, waterskin, 50 ft of rope), 20 arrows, '
                  'a deck of marked cards, a stolen temple candle snuffer he swears he borrowed',
        gold=325,
        details={
            'alignment': 'Chaotic Good', 'age': '27', 'height': '3 ft 0 in', 'weight': '38 lb',
            'eyes': 'Green', 'skin': 'Tan', 'hair': 'Curly brown',
            'personality': 'Talks constantly, mostly jokes. Pockets anything shiny without thinking.\n'
                           'Goes very quiet when he is actually scared.',
            'ideals': 'Freedom. Nobody should be anyone\'s puppet.',
            'bonds': 'The temple took him in after he was caught stealing their candlesticks. He owes them.',
            'flaws': 'He cannot leave a locked box alone. Ever.',
            'appearance': 'A grinning halfling in dark leathers, with a rapier and far too many pockets.',
            'allies': 'The Order of the Lantern (they still count the candlesticks when he visits).',
        },
        notes='BACKSTORY: Pip was a street thief in Varrow who tried to rob the Temple of the Lantern at '
              'the age of twelve. Instead of handing him to the watch, the priests fed him and gave him '
              'a job. He became their scout and lock-opener, and later an adventurer.\n\n'
              'HOW TO PLAY HIM: stay next to an enemy that a friend is also next to (or attack with '
              'advantage) and you add Sneak Attack, 5d6 extra damage, once per turn. Cunning Action lets '
              'you Dash, Disengage or Hide as a bonus action. Uncanny Dodge halves damage from one hit. '
              'Evasion means area spells often do nothing to you.',
    ),
    hero(
        id='starter-ithrael',
        name='Ithrael Moonwhisper',
        speciesId='elf', subraceId='high-elf',
        classId='wizard', subclassId='evocation',
        baseScores={'str': 8, 'dex': 13, 'con': 14, 'int': 15, 'wis': 12, 'cha': 10},
        classSkills=['arcana', 'investigation'],
        asi={'4': asi(int=2), '8': asi(int=2)},
        armorId=None,
        weaponIds=['quarterstaff', 'dagger'],
        cantrips=['fire-bolt', 'mage-hand', 'ray-of-frost', 'shocking-grasp', 'prestidigitation'],
        spellbook=['magic-missile', 'shield', 'mage-armor', 'detect-magic', 'feather-fall', 'find-familiar',
                   'misty-step', 'scorching-ray', 'invisibility', 'web',
                   'fireball', 'counterspell', 'lightning-bolt', 'fly', 'haste', 'water-breathing',
                   'wall-of-fire', 'greater-invisibility', 'polymorph', 'dimension-door',
                   'cone-of-cold', 'wall-of-force', 'hold-monster', 'animate-objects'],
        spells=['magic-missile', 'shield', 'mage-armor', 'detect-magic',
                'misty-step', 'scorching-ray', 'web',
                'fireball', 'counterspell', 'fly', 'water-breathing',
                'wall-of-fire', 'greater-invisibility',
                'cone-of-cold', 'wall-of-force'],
        inventory='Spellbook (bound in sea-green leather), component pouch, ink and quill, '
                  'a small knife, a lantern-shaped brass compass that always points to Varrow, '
                  'scholar\'s pack, 10 sheets of parchment',
        gold=260,
        details={
            'alignment': 'Neutral Good', 'age': '183', 'height': '5 ft 10 in', 'weight': '125 lb',
            'eyes': 'Silver', 'skin': 'Pale', 'hair': 'White-blonde, very long',
            'personality': 'Precise, polite and a little bit smug.\n'
                           'Writes down everything, including insults, for later.',
            'ideals': 'Knowledge. A fear you understand is a fear you can beat.',
            'bonds': 'She has studied the old sea-lights her whole life and wants to know how the Lantern works.',
            'flaws': 'She solves problems with fire first and asks questions after.',
            'appearance': 'A tall elf in grey-blue robes, ink on her fingers and a staff topped with a tiny lamp.',
            'allies': 'The Order of the Lantern (she is their archivist).',
        },
        notes='BACKSTORY: Ithrael is the archivist of the Temple of the Lantern. She has spent a century '
              'reading about the old sea-lights that the order built along the coast, and she is the '
              'only one of the four who has read about the creature waiting under Saltmere.\n\n'
              'HOW TO PLAY HER: cast Mage Armor at the start of the day. Stay at the back. Fireball and '
              'Cone of Cold hit lots of enemies at once, and Sculpt Spells lets you keep your friends safe '
              'inside them. Shield (a reaction) stops hits, and Counterspell stops enemy spells. '
              'Water Breathing will matter in this adventure.',
    ),
]

# ---------------------------------------------------------------- battle maps

MAPS = {
    'sa-map-docks': ('Saltmere docks at midnight', False, [
        '..##......~~~~~~~~~~~~',
        '..##......~~~~~~~~~~~~',
        'PP........~~~~~~~~~~~~',
        'PP...##.............FF',
        '......#.............FF',
        '.........~~~~~~~~~~~~~',
        '..##.....~~~~~~~~~~~~~',
        '..##.....~~~~~~~~~~~~~',
        '.........~~~~~~~~~~~~~',
        '......#.............F~',
        '......#.............~~',
        '.........~~~~~~~~~~~~~',
        '..###....~~~~~~~~~~~~~',
        '.........~~~~~~~~~~~~~',
    ]),
    'sa-map-cliff': ('The cliff road', False, [
        '########################',
        '###.....#####......#####',
        '........:::.....:.......',
        'PP...............##..F..',
        'PP.......##......##.F...',
        '........###.........F.F.',
        '..::..............::....',
        '........................',
        '~~~.....::.......~~~~~~~',
        '~~~~~~~~~~~~~~~~~~~~~~~~',
        '########################',
        '########################',
    ]),
    'sa-map-chapel': ('The sunken chapel', False, [
        '####################',
        '#......##1##.......#',
        '#.......#.#........#',
        '#...~~~~~~~~~~~~...#',
        '#..~~~~~~4~~~~~~~..#',
        '#..::::~~~~~~::::..#',
        '#.......~~~~.......#',
        '#..::::2...3.::::..#',
        '#..................#',
        '#..::::......::::..#',
        '#..................#',
        '#..::::......::::..#',
        '#..................#',
        '#######......#######',
        '......PP....PP......',
        '....................',
    ]),
    'sa-map-grotto': ('The drowned grotto', True, [
        '######################',
        '#####......###########',
        '###..........~~~~#####',
        '##..........~~~~~~~###',
        '#.......~~~~~~~F~~~~##',
        '#......~~~~~~~~~~~~~.#',
        '#.....~~~~~~~~~~~~~..#',
        '#.....~~~~~~~~~~~~...#',
        '##.....~~~~~~~~~~...##',
        '###.......~~~~~F....##',
        '####...............###',
        '#####....#....#....###',
        '######...........#####',
        '#######....PP....#####',
        '########...PP...######',
        '######################',
    ]),
}


def build_map(map_id, name, fog, rows):
    cols = len(rows[0])
    for r in rows:
        assert len(r) == cols, (map_id, r, len(r), cols)
    walls, difficult, pcs, foes, revealed, numbered = [], [], [], [], [], []
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            k = f'{x},{y}'
            if ch == '#':
                walls.append(k)
            elif ch in '~:':
                difficult.append(k)
            elif ch == 'P':
                pcs.append(k)
            elif ch == 'F':
                foes.append(k)
            elif ch.isdigit():
                numbered.append((int(ch), k))
    # Numbered squares (1, 2, 3...) are foe starts in that order, before any F.
    foes = [k for _, k in sorted(numbered)] + foes
    if fog:
        # The heroes come in at the bottom: show the tunnel they walk in by.
        for y in range(len(rows) - 4, len(rows)):
            for x in range(cols):
                revealed.append(f'{x},{y}')
    return {
        'id': map_id, 'name': name, 'imagePath': None, 'cols': cols, 'rows': len(rows),
        'walls': walls, 'difficult': difficult, 'tokens': [], 'templates': [],
        'fog': fog, 'revealed': revealed, 'approveMoves': False, 'pending': None,
        'pcStart': pcs, 'foeStart': foes,
    }


BATTLE_MAPS = [build_map(k, *v) for k, v in MAPS.items()]

# ---------------------------------------------------------------- encounters

ENCOUNTERS = [
    {
        'id': 'sa-fight-1',
        'name': 'Fight 1: Midnight on the docks',
        'battleMapId': 'sa-map-docks',
        'monsters': {'wight': 3, 'ghoul': 2},
        'notes': 'The drowned dead climb out of the harbour. The 3 wights are the drowned sailors '
                 '(the "Wight" monster), the 2 ghouls are drowned deckhands. They go for whoever is '
                 'nearest. Ghoul claws can paralyse (elves like Ithrael are immune). '
                 'Read: Adventure page "3. Midnight on the docks".',
    },
    {
        'id': 'sa-fight-2',
        'name': 'Fight 2: The wreckers on the cliff road',
        'battleMapId': 'sa-map-cliff',
        'monsters': {'veteran': 3, 'mage': 1},
        'notes': 'Hessa Crane (use the Mage) stays behind the rocks and casts. Her 3 wreckers (Veterans) '
                 'rush the heroes. They are under the aboleth\'s spell: when Hessa drops, the wreckers '
                 'stop, blink and surrender. Read: Adventure page "4. The wreckers on the cliff road".',
    },
    {
        'id': 'sa-fight-3',
        'name': 'Fight 3: The sunken chapel',
        'battleMapId': 'sa-map-chapel',
        'monsters': {'priest': 1, 'chuul': 2, 'water-elemental': 1},
        'notes': 'Brother Calder (use the Priest) stays at the altar and casts. The 2 chuul guard him. '
                 'The water elemental rises from the flooded nave on round 1. Calder is a victim, not a '
                 'villain: when he drops, the heroes can knock him out instead of killing him. '
                 'Read: Adventure page "6. The sunken chapel".',
    },
    {
        'id': 'sa-fight-4',
        'name': 'Fight 4 (the big one): The drowned grotto',
        'battleMapId': 'sa-map-grotto',
        'monsters': {'aboleth': 1, 'chuul': 1},
        'notes': 'Ommuthra the aboleth stays in the deep water and uses Enslave (3 times a day) on the '
                 'strongest-looking hero first. The chuul guards the shore. If the true Lantern is lit, '
                 'the heroes have advantage on saving throws against the aboleth. '
                 'Read: Adventure page "8. The drowned grotto".',
    },
    {
        'id': 'sa-fight-maren',
        'name': 'Only if it goes wrong: Old Maren\'s ghost',
        'battleMapId': None,
        'monsters': {'ghost': 1},
        'notes': 'Only use this if the heroes attack Old Maren instead of talking to her. '
                 'She is meant to be talked to. Read: Adventure page "5. The lighthouse and Old Maren".',
    },
]

for e in ENCOUNTERS:
    for mid in e['monsters']:
        assert mid in MONSTERS, mid

# ---------------------------------------------------------------- journal pages
#
# Adventure pages use a tiny markup the app understands:
#   ## Heading
#   > Read this out loud (lines in a row form one box)
#   - bullet
#   TIP: a tip for a new DM
#   @fight <encounter id>     a button that sets up that fight
#   @loot gold=N xp=N items=A;B   a button that adds treasure to the party loot

PAGES = []


def page(pid, kind, title, body, links=(), fields=None):
    p = {'id': pid, 'kind': kind, 'title': title, 'body': body.strip('\n'),
         'status': 'open', 'links': list(links), 'created': CREATED}
    if fields:
        p['fields'] = fields
    PAGES.append(p)


page('sa-start', 'adventure', '0. START HERE: how to run this adventure', '''
## Welcome, new Dungeon Master

You have never run a game before. That is fine. This adventure is written so you can read it out loud, page by page, and the app does the maths for you. Your players already know how to play their heroes. Your job is only three things:

- Describe what the heroes see and hear (the boxes marked READ THIS OUT LOUD do that for you).
- Ask the players "What do you do?"
- Decide what happens. When you are not sure, ask for a dice roll.

That is the whole job. Nobody expects a perfect game. If you forget a rule, make a call, say "we'll check it later", and keep going. Keeping the game moving is more important than getting a rule exactly right.

## The story in one paragraph

The heroes are four friends who were all raised by the Order of the Lantern, a temple in the city of Varrow. The order built a holy lighthouse in the fishing town of Saltmere long ago. For three weeks that lighthouse has burned GREEN instead of white. Ships wreck on the rocks and townsfolk sleepwalk into the sea at night. The cause is an ancient sea monster (an aboleth) that has woken in a cave under the cliff. It has taken over the mind of Brother Calder, the kind old priest of Saltmere, and used him to poison the lighthouse. The heroes find out what is going on, free the town, relight the true Lantern and kill the monster in its lair.

## How long does it take?

About two evenings of 3 to 4 hours, or one long day. Pages 1 to 5 make a good first session. Pages 6 to 9 make the second.

## Before game night (do this once, about 30 minutes)

- Read pages 1 to 9 in this Journal, in order. You do not need to remember them. You just need to know roughly what happens.
- Look at the ENCOUNTERS tab. The four fights are already set up there, with the right monsters and their own battle map.
- Give each player one of the four heroes: Torvald (fighter), Sister Mirela (cleric, the healer), Pip (rogue) and Ithrael (wizard). Every hero has a short backstory and "how to play" note in their sheet notes. A brand-new player is happiest with Torvald.
- If your players use their own PCs, they open Mead Hall, press JOIN A GAME on the Characters screen, and pick their hero from your list once you are hosting. Nothing to set up on their side. If everyone shares your PC, the heroes are already here.
- Optional: on the Characters screen use the menu on each hero to print their sheet.

## At the table: setting up (5 minutes)

- PARTY tab: press HOST ON WI-FI if players have their own PCs, and they join from their dashboards. If not, tick the four heroes.
- If you have a TV or projector: BATTLE tab, then SHOW ON TV, and drag that window onto the TV. It only ever shows what the players are allowed to see.
- Open this Journal on page 1 and start reading.

## Running a scene (the talking parts)

- Read the box out loud.
- Ask "What do you do?" and let them talk. Let them ask the people in the scene questions. Each person (NPC) has their own Journal page with how they talk and what they know.
- When a hero tries something that could fail, ask for a roll. Pick the skill that fits and a number to beat (the DC):

- Easy: DC 10. Medium: DC 15. Hard: DC 20. Nearly impossible: DC 25.
- If it can't fail, don't roll. Just say yes.
- If it can't succeed, don't roll. Just say no and explain why.
- On the PARTY tab, ASK FOR A ROLL makes all the players roll at once (great for Perception).

TIP: When you don't know what an NPC would say, make them say what a normal, scared fisherman would say. That is almost always right in this town.

## Running a fight (the app does the hard part)

- When the story reaches a fight, the page has a button: SET UP THIS FIGHT. Press it.
- The app puts the heroes and monsters into the INITIATIVE tab, rolls the monsters' initiative, opens the right battle map and puts everyone on it.
- Ask the players to roll initiative and tell you the number. Click their number in the list and type it in.
- Press START COMBAT. The app shows whose turn it is, here, on the players' screens and on the TV.
- On a hero's turn: players on their own PCs pick their target at the top of their Combat tab. When they roll to hit, the app checks it against the monster's AC and tells them HIT or MISS, and their damage comes off the monster by itself. Players sharing your PC tell you their roll: press the minus button on the monster and type the damage.
- On a monster's turn: its attacks open up under its name in the list (click the little arrow if they don't). Press the attack (it says Attack +5 or similar), pick who it attacks, and the app does the rest: it rolls, checks the hero's AC, and takes the damage off the hero. The hero's player sees it on their screen, and the TV shows what happened.
- Made a mistake? Every hit pops up with an UNDO button, and the Recent hits panel on the INITIATIVE tab lets you UNDO or EDIT the last few.
- Fireball and other area spells: put a spell area on the BATTLE tab, then press HIT THEM next to it. The app rolls the damage and everyone's saving throws.
- Press NEXT TURN. Repeat.
- When the monsters are all down (or run away or give up), press END COMBAT.

TIP: Monsters do not have to fight to the death. Scared or beaten monsters surrender or run. That is a good way to end a fight that is dragging on.

TIP: If the heroes are about to lose badly, you may quietly make a monster make a bad choice. The goal is a great story, not a dead party. If a hero drops to 0 hit points, they make death saving throws. Sister Mirela can heal them, and she has Revivify for real emergencies.

## Treasure and experience

Some pages have a button: ADD THIS TREASURE TO THE PARTY LOOT. Press it when the heroes find the treasure. Then, on the PARTY tab, the loot panel lets you hand items to heroes and split the gold and XP.

## When the night is over

Press END SESSION at the top of the DM screen. Tick who was there and write a line or two about what happened. The app saves a copy of everything, writes a session page in the Journal and starts the next session. Heroes whose players couldn't come go on a side quest and still get XP and treasure. Next time you open the campaign, a "Previously on..." recap pops up that you can read out or send to everyone.

## Clocks and clues

The NOTES tab has a clock for the spring tide (the aboleth escapes when it fills) and a list of the clues the heroes can find. Fill one box of the clock each morning and each evening. Tick clues as the heroes find them so you know what they still don't know.

## If the players go off the script

They will. That is the fun part. The town, the people and the monster's plan are all described in the Journal, so you can work out what would happen. Three good tricks:

- Say "Yes, and..." to good ideas. Let clever plans work.
- If they skip something important, let another NPC tell them about it later.
- If you need a minute to think, call a 5-minute snack break. Every DM does it.
''', ['sa-overview', 'sa-1'])

page('sa-overview', 'adventure', '0b. The secret story (DM only)', '''
## What is really going on

Do not tell the players any of this. They find it out piece by piece.

Long ago the Order of the Lantern built a holy lighthouse on the cliff above Saltmere. Its white light was blessed by Saint Ysolde. The order did not build it only for ships. They built it to keep something asleep: Ommuthra, an aboleth, an ancient, huge, fish-like monster with three red eyes and slimy tentacles. Aboleths remember everything that ever happened to them and they can take over people's minds.

The holy light kept Ommuthra asleep in its flooded cave (the drowned grotto) under the cliff for three hundred years.

Two months ago a winter storm cracked the old chapel under the cliff and the sea reached the grotto. Ommuthra woke up, just a little. It reached out with its mind and caught the nearest person who was praying near the water: Brother Calder, the old priest of Saltmere.

Under Ommuthra's control, Calder:

- Pushed Old Maren, the lighthouse keeper, down the lighthouse stairs (she died, and her ghost still walks there).
- Kidnapped Maren's apprentice, Tamsin, and keeps her in the sunken chapel so nobody else knows how to tend the lamp.
- Replaced the holy lamp oil with a slimy green oil made from Ommuthra's mucus. The green light lets Ommuthra's mind reach the whole town. It calls sleepers into the sea, where they drown and come back as its undead servants. It also lures ships onto the rocks.
- Took over the minds of a gang of smugglers (the wreckers) led by Hessa Crane, to keep people away from the lighthouse.

Ommuthra's plan: at the next spring tide (in three days) the sea will be high enough for it to swim out of the grotto into the open ocean, with the whole town as its slaves. The heroes need to stop it before then.

## How to win

- Find out what is going on (the inn, the docks, the wreckers' letter, Old Maren's ghost).
- Free Tamsin and Brother Calder at the sunken chapel, and take back the Saint's Wick.
- Relight the true Lantern (this makes the final fight easier).
- Kill Ommuthra in the drowned grotto.

## The order of the scenes

1. Arrival at the Gull and Anchor inn (talking)
2. The mayor's request (talking)
3. Midnight on the docks (FIGHT 1)
4. The wreckers on the cliff road (FIGHT 2)
5. The lighthouse and Old Maren (talking, a ghost)
6. The sunken chapel (FIGHT 3)
7. Relighting the Lantern (a short challenge)
8. The drowned grotto (FIGHT 4, the big one)
9. The ending

The heroes might do 5 before 4, or skip 7. That is fine. Each page says what to do if things happen in a different order.
''', ['sa-start', 'sa-1', 'sa-npc-ommuthra', 'sa-npc-calder'])

page('sa-1', 'adventure', '1. Arrival at the Gull and Anchor', '''
## Getting started

Before you read the first box, ask each player to introduce their hero: their name, what they look like, and one thing about them. Their sheet notes have everything they need. This takes 5 minutes and gets everyone in the mood.

Then read this out loud:

> A letter found you in Varrow a week ago, sealed with the mark of the Order of the Lantern and written in a shaky hand: "The Lantern of Saltmere has gone wrong. Ships are dying on the Teeth. People are walking into the sea. Please come. Please hurry." It was signed by Oda Hesk, Mayor of Saltmere.
>
> Now, after five days on the coast road, you crest the last hill as the sun sets. Below you, Saltmere clings to the cliffs: a few dozen whitewashed cottages, a stone harbour full of fishing boats, and on the highest point of the headland, the tall grey tower of the lighthouse.
>
> As the last light leaves the sky, the lighthouse lamp flickers to life. It is not white. It is a sick, slimy green, and where its beam sweeps across the town, every dog in Saltmere starts to howl.

Let the players react. Ithrael (the wizard) knows that the Lantern of Saltmere is supposed to burn pure white. Anyone who tries a DC 15 Intelligence (Religion) check remembers that the order built it "to keep the deep things sleeping".

## The inn

The road leads straight to the only inn in town. Read:

> The Gull and Anchor is warm, low and smells of fish stew and wet wool. It is also nearly empty. A few fishermen sit hunched over their mugs and go quiet when you come in. Behind the bar, a big bald man with a fish-hook tattooed on his neck puts down the cup he was polishing and stares at your holy symbols.
>
> "Lantern folk," he says. "Thank the gods. The mayor said you'd come. Sit, sit. Stew's on the house. Pell! Run and fetch the mayor."
>
> A skinny girl of about twelve in a too-big fisherman's coat jumps up from beside the fire, grins at you, and bolts out of the door.

The man is Bram Tully, the innkeeper. Let the heroes talk to him and to the fishermen while they wait for the mayor. See his Journal page for what he knows. The important things he can tell them:

- The light went green three weeks ago, about a week after Old Maren, the lighthouse keeper, fell down the lighthouse stairs and died.
- Brother Calder, the town priest, said he would tend the lamp until a new keeper was found. "Kind old soul. Praying for us day and night, he is. Looks terrible lately."
- Maren's apprentice, a young woman called Tamsin, disappeared the night Maren died. People think she ran away from grief.
- Nine people have walked into the sea at night, asleep. "Not one came back."
- "And the dead are walking on the docks at midnight. My cousin saw them. Drowned men, dripping wet, standing on the pier and looking at the town."

TIP: You don't need to give every fact at once. Let the players ask. If they don't ask much, Bram just talks, because he is scared and talks when he's scared.

When the players have asked their questions (or after about 10 minutes), move on to page 2. The mayor arrives.
''', ['sa-npc-bram', 'sa-npc-pell', 'sa-loc-saltmere', 'sa-2'])

page('sa-2', 'adventure', '2. The mayor\'s request', '''
## The mayor arrives

> The door bangs open in a gust of rain and a short, round woman in a soaked oilskin coat hurries in, with Pell trotting behind her. The woman has a chain of office around her neck and the look of someone who has not slept in a month.
>
> "Oda Hesk, mayor of this sorry town," she says, shaking each of your hands with both of hers. "You came. I wasn't sure anyone would." She sits down heavily. "I'll be plain with you. The lighthouse is cursed, my people are dying, and I'm out of ideas. Whatever's wrong, I need it fixed before it gets worse. Saltmere can pay five hundred gold pieces each. It's everything the town has."

Let the heroes talk to her. See her Journal page. What she knows:

- Everything Bram said, but in more detail. She has a list of the nine people who walked into the sea. One of them was her nephew, Jory.
- She went up to the lighthouse herself two weeks ago. The door was locked and Brother Calder would not let her in. "He said the lamp needed prayer, not company. He looked like he hadn't eaten in days."
- Since then, a gang of rough sailors has been seen on the cliff road to the lighthouse. "Smugglers, I think. Hessa Crane's lot. Wreckers, the old folk call them: people who wait for ships to hit the rocks, then rob them."
- She has not seen Brother Calder in town for a week.

## Pell's secret

At some point, Pell (the girl) tugs on the sleeve of the friendliest-looking hero. If nobody talks to her, she gets brave when the mayor leaves. Read:

> "I seen something," Pell whispers. "Nobody believes me. Three nights back, I was out on the rocks for crabs at low tide. I seen a man in grey robes walking down to the old drowned chapel under the cliff. The one that fell in the sea when my gran was little. He had a lantern. A green one." She swallows. "And he was carrying someone. Over his shoulder. Like a sack of fish."

This is a big clue: the man is Brother Calder, carrying Tamsin to the sunken chapel. The heroes may want to go there right away. That's fine, but the chapel can only be reached at low tide, and the next low tide is tomorrow afternoon. Tell them that (Pell knows the tides).

## What happens next

The mayor gives them rooms at the inn. Bram warns them the dead walk on the docks at midnight. Most groups go to look. If your group goes to bed instead, Pell wakes them at midnight, screaming that her neighbour is walking into the sea. Either way, go to page 3.
''', ['sa-npc-oda', 'sa-npc-pell', 'sa-quest-main', 'sa-3'])

page('sa-3', 'adventure', '3. Midnight on the docks (FIGHT 1)', '''
## The sleepwalkers

> The town bell is silent, but at midnight exactly, doors start to open all along the harbour road. People walk out in their nightclothes, barefoot in the rain: an old man, a young mother, two fishermen, a boy of about ten. Their eyes are open but empty. Each of them is staring up at the green light of the lighthouse, and each of them is walking slowly, steadily, towards the end of the pier and the black water beyond it.
>
> Then the water at the end of the pier starts to bubble. Hands come up over the edge of the stone. Five figures drag themselves up onto the pier: drowned men, grey and bloated, seaweed in their hair and their eyes glowing a faint green. The biggest of them opens its mouth and sea water pours out as it speaks in a gurgling voice. "The Deep is kind. Come home to the Deep."

@fight sa-fight-1

## Running the fight

- Press the SET UP THIS FIGHT button above. The heroes start on the land on the left of the map; the drowned come from the end of the piers on the right.
- The 3 wights are the drowned sailors. The 2 ghouls are drowned deckhands.
- The 6 sleepwalkers are not on the map as monsters. They just keep walking slowly. If the fight lasts more than 4 rounds, one sleepwalker reaches the end of the pier and falls in. A hero can pull them out (DC 12 Strength check, uses their action), or Torvald can just pick one up and carry them.
- A hero can wake a sleepwalker by shaking them hard (an action, no roll needed). They wake up confused and run home.
- The ground with ripples on the map is the harbour water. It counts as difficult terrain (it costs double movement to swim through).

TIP: This is the easiest fight of the adventure. It's a good time for you and the players to learn how combat works in the app. Take it slow.

## After the fight

> As the last of the drowned falls, the green glow fades from its eyes. The sleepwalkers blink, shiver, and look around in confusion. "Where... why am I wet?" mumbles the old man. Out at sea, the green beam of the lighthouse sweeps past, and for a moment every one of you hears a voice, deep and slow and very old, inside your head: "Little lights. I remember your kind."

- Searching the bodies (DC 12 Investigation, or just looking): each drowned sailor wears a charm of green sea-glass that smells like rotten fish. Ithrael (or anyone who makes a DC 15 Arcana check) recognises it: aboleth slime, hardened. Aboleths are ancient sea monsters that take over people's minds.
- One of the drowned men is Jory, the mayor's nephew. The mayor will want to bury him. This is sad, and it should be.
- The townsfolk who were sleepwalking remember only a voice calling them to "come home".

@loot xp=2500

Go to page 4 when the heroes head for the lighthouse, or page 6 if they go straight to the chapel at the next low tide (tomorrow afternoon). If they go to the chapel first, run page 4 when they head up to the lighthouse afterwards.
''', ['sa-loc-docks', 'sa-4'])

page('sa-4', 'adventure', '4. The wreckers on the cliff road (FIGHT 2)', '''
## The road to the lighthouse

> The road to the lighthouse is a narrow track carved into the side of the cliff, with a wall of rock on one side and a sheer drop to the sea on the other. Spray from the waves far below makes the stones slick. The wind howls. Halfway up, the road widens around a tumble of fallen boulders and an overturned cart.
>
> A woman's voice calls out from behind the boulders, bright and cheerful. "That's far enough, Lantern folk! The light is fine. The light is perfect. You should go home." A tall woman in a sea-captain's coat steps out onto a rock. Her eyes are glowing faintly green. "The Deep says you should all go home." Three big sailors with cutlasses climb over the cart. Their eyes are green too.

Ask a hero to make a DC 14 Wisdom (Insight) check. On a success they notice that Hessa and her men look exhausted and terrified behind the green glow, like people trapped in a bad dream.

The heroes can try to talk, but Hessa just repeats "The Deep says go home" and attacks when anyone steps closer.

@fight sa-fight-2

## Running the fight

- Hessa Crane is the Mage. She stays behind the rocks and casts spells. Her big ones are Fireball and Cone of Cold. If she uses them, the app shows the damage when you open her actions. Use a spell area template on the BATTLE tab to show everyone who is caught in it.
- The 3 wreckers are Veterans. They charge and fight hard.
- The rows of ripples at the bottom are the slippery rocks at the edge of the cliff (difficult terrain). The black at the very bottom is the cliff. If anyone gets shoved over it, they fall 60 feet into the sea: 6d6 bludgeoning damage, and they have to climb back up (takes the rest of the fight).
- When Hessa drops to 0 hit points, the wreckers stop fighting at once. Read:

> The green light in the wreckers' eyes flickers and goes out. One of them drops his cutlass, sinks to his knees and starts to cry. "What have we been doing?" he whispers. "Gods, what have we been doing?"

TIP: If Hessa is hit hard, you can let her fall unconscious instead of dying. She becomes very useful if the heroes keep her alive.

## After the fight

- The wreckers (and Hessa, if alive) remember only pieces: a voice in their heads, a priest in grey robes giving them green charms, and nights spent watching ships hit the rocks. They are horrified and beg forgiveness. They go back to town and give themselves up to the mayor.
- Hessa carries a heavy iron key (the lighthouse door key) and a damp folded letter. Give the players this letter as a handout (on the PARTY tab press SEND HANDOUT and paste it in, or just read it out):

> "Keep the road closed until the spring tide. Nobody reaches the Lantern. Nobody. The keeper's girl is safe below in the chapel of the Saint, and she will stay there. The Deep is kind. The Deep remembers. Soon all will remember with it. - C."

- C is Brother Calder. Mirela will recognise his handwriting. This should hurt.

@loot gold=180 xp=4400 items=Potion of Healing;Potion of Healing;Wand of Magic Missiles

Go to page 5: the lighthouse is just up the road.
''', ['sa-npc-hessa', 'sa-loc-cliff', 'sa-5'])

page('sa-5', 'adventure', '5. The lighthouse and Old Maren', '''
## The tower

> The lighthouse is a tall tower of grey stone, older than anything else in Saltmere, with a lantern carved over the iron door. The door is locked. Up close the green light from the top of the tower makes your skin crawl, and there's a smell in the air like low tide and rotting fish.

The door opens with Hessa's key, or Pip can pick the lock (DC 15 with thieves' tools), or Torvald can break it down (DC 18 Strength).

> Inside, a spiral staircase of worn stone winds up and up into darkness. Halfway up, the air goes ice cold. Your breath steams. Somewhere above you, an old woman is crying.

## Old Maren

Old Maren's ghost sits on the stairs where she died. She is confused and angry and has not spoken to anyone in five weeks. Read:

> On a landing halfway up the stairs, an old woman sits hugging her knees. She is grey and see-through, and through her body you can see the stones of the wall. Her neck is bent at a wrong angle. She looks up at you and her face twists with fury. "Who let the dark in?" she shrieks, and every torch you're carrying blows out. "Who let the DARK into my light?"

This is a talking scene, not a fight. Maren is a ghost, but she is not evil. She wants to know who the heroes are and whether they are here to help.

- If the heroes are calm and kind, or mention Tamsin, or show their Lantern holy symbols, she calms down at once.
- If they are rude or threatening, ask for a DC 14 Charisma (Persuasion) check to calm her down.
- If someone attacks her, she attacks back. Only then use the button below (and feel free to have her flee through the wall after a round or two).

@fight sa-fight-maren

## What Maren tells them (once she is calm)

Read or say this in your own words, in a cracked old voice:

> "It was Calder. Dear, sweet old Calder. He came up here one night with his eyes all green and he pushed me. Down I went." She touches her broken neck. "Then he took my Tamsin. Took her down to the Saint's old chapel under the cliff, where the sea came in. And he poured that filth into my lamp."
>
> "My light was holy. It kept the old thing asleep. Under the cliff, it is. Older than the town, older than the order. Big as a boat, with three red eyes, and it sings in your head. Calder's not wicked, you hear? It's IN him."
>
> "You want my light back? You need the Saint's Wick. Calder took it from the lamp and hid it at the chapel altar. And you need clean oil, blessed by someone who means it. Bring them up here and light the lamp, and the old thing will scream."

## Maren's chest

She points to a chest at the top of the stairs, in the room below the lamp. It holds her savings, a ring she wore for rescues at sea, and four potions she kept for sailors who went under: Potions of Water Breathing. These matter for the final fight, which is underwater in places.

@loot gold=60 xp=1000 items=Ring of Swimming;Potion of Water Breathing;Potion of Water Breathing;Potion of Water Breathing;Potion of Water Breathing

## The lamp room

At the very top, the huge glass lamp is full of thick, glowing green slime instead of oil. Touching it makes a hero hear the ancient voice: "Little light. Come down to me." (DC 15 Wisdom save or take 3d6 psychic damage.) Clearing the green slime out and relighting the lamp properly needs the Saint's Wick from the chapel. See page 7.

## Maren's last wish

> "Find my Tamsin," Maren whispers as she starts to fade. "Find my girl. Then I can rest."

Go to page 6 (the sunken chapel) at low tide.
''', ['sa-npc-maren', 'sa-loc-lighthouse', 'sa-quest-tamsin', 'sa-6'])

page('sa-6', 'adventure', '6. The sunken chapel (FIGHT 3)', '''
## Getting there

The sunken chapel can only be reached at low tide (tomorrow afternoon, or any afternoon after that). Pell can show the way across the rocks. Read:

> At low tide the sea pulls back from the foot of the cliff and leaves a field of black rocks, tide pools and slimy weed. Pell leads you across, hopping from rock to rock, until a dark shape looms out of the cliff face: the front of an old stone chapel, half swallowed by the rock, its doors hanging open. Carved over the doorway is a woman holding up a lantern. Saint Ysolde.
>
> Pell stops at the edge of the rocks. "I ain't going in there," she says. "Good luck." She runs back toward town.
>
> Inside, the chapel is a long hall of rotten wooden pews, half flooded with sea water that glows a faint green. At the far end, on a raised stone altar, candles burn with green flames. A young woman is chained to a pillar beside the altar, her head hanging. In front of the altar, an old man in grey robes is praying out loud, his arms raised. "The Deep is kind. The Deep remembers. The Deep..." He stops, and turns, and you see his face. He is smiling, and his eyes are green, and tears are pouring down his cheeks.
>
> "Mirela," says Brother Calder. "Little Mirela. You've grown." Behind him, the water in the nave begins to rise into the shape of a giant, and from the flooded pews, two huge armoured shapes with lobster claws drag themselves out of the water.
>
> "I'm so sorry," Calder sobs. "It won't let me stop."

@fight sa-fight-3

## Running the fight

- Brother Calder is the Priest. He stays behind the altar and casts spells: he heals his monsters and uses Spirit Guardians on heroes who get close.
- The 2 chuul (the armoured lobster-things) guard the aisle. Their tentacles can paralyse. They're slow and tough.
- The water elemental rises from the flooded nave on round 1. It can grab heroes and drown them in its body.
- The pews and flooded floor are difficult terrain.
- Tamsin is chained to the pillar. She takes no part. Nothing attacks her.

TIP: If Mirela talks to Calder during the fight (no action needed, talking is free), let Calder answer. He fights the control, and you can show it: "I taught you to read! Run, child!" He still has to attack, but he could choose a weaker spell.

## When Calder drops

When Calder drops to 0 hit points, the heroes can choose to knock him out instead of killing him. If they do, read:

> The green fades from Calder's eyes and he gasps like a man coming up from deep water. "It's still down there," he whispers. "Below the chapel. The stair behind the altar goes down to it. It's waiting for the spring tide." Then he passes out.

If Mirela casts Greater Restoration on Calder at any point (even during the fight), the aboleth loses its hold on him at once and he stops fighting.

## After the fight

- Tamsin is weak but alive. Freeing her is easy (Pip opens the lock, or Torvald breaks the chain). She knows how the lamp works. If the heroes bring her to the lighthouse, Old Maren's ghost can finally rest.
- On the altar: the Saint's Wick, a long braided cord of white silk that is warm to touch and glows softly. It is the heart of the true Lantern.
- In the reliquary behind the altar (a stone box, DC 15 Investigation to find the hidden catch, or Pip just finds it): a silver-tipped trident and a small bag of temple gold.
- Behind the altar, a crack in the wall opens onto a slimy stair going down into darkness. The stair leads to the drowned grotto (page 8). Cold air blows up it, and it smells of the deep sea.

@loot gold=400 xp=4450 items=Trident of Fish Command;Cloak of Protection

Most groups go to the lighthouse first to relight the lamp (page 7), which makes the last fight easier. If they go straight down the stair, go to page 8. That's allowed. It's just harder.
''', ['sa-npc-calder', 'sa-npc-tamsin', 'sa-loc-chapel', 'sa-item-wick', 'sa-7'])

page('sa-7', 'adventure', '7. Relighting the Lantern', '''
## A short challenge

The heroes need three things to relight the true Lantern. Let them work out how. Every good idea that makes sense should work.

- The Saint's Wick (from the chapel altar).
- Clean oil. Any lamp oil from town will do (Bram has plenty), but it must be blessed. Sister Mirela can bless it with a prayer (no roll needed), or any hero can make a DC 15 Religion check. Tamsin also knows the old blessing and can say it.
- Clearing out the green slime from the lamp. Touching it is dangerous (DC 15 Wisdom save or 3d6 psychic damage, and the voice speaks in their head). Clever ways around this: Ithrael's Mage Hand or Prestidigitation, using tools, burning it out with fire (it burns away with a horrible shriek), or Mirela's holy power (Turn Undead does nothing, but a Light cantrip or any healing spell cast at the slime makes it shrivel). Let any reasonable plan work.

## Lighting it

When the wick is in place, the oil poured and the slime gone, a hero lights the lamp. Read:

> The wick catches. For a heartbeat it burns small and blue, and then the flame climbs, white and gold, and the great glass lens catches it and throws it out across the sea in a beam so bright it hurts to look at. It sweeps over the town, and every window lights up white.
>
> Far below, under the cliff, something screams. You don't hear it with your ears. You hear it inside your skull, a long, furious howl of pain from something very old that has not felt pain in three hundred years. Then silence.
>
> If Tamsin is with you, she is crying and laughing at the same time. On the stairs below, an old woman's voice says, very softly, "That's my girl." When you look, there is nobody there.

## What this changes

- Ommuthra (the aboleth) is hurt and furious. In the final fight, every hero has advantage on saving throws against the aboleth's powers (its Enslave and its tentacle disease).
- No more townsfolk sleepwalk into the sea.
- Old Maren's ghost is at peace (if Tamsin came along).

@loot xp=1000

Now go to page 8: the drowned grotto, down the stair behind the chapel altar.
''', ['sa-item-wick', 'sa-npc-tamsin', 'sa-npc-maren', 'sa-8'])

page('sa-8', 'adventure', '8. The drowned grotto (FIGHT 4)', '''
## Going down

The stair behind the chapel altar goes down for a long, long way. Remind the players to use any potions of Water Breathing they found (or Ithrael's Water Breathing spell, which covers everyone for 24 hours). The grotto is partly flooded and the aboleth lives in the deep water.

> The stair ends at a cave so big that your light does not reach the roof. Water drips everywhere. The walls are covered in a glistening slime, and in the slime there are shapes, like pictures: ships, towers, people kneeling, a city under the sea. They move when you are not looking at them.
>
> Most of the cave is a vast black pool of sea water. As you step off the stair, the surface of the pool begins to bulge. Something huge rises out of it: a body like a giant fish, longer than a fishing boat, with four long tentacles and three red eyes in a row that open one after another and look at you.
>
> The voice fills your mind, so loud it makes your teeth ache. "LITTLE LIGHTS. I remember the ones who built the tower. I remember the day they put me to sleep. I remember everything. And now I will remember YOU."
>
> From the shallows, a huge armoured shape with snapping claws drags itself onto the rock.

@fight sa-fight-4

## Running the fight

- The map starts dark (fog of war). As the heroes move forward or light up the cave, use the fog tool on the BATTLE tab to reveal more of it.
- Ommuthra is the Aboleth. It stays in the deep water as much as it can. It's big (Large), smart and nasty.
- On its turn, it uses Enslave first (up to 3 times a day) on whoever looks strongest, usually Torvald. A hero who fails the save (DC 14 Wisdom) is under its control: they attack their friends instead. They can try the save again each time they take damage, and at the end of each of their turns, so it doesn't last forever.
- It attacks with its tentacles. A hit can give a hero a slimy disease (see its stat block). Mirela's Greater Restoration or Lesser Restoration fixes it after the fight.
- It has Legendary Actions: after a hero's turn, it can do one extra small thing (the app tracks how many it has left). Use them to swipe with its tail or to use its Psychic Drain on an Enslaved hero.
- The chuul guards the shore and grabs anyone who comes close to the water.
- The water squares are difficult terrain unless a hero can swim (the Ring of Swimming!) or is under Water Breathing. Heroes who fight in deep water without a swimming speed have disadvantage on melee attacks unless they use a dagger, javelin, shortsword, spear or trident (Trident of Fish Command!).
- If the true Lantern was lit (page 7), every hero has advantage on saves against the aboleth. Remind them of this when they roll. It feels great.

TIP: This fight is meant to be hard and scary. If it goes badly, the aboleth can make a mistake: it might grab the weakest hero instead of hitting the strongest, or waste an action gloating ("I remember your grandmother, little light"). If it's going too easily, let the aboleth use its Legendary Actions every round.

TIP: If the aboleth drops below 30 hit points, it tries to dive down a crack at the bottom of the pool and escape. The heroes need to stop it. This is a dramatic last round. If they can't stop it, it escapes, badly hurt, to come back in some future adventure. That is a fine ending too.

## When Ommuthra dies

> The aboleth shudders. All three red eyes go dim one after another, and its tentacles go limp. Its huge body sinks slowly into the black water. As it goes, the pictures in the slime on the walls stop moving, and the voice in your heads says, very quietly, almost wondering, "I... forget..."
>
> Then there is only the sound of water dripping, and somewhere far above, faint through all that rock, the bell of Saltmere begins to ring.

## Treasure in the grotto

At the bottom of the shallows, among the bones of three hundred years of drowned sailors, the heroes find old treasure from wrecked ships.

@loot gold=2400 xp=7000 items=Pearl of Power;Necklace of Adaptation;Bag of Holding

Go to page 9.
''', ['sa-npc-ommuthra', 'sa-loc-grotto', 'sa-9'])

page('sa-9', 'adventure', '9. The ending', '''
## Back in Saltmere

> By the time you climb back up into daylight, the whole town is waiting on the rocks below the chapel. When they see you, nobody says anything at first. Then Pell whoops, and suddenly everybody is cheering.
>
> That night the Gull and Anchor is packed to the rafters. Bram Tully cooks every fish in the harbour. Mayor Hesk makes a speech that goes on far too long and ends in tears. Above the town, the Lantern burns white and steady, and its beam sweeps out over a calm, silver sea.

## Loose ends

Go through these with the players. Let them decide what their heroes do.

- The reward: Mayor Hesk gives each hero the promised 500 gold pieces. She gave everything the town had, and the heroes might decide to give some of it back. (Nobody will blame them if they don't.)
- Brother Calder (if alive) wakes up remembering everything he did under the aboleth's control. He wants to stand trial for Old Maren's death. What do the heroes say? Mirela gets the last word with her old teacher.
- Tamsin becomes the new keeper of the Lantern. She asks the heroes to tell the Order of the Lantern in Varrow what happened, so that they send priests to bless the light every year from now on.
- Hessa Crane and the wreckers (if alive) give back what they stole from the wrecked ships and offer to work on the harbour for free for a year.
- Old Maren (if the heroes brought Tamsin to the lighthouse) is gone, at peace. Tamsin finds a note in Maren's handwriting tucked into the lamp: "Keep it burning, girl."

@loot gold=2000 xp=2000

## Well done

You just ran your first adventure. Ask your players what their favourite moment was. Then look at the Journal and the combat LOG tab: the LOG tab keeps a record of everything that happened, and its Recap panel gives you a summary of the session (press COPY to paste it into a message to your players).

## Where to go next

If your group wants more, here are three ideas for a next adventure you can write yourself. Make a new Journal page for each.

- The Order of the Lantern built other lighthouses along the coast. Ithrael's books say there are six. What if one of the others has gone dark too?
- If Ommuthra escaped, it is out in the ocean now, hurt and furious, and it remembers every hero by name.
- The pictures in the grotto slime showed a city under the sea. Aboleths had servants once. Where are they now?
''', ['sa-quest-main', 'sa-start'])

# NPCs
page('sa-npc-oda', 'npc', 'Mayor Oda Hesk', '''
Mayor of Saltmere. Short, round, fifties, grey curls, always damp. Wears an oilskin coat and a heavy brass chain of office.

How she talks: fast and plain, apologises a lot, squeezes people's hands with both of hers.

What she wants: her town safe. She has not slept properly in a month. Her nephew Jory was one of the nine who walked into the sea.

What she knows: the light went green three weeks ago; nine people gone; wreckers on the cliff road; Brother Calder locked her out of the lighthouse two weeks ago and hasn't been seen in town for a week.

Reward: 500 gp per hero, when the light is fixed.
''', ['sa-2', 'sa-loc-saltmere'], fields={
    'attitude': 'friendly',
    'voice': 'Fast and plain. Apologises a lot. Squeezes your hand with both of hers.',
    'knows': 'The light went green 3 weeks ago; 9 people gone; wreckers on the cliff road; Calder locked her out.',
    'wants': 'Her town safe. Her nephew Jory back (he is one of the drowned).',
})

page('sa-npc-bram', 'npc', 'Bram Tully, innkeeper', '''
Owner of the Gull and Anchor. Huge, bald, a fish-hook tattoo on his neck, a former sailor. Kind, superstitious, talks too much when he's scared.

How he talks: deep voice, sailor's sayings ("Calm seas, friend"), touches the iron horseshoe over the bar for luck.

What he knows: the gossip. Old Maren died falling down the lighthouse stairs five weeks ago. Her apprentice Tamsin vanished the same night. The light went green about a week later. Brother Calder said he'd keep the lamp. His cousin saw drowned men standing on the pier at midnight.

He has plenty of lamp oil in his cellar if the heroes need some (page 7).
''', ['sa-1'], fields={
    'attitude': 'friendly',
    'voice': 'Deep voice, sailor sayings ("Calm seas, friend"), touches the horseshoe over the bar for luck.',
    'knows': 'Maren died 5 weeks ago, Tamsin vanished the same night, Calder took over the lamp, drowned men on the pier at midnight.',
    'wants': 'Customers back, and for the dead to stop walking.',
})

page('sa-npc-pell', 'npc', 'Pell, the fisher girl', '''
Twelve years old, skinny, freckled, wears her dead father's huge fishing coat. Brave, cheeky and fast. Knows every rock and tide pool along the coast.

How she talks: quick, a bit rude, says "ain't" a lot, grins at everyone.

What she knows: she saw a man in grey robes carry someone down to the old sunken chapel at low tide three nights ago (Brother Calder carrying Tamsin). She knows the tides: the chapel can only be reached at low tide, in the afternoon.

She will guide the heroes across the rocks but will not go into the chapel.
''', ['sa-2', 'sa-6'], fields={
    'attitude': 'friendly',
    'voice': 'Quick, cheeky, says "ain\'t" a lot, grins at everyone.',
    'knows': 'Saw a grey-robed man carry someone to the sunken chapel at low tide. Knows the tides.',
    'wants': 'To be believed. And maybe a copper or two.',
})

page('sa-npc-calder', 'npc', 'Brother Calder', '''
The old priest of Saltmere's little temple, from the Order of the Lantern. Seventy, thin, gentle, with a bald head and a long white beard. He taught Sister Mirela to read when she was a child in Varrow.

The secret: he is under the control of Ommuthra the aboleth. He has been for two months. He pushed Old Maren down the stairs, kidnapped Tamsin, poisoned the lamp and turned the wreckers into slaves. He knows it all and he hates it, but he cannot stop.

In the fight (page 6) use the Priest stat block. He weeps while he fights.

How to free him: knock him out instead of killing him, or Greater Restoration, or kill the aboleth.

After the adventure he wants to stand trial for what he did.
''', ['sa-6', 'sa-npc-ommuthra', 'sa-overview'], fields={
    'attitude': 'hostile',
    'voice': 'Gentle and kind, even while fighting. Weeps. "The Deep is kind. The Deep remembers."',
    'knows': 'Everything: Maren, Tamsin, the green oil, the wreckers, the spring tide.',
    'wants': 'To be stopped. The aboleth wants the opposite.',
})

page('sa-npc-maren', 'npc', 'Old Maren (a ghost)', '''
The lighthouse keeper for fifty years. Died five weeks ago when Brother Calder pushed her down the lighthouse stairs. Her ghost sits on the stairs where she fell.

How she talks: an old, cracked, angry voice. Calls everyone "you" or "girl" or "boy". Loves Tamsin like a daughter.

She is not evil. She calms down quickly if the heroes are kind, mention Tamsin or show the Lantern holy symbol. Use the Ghost stat block only if the heroes attack her.

She tells the heroes how to relight the true Lantern: the Saint's Wick and blessed oil. She leaves them the potions of Water Breathing in her chest.

She finds peace when Tamsin comes back to the lighthouse.
''', ['sa-5', 'sa-npc-tamsin'], fields={
    'attitude': 'neutral',
    'voice': 'Old, cracked and angry. Calls everyone "girl" or "boy".',
    'knows': 'Calder pushed her. Tamsin is in the chapel. The lamp needs the Saint\'s Wick and blessed oil.',
    'wants': 'Tamsin safe. Her light back.',
})

page('sa-npc-tamsin', 'npc', 'Tamsin, the keeper\'s apprentice', '''
Twenty years old, red hair, strong arms from hauling oil up the lighthouse stairs every day. Brave and practical. Kidnapped by Brother Calder and chained in the sunken chapel for five weeks. She is weak and hungry when she is found but recovers fast.

She knows how the Lantern works, and the old blessing for the oil.

After the adventure she becomes the new keeper.
''', ['sa-6', 'sa-7', 'sa-npc-maren'])

page('sa-npc-hessa', 'npc', 'Hessa Crane, wrecker captain', '''
Smuggler, wrecker and part-time sorceress. Forties, tall, a long sea-captain's coat, a sharp tongue. Not a nice person even on a good day, but not a murderer either. Brother Calder gave her and her crew green sea-glass charms and the aboleth took their minds.

In the fight (page 4) use the Mage stat block. Her 3 wreckers are Veterans.

She carries the lighthouse key and Calder's letter. If she lives, she is horrified by what she did.
''', ['sa-4'], fields={
    'attitude': 'hostile',
    'voice': 'Bright and cheerful, which is creepy. "The Deep says go home."',
    'knows': 'Only pieces once freed: a priest in grey gave them green charms.',
    'wants': '(Under control) to keep everyone away from the lighthouse.',
})

page('sa-npc-ommuthra', 'npc', 'Ommuthra the aboleth', '''
An aboleth: an ancient, huge, fish-like sea monster with three red eyes and four slimy tentacles. Aboleths remember everything that ever happened to them, and everything their ancestors knew. They think of everyone else as toys.

Ommuthra was put to sleep under the cliff three hundred years ago by the holy light of the Lantern. A storm let the sea back into its cave and it woke, just a little. It took over Brother Calder's mind and used him to turn the Lantern green, which lets its mind reach the whole town.

Its plan: at the spring tide (three days after the heroes arrive) the sea will be high enough for it to swim out to the open ocean, taking the town with it as slaves.

How it talks: inside your head, slow and deep and enormous. Calls the heroes "little lights". Loves to say "I remember".

In the fight (page 8) use the Aboleth stat block.
''', ['sa-8', 'sa-overview', 'sa-loc-grotto'], fields={
    'attitude': 'hostile',
    'voice': 'Inside your head, slow, deep and enormous. Calls the heroes "little lights". Loves to say "I remember".',
    'knows': 'Everything that ever happened to it, for thousands of years.',
    'wants': 'To reach the open sea at the spring tide with the town as its slaves.',
})

# Locations
page('sa-loc-saltmere', 'location', 'Saltmere', '''
A small fishing town of about 300 people, built on the cliffs over a stone harbour. Whitewashed cottages, nets drying everywhere, the smell of fish and smoke. Most people fish, mend nets or build boats.

Places: the Gull and Anchor inn (Bram Tully), the mayor's house, the harbour and docks, the little temple (Brother Calder's, empty and dusty), the cliff road up to the lighthouse.

The Teeth: a line of black rocks just outside the harbour, where ships wreck when the light is wrong.

The sunken chapel: the old chapel of Saint Ysolde, which slid into the sea in a landslide sixty years ago. Reachable across the rocks at low tide.
''', ['sa-1', 'sa-npc-oda', 'sa-npc-bram'])

page('sa-loc-docks', 'location', 'The docks', '''
A stone harbour wall with two wooden piers sticking out into deep water. Fishing boats tied up all along it. Crates, barrels and coiled ropes everywhere.

At midnight, the drowned dead climb out of the water at the ends of the piers and the sleepwalkers walk towards them (page 3).
''', ['sa-3'])

page('sa-loc-cliff', 'location', 'The cliff road', '''
A narrow track cut into the cliff, leading up from town to the lighthouse. A rock wall on one side, a 60-foot drop into the sea on the other. Halfway up, the road widens around fallen boulders and an overturned cart: the wreckers' ambush spot (page 4).
''', ['sa-4'])

page('sa-loc-lighthouse', 'location', 'The Lantern (the lighthouse)', '''
A tall tower of grey stone on the highest point of the headland, built by the Order of the Lantern three hundred years ago and blessed by Saint Ysolde. A spiral staircase climbs to a keeper's room and, above it, the lamp room with its huge glass lens.

Its holy white light was built to keep the aboleth asleep, as well as to guide ships. Now it burns green with aboleth slime.

Old Maren's ghost sits on the stairs (page 5). Relighting the true lamp is page 7.
''', ['sa-5', 'sa-7', 'sa-npc-maren'])

page('sa-loc-chapel', 'location', 'The sunken chapel of Saint Ysolde', '''
An old stone chapel that slid down the cliff into the sea sixty years ago. Half buried in the rock, half flooded. Reachable only at low tide across the rocks.

Inside: a long hall of rotten pews in knee-deep glowing water, a raised altar at the far end, a pillar where Tamsin is chained, and behind the altar a crack that opens onto a stair down to the drowned grotto (page 6).
''', ['sa-6', 'sa-loc-grotto'])

page('sa-loc-grotto', 'location', 'The drowned grotto', '''
A huge sea cave deep under the cliff, below the chapel, mostly filled by a black pool of sea water. The walls are covered in slime that holds moving pictures of the aboleth's memories.

Ommuthra the aboleth lives in the pool (page 8). The bottom of the shallows is covered in the bones and treasure of three hundred years of shipwrecks.
''', ['sa-8', 'sa-npc-ommuthra'])

# Quests
page('sa-quest-main', 'quest', 'Fix the Lantern of Saltmere', '''
Mayor Oda Hesk asked the heroes to find out why the lighthouse burns green, stop the sleepwalkers and the wrecks, and make the light right again.

Reward: 500 gp per hero.

Steps: find out who is behind it; free the town from the drowned dead and the wreckers; relight the true Lantern; destroy what is under the cliff.

Tick DONE when Ommuthra is dead (or driven off) and the light burns white.
''', ['sa-2', 'sa-9', 'sa-npc-oda'])

page('sa-quest-tamsin', 'quest', 'Find Tamsin', '''
Old Maren's ghost begs the heroes to find her apprentice Tamsin, who was taken to the sunken chapel by Brother Calder.

Bring Tamsin back to the lighthouse and Maren's ghost can finally rest.
''', ['sa-5', 'sa-6', 'sa-npc-tamsin'])

# Items
page('sa-item-wick', 'item', 'The Saint\'s Wick', '''
A long braided cord of white silk, warm to the touch, glowing softly. The heart of the true Lantern, blessed by Saint Ysolde three hundred years ago. Brother Calder took it out of the lamp and hid it on the chapel altar.

Put it back in the lamp with blessed oil and light it, and the true Lantern burns again (page 7).

It is not treasure. It belongs to the lighthouse, and Tamsin will want it back.
''', ['sa-6', 'sa-7'])

# Check every @fight and @loot line.
enc_ids = {e['id'] for e in ENCOUNTERS}
page_ids = {p['id'] for p in PAGES}
for p in PAGES:
    for l in p['links']:
        assert l in page_ids, (p['id'], l)
    for line in p['body'].split('\n'):
        if line.startswith('@fight '):
            assert line[7:].strip() in enc_ids, line
        if line.startswith('@loot '):
            for part in line[6:].split(' items=')[1:]:
                for name in part.split(';'):
                    assert name in ITEMS, name
    assert '→' not in p['body'] and '—' not in p['body'], p['id']

for h in HEROES:
    for sid in h['cantrips'] + h['spells'] + h['spellbook']:
        assert sid in SPELLS, sid

campaign = {
    'name': 'The Drowned Lantern',
    'rules': '2014',
    'partyIds': [h['id'] for h in HEROES],
    'combatants': [],
    'round': 0,
    'turn': 0,
    'notes': 'Starter adventure: The Drowned Lantern. Open the JOURNAL tab and read '
             '"0. START HERE" first.',
    'encounters': ENCOUNTERS,
    'log': [],
    'session': 1,
    'journal': PAGES,
    'tables': [],
    'clocks': [{'id': 'sa-clock-tide', 'name': 'The spring tide (the aboleth escapes)', 'size': 6, 'filled': 0}],
    'clues': [
        {'id': 'sa-clue-1', 'text': 'The Lantern was built to keep "the deep things" asleep.', 'found': False},
        {'id': 'sa-clue-2', 'text': 'A man in grey robes carried someone to the sunken chapel (Pell).', 'found': False},
        {'id': 'sa-clue-3', 'text': 'The drowned wear green charms of hardened aboleth slime.', 'found': False},
        {'id': 'sa-clue-4', 'text': 'Calder\'s letter: keep the road closed until the spring tide.', 'found': False},
        {'id': 'sa-clue-5', 'text': 'Maren: Calder pushed her, and something old is "in" him.', 'found': False},
        {'id': 'sa-clue-6', 'text': 'Relighting the lamp needs the Saint\'s Wick and blessed oil.', 'found': False},
        {'id': 'sa-clue-7', 'text': 'A stair behind the chapel altar leads down to the grotto.', 'found': False},
    ],
    'maps': [],
    'battleMaps': BATTLE_MAPS,
    'activeBattleId': None,
    'lootGold': 0,
    'lootItems': [],
    'lootXp': 0,
}

out_dir = os.path.join(ROOT, 'assets/starter')
os.makedirs(out_dir, exist_ok=True)
with open(os.path.join(out_dir, 'starter.json'), 'w') as f:
    json.dump({'version': 1, 'heroes': HEROES, 'campaign': campaign}, f, indent=1, ensure_ascii=True)
print('wrote', len(HEROES), 'heroes,', len(PAGES), 'pages,', len(ENCOUNTERS), 'fights,', len(BATTLE_MAPS), 'maps')
