import 'campaign.dart';

/// Mead Hall's own random tables, written for the app.
List<RandomTable> builtinTables() => [
      RandomTable(id: 'bt-names-human', name: 'Human names', category: 'Names', entries: [
        'Aldric', 'Bryn', 'Cassia', 'Doran', 'Elsbet', 'Fenwick', 'Garrow', 'Hilde', 'Isolde', 'Jory',
        'Kestrel', 'Lorne', 'Marisol', 'Nell', 'Osric', 'Perrin', 'Quill', 'Rowena', 'Severin', 'Tamsin',
        'Ulric', 'Vesna', 'Wendel', 'Yara',
      ]),
      RandomTable(id: 'bt-names-dwarf', name: 'Dwarf names', category: 'Names', entries: [
        'Brakka', 'Dolgrim', 'Eirva', 'Furnhild', 'Gorund', 'Helka', 'Ingvald', 'Kazrin', 'Lodda', 'Morgrim',
        'Nalda', 'Orsk', 'Ragni', 'Sturla', 'Thorvi', 'Ulfa', 'Vigdrun', 'Ymir', 'Bofrek', 'Hrunna',
      ]),
      RandomTable(id: 'bt-names-elf', name: 'Elf names', category: 'Names', entries: [
        'Aelindra', 'Caelan', 'Elarion', 'Faelwen', 'Ilyndra', 'Lirael', 'Maelis', 'Naerith', 'Orien', 'Sylvaris',
        'Thalion', 'Vaelith', 'Yseren', 'Erevan', 'Liadon', 'Quessa', 'Rhovan', 'Siriel', 'Talanor', 'Myrra',
      ]),
      RandomTable(id: 'bt-names-halfling', name: 'Halfling names', category: 'Names', entries: [
        'Bramble', 'Cobb', 'Daisy', 'Fennel', 'Hob', 'Juniper', 'Merry', 'Nettle', 'Pip', 'Rosie',
        'Tobin', 'Wren', 'Barley', 'Clover', 'Dimple', 'Hazel', 'Milo', 'Poppy', 'Sorrel', 'Tansy',
      ]),
      RandomTable(id: 'bt-names-orc', name: 'Orc names', category: 'Names', entries: [
        'Grashk', 'Murza', 'Throg', 'Ushka', 'Krell', 'Vorga', 'Dgrub', 'Shazra', 'Bolg', 'Rakka',
        'Gorza', 'Hruk', 'Nazgra', 'Ograsht', 'Zukka', 'Brakh', 'Yurk', 'Skarra',
      ]),
      RandomTable(id: 'bt-tavern', name: 'Tavern names', category: 'Places', entries: [
        'The Drowned Lantern', 'The Gilded Goat', 'The Rusty Anvil', 'The Sleeping Giant', 'The Three Crows',
        'The Crooked Mug', 'The Wandering Hearth', 'The Silver Stag', 'The Burnt Biscuit', 'The Laughing Troll',
        'The Last Candle', 'The Salted Eel', 'The Broken Shield', 'The Merry Widow', 'The Copper Kettle',
        'The Howling Wolf', 'The Lucky Toad', 'The Hollow Oak',
      ]),
      RandomTable(id: 'bt-rumours', name: 'Tavern rumours', category: 'Story', entries: [
        'Fishermen swear the lighthouse lamp has been lit every night, but the keeper died a month ago.',
        'The baker pays in old coins nobody has minted for a hundred years.',
        'Wolves were seen walking upright at the edge of the forest.',
        'A noble\'s daughter ran off with a travelling circus and took the family seal with her.',
        'The old mine reopened, but the miners only work at night and never talk about it.',
        'Someone is buying every cat in town for a silver piece each.',
        'A merchant caravan went into the pass three days ago. Only the horses came back.',
        'The temple bell rang on its own at midnight, twice.',
        'A map to a sunken chapel is being sold in pieces, one piece per buyer.',
        'The mayor has a twin nobody has ever seen in daylight.',
        'Strange lights dance over the marsh when it rains.',
        'The blacksmith forged a sword that hums when goblins are near, then hid it.',
        'Travellers on the east road are paying a toll to someone who isn\'t the city watch.',
        'A dragon\'s egg was found in a farmer\'s hay barn. Or so he says.',
        'The well water tastes of copper since the earthquake.',
        'An old adventurer at the bar will trade a story for a drink. Some of them are true.',
      ]),
      RandomTable(id: 'bt-trinkets', name: 'Pocket loot', category: 'Loot', entries: [
        '3x A handful of copper coins (2d6 cp)', '2x A few silver coins (1d6 sp)', 'A wooden die with only sixes',
        'A love letter, never sent', 'A tin whistle that plays one note', 'A small key with no lock',
        'A dried flower pressed in wax paper', 'A map of a town that doesn\'t exist', 'A tooth carved into a tiny skull',
        'A glass eye', 'A pouch of strange seeds', 'A lucky rabbit\'s foot', 'A gold ring engraved with someone else\'s name',
        'A chess piece made of bone', 'A vial of sand that is always warm', 'A gem worth 10 gp',
        'A bent silver spoon', 'A tiny brass bell',
      ]),
      RandomTable(id: 'bt-treasure', name: 'Small treasure hoard', category: 'Loot', entries: [
        '4x 2d6 x 10 gold pieces', '2x A silver goblet (25 gp)', '2x A potion of healing',
        'A painted wooden mask (25 gp)', 'A pearl (100 gp)', 'A scroll with one level 1 spell',
        'A fine dagger with a jewelled hilt (50 gp)', 'A bag of 3d6 assorted gems worth 10 gp each',
        'An ornate holy symbol (25 gp)', 'A pair of silk gloves (10 gp)', 'A map leading to a bigger hoard',
      ]),
      RandomTable(id: 'bt-weather', name: 'Weather', category: 'Travel', entries: [
        '3x Clear and mild', '2x Overcast and cool', '2x Light rain', 'Heavy rain: travel is slow',
        'Thick fog: you can see 30 feet', 'Strong wind: ranged attacks have disadvantage beyond normal range',
        'Thunderstorm', 'Hot and still', 'Bitter cold', 'Hail for an hour, then sunshine',
      ]),
      RandomTable(id: 'bt-road', name: 'Road encounters', category: 'Travel', entries: [
        'A merchant with a broken cart wheel asks for help', 'Pilgrims singing on their way to a shrine',
        'A patrol of the local guard asks for papers', 'A lost child who claims to be a prince',
        'Bandits pretending to be a toll gate', 'A fallen tree blocks the road', 'A wandering minstrel looking for company',
        'Wolves following at a distance', 'An abandoned camp, the fire still warm', 'A talking crow with a message',
        'A hermit who offers to read your fortune', 'Two farmers arguing over a pig',
      ]),
      RandomTable(id: 'bt-npc-quirk', name: 'NPC quirks', category: 'Story', entries: [
        'Hums while thinking', 'Never makes eye contact', 'Collects buttons', 'Ends every sentence with a question',
        'Constantly eating something', 'Speaks very loudly', 'Overly polite to animals', 'Laughs at the wrong moments',
        'Has a pet rat on their shoulder', 'Tells the same story every time you meet', 'Refuses to say their real name',
        'Taps the table in a rhythm', 'Always smells of smoke', 'Remembers everyone\'s birthday',
      ]),
    ];
