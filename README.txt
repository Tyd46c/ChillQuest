ChillQuest - addon for WoW Forever
==================================

A comfort addon for relaxed questing. In English, French, German, Spanish, Italian
and Portuguese.
(Français : voir LISEZMOI.txt · Other European Union languages: LANGUES.txt)

WHAT THE ADDON DOES
-------------------
- Reminds you of completed quests to turn in when you leave a zone.
- "Next quest" button with the next objective, the distance in yards ("Far", "Getting close",
  "Right here", closer / farther) and a TomTom arrow (if TomTom is installed).
- Quest mobs highlighted: monsters useful to one of your quests get a pulsing gold frame on
  their nameplate, a big gold exclamation mark above their head, and what is left to do next
  to it ("3/8", or "Gnoll Paw 2/8" for an item to loot from them). The frame goes away when the
  objective is done, and fades (still) if another player already hit the monster. A "Quest:"
  line is also added to their tooltip (unless Questie already writes it). Works with Blizzard
  nameplates as well as Plater. Without Questie, only monsters to kill are recognized (by
  name); with Questie, also those that drop a quest item. /chill mobs to turn it off,
  /chill mobs list to see what ChillQuest looks for.
  Only a monster that has a nameplate can be highlighted. If the game shows them for your
  target only, a small window offers it at login: one click on "Show nameplates" shows them
  for all enemies ("Don't ask again" silences it). Also in the options ("Nameplates of all
  enemies") or with /chill mobs plates; /chill mobs plates off goes back to the game
  setting. ChillQuest only changes this game setting when you ask.
- Session summary: XP, quests turned in, money, zones visited, best item.
- Class trainer spells: a "book" button when spells can be learned, with the price and the
  money you are missing; catalog of your class (/chill spells all).
- Blue button with a watch (under the clock): level and price of the next batch of spells,
  orange if you are short of money, green otherwise. Hover: the spells and their price. Right-click: short version.
  Shift-click: tooltip with 1 or 3 levels.
  (Visit your class trainer once so that ChillQuest knows the spells: until then, the book shows
  "?". Talent spells you did not take are not counted as "to learn".)
- Talent guide: three leveling builds per class, one per specialization, taken from the
  Icy Veins guides (icy-veins.com/wow-forever) and credited to their authors.
  At each level: "Talent point to place: ..." in the chat, and in the talent window the next
  talent gets a green frame. You click: ChillQuest never places a point by itself. Until you
  choose, the guide follows the build closest to the talents you have already placed.
  /chill talents: the next point and the following ones; /chill talents list and
  /chill talents choose N: pick a build; /chill talents off to turn it off. Talent names are
  shown in your game's language. /chill talents export: your talent tree to copy (Ctrl+C).
  Your own build: plan it on icy-veins.com/wow-forever/talent-calculator, placing the points
  in level order and copy the page address. In game, click "Import a build" (bottom right
  of the talent window, or in the options) and paste it (Ctrl+V): the build is imported and
  followed right away. You can also type /chill followed by the address. The build is kept
  for all your characters of that class; /chill talents del N to delete it.
  A character's tree: "My current tree" in that same window, "Save my tree" in the options,
  or /chill talents save [name] turns it
  into a build for your other characters of that class. ChillQuest notes the order in which
  you place your points; points placed before (without ChillQuest) go first, row by row.
  Saving again updates the same build.
- Professions window: for each reagent of a recipe, how many you have and where to find it
  (vendors, monsters, world objects). A click sets a TomTom arrow to the nearest one.
- /chill arrow: an arrow "on the ground" under your character, instead of the TomTom arrow:
  a flat ring around your feet and the arrow seen from above, on the side to go to, with the
  distance. It follows the camera zoom and does not block clicks. To fit it around your feet:
  "Arrow settings" button in the options (/chill), with Up, Down, Bigger, Smaller buttons.
  /chill arrow again to get the usual TomTom arrow back. (Requires TomTom.)
  The game does not tell where your character is on screen when the camera tilts: the ring
  only fits your feet at your usual angle. If you play with a very low camera, use the
  "fixed compass" ("Compass" button in the settings, or /chill arrow fixed): the same arrow,
  in a circle, at the bottom of the screen above the action bars, right whatever the angle or
  the zoom. While tuning, drag it with the mouse. /chill arrow ground to go back to the ground.
- When you die: the TomTom arrow guides you to your corpse, then goes back to your quest once
  you are resurrected. A small (movable) frame shows the distance in yards, a word ("Far",
  "Very close", "Can resurrect!") and whether you are getting closer or farther.
- Quest reading mode, big clock and time played, range frame for the targeted enemy (distance
  range in yards, a word like "Melee range", "Spell range", "Too far"..., and closer / farther;
  the game does not give an enemy's exact distance: the range is measured with your spells and
  the game's interaction distances).
- Route: at each level gained, a reminder in the chat (spells, talents), the zones for your
  level, and class macros created in one click (/chill route, /chill macros).
- Raid target mark bar (skull, cross...) to click, and Alt + click pings on an enemy or on an
  action bar (/chill marks, /chill ping).
- All bags in a single window: search, sort, free slots and money (as small gold, silver and
  copper coins, or in letters: "Money with coins" setting). The icons at the top pick
  the bags shown (click: show / hide, Shift + click: only that one, right-click: all). Sorted by groups (Equipment, Consumables, Quests...) or bag by bag, in the
  order you choose (name, quantity, value, quality, item level). On the slots: item colour, item
  level, a green arrow if it beats what you wear, red if you can't use it. Padlock at the top: lock
  items (never sold, not even with a right-click at a merchant). "Bigger bag!" button to swap
  bags; a bag dragged onto an icon replaces it. The corner grip widens the window. At the banker,
  the bank opens in the same style, next to it. Special bags (herb pouch, quiver...) get their
  own group, and their free slots are counted apart ("+5 reserved"). Right-click also opens the
  items the game keeps for its own interface (crates, crafting orders). (/chill bags)
- Merchant: automatic repair and selling grey items. A small window also offers the bound
  weapons and armor you no longer need (your class can't wear them, or weaker than what you
  wear): nothing is sold until you click "Sell", never a blue item or better. Clicking a line
  keeps that item for good (/chill merchant keep clears the list). Mailbox: a "Take all" button.
- Alert when a rare monster is in sight. Reminder of your class buffs that are missing or
  about to end (an icon to click). Spells of too low a rank on your action bars
  (Shift + click updates them). Herb, mineral, treasure or beast tracking turned off (the game
  turns it off every time you die): an icon turns it back on in one click.
- Alerts: equipment almost broken, bags almost full, ammo or reagents running low, and a
  screenshot when you gain a level. XP per hour on the clock.
  For mages: conjured water or food below 10, a missing mana gem, and a reminder when leaving
  a town if you're short.
  Critical health or mana: a warning light flashes next to your portrait, like in a car (red
  potion: health, blue potion: mana; thresholds in the Alerts tab, Alt + drag to move it).
  Debuffs: a poison, disease, curse or magic effect hits you: a message says so, and whether
  your class can remove it.
- Group dispel (like Decursive): one square per group or raid member, and their pets; it lights
  up in the debuff's colour when you can remove it, and a click casts the right spell. Red cross
  if the player is too far, a sound when an ally is hit. (/chill dispel, Alt + drag to move)
- Chat (like Prat): a button to copy a window's text, clickable web links, names in class
  colours, short channels ([G] instead of [1. General - Stormwind]), time before messages, font
  size, arrows without Alt, Shift + wheel. Messages the game hides are never touched. (/chill chat)
- Grey quests abandoned in one click, automatic "thank" when someone buffs you, right
  double-click fishing, chat hidden or shown with /tc.
- Lua error catcher: errors are kept, and "Copy all" gives a report to paste when reporting
  a bug (/chill errors). It goes dormant if BugGrabber is installed.
- If you keep an older addon that does the same thing (Baganator, Postal, RareScanner,
  BugGrabber, Decursive, Prat...), the ChillQuest module goes dormant by itself: no duplicates.
- New in 1.6.0: ChillQuest replaces other addons; each one turns off with a click in the options
  and stands by if the original addon is installed:
    Action bars (like Bartender): 10 freely placed bars, row, column or grid, square, round,
      diamond or rectangle slots, always shown, on hover or in combat, range and mana colours.
      Off by default ("Action bars" tab).
    Minimap drawer (like MinimapButtonButton), movable game windows (like BlizzMove),
      Alt + click to disenchant, pick locks or feed your pet (like Molinari).
    Arrow and waypoints without TomTom: /way 45 60 Title, pins on the world map.
      All ChillQuest arrows now work without TomTom.
    Gathering HUD (like FarmHud, /chill hud), item score per specialization (like Pawn),
      dungeon entrances on the map (like HandyNotes), SimulationCraft export (/chill simc).
    Fast loot with a list of what you pick up, pet happiness, quest items in tooltips
      (like Plumber). "Get out!": an alarm when you lose health fast while standing still
      (simple GTFO). Clearer nameplates (simple Plater).
    Consumables bar (like ForeverConsumables), "used to craft" in tooltips (learned when you
      open your profession windows), quest tracker by zone (like EnhancedQuestTracker), group
      quests spotted in chat (like GroupQuestFinder).
- New in 1.7.0:
    Bank: "Deposit" and "Withdraw" buttons by group (trade goods, equipment, consumables,
      miscellaneous, quests, or everything except quests and consumables); the bank's bag slots
      (equip, swap, buy); the bank's main container is finally shown.
    Buff about to end: a message and a small sound one minute before a buff of 5 minutes or more
      runs out, even one cast by another player (threshold and sound adjustable).
    Minimap: N, E, S, W letters around the minimap, rotation with your character, "Minimap" tab
      in the options; addon drawer and mage portals inside the clock.
    Consumables bar: at equal level, bought food before conjured, then the smallest stack (to
      empty your bags); mage mana gems.
    Player and target portraits (off by default). Tooltips: merchant sell price, and which of your
      characters already has the item (bags, bank).
    Clock: hearthstone (location, cooldown), spells to learn at your class trainer, mage portals
      (known teleports and portals, runes left).
    Reputation: an on-screen bar that fills up. Quest tracker: the game's tracker stays hidden,
      summarized objectives; quest text readable under nameplates. "Used to craft": a reagent's
      profession even without a known recipe. Movable consumables bar.
    Options: tabs in alphabetical order, every module has its toggle and all its settings,
      "At a glance" grouped by tab. Corner anchor: hold the click to move.
    Fixed: right-click on equipment at a merchant (did not sell), errors in combat, empty HUD
      letters.
- New in 1.9.0:
    Chat, better than voice: conversations window (one per player, kept from one session to the
      next, letter icon under the clock, unread count); messages missed during a fight, a loading
      screen or while away, shown when you're back; reply bubble when someone whispers to you (Yes,
      No, On my way!, After this fight!); whispers read aloud; "I'm here" (your position) and
      sharing a quest with its progress; info when hovering a name; words that alert you like your
      name.
    Chat with the keyboard: Tab completes names; Tab in an empty box changes channel; quick replies
      (a digit then Tab); your messages kept after a /reload; bigger input with a counter;
      "Reply to..." when whispering.
    Search everywhere: a magnifier under the clock; items of all your characters, quests, settings
      and actions, like Everything.
    Auction house: "a buyer has been found" stays on screen until you click it.
    Portraits: target buffs and debuffs; target of target in purple, with "It's targeting you!".
    Windows: a bubble reminds you of "Shift to move" when you drag without Shift.
    Languages: Russian removed; short presentation in the EU languages (LANGUES.txt).
    Fixed: mage button no longer answering after Alt, right-click on a crate to fill, bank deposit
      when a bag refuses an item, health / mana frames above the world map.
- New in 1.8.0:
    Options redone: a search box at the top left finds a setting in every tab and takes you
      there; every page scrolls with the mouse wheel; checkboxes, an icon per tab, and a
      background opacity slider at the bottom left. Welcome window on first launch: everything,
      the essentials or the minimum. Per-character settings, and sharing your settings by a code.
    Quests: accept and turn in automatically (off by default, Shift = nothing automatic), with
      the recommended reward; quest ready to turn in: message, sound and arrow to the giver.
      Quests of each dungeon in a window (right-click a dungeon entrance on the map), Feast of
      Winter Veil (with Questie). The 5 dungeons per hour limit counted in the clock.
    Professions: shopping list (counting your other characters), auction house prices remembered
      and shown in tooltips, recipe profit, what disenchanting gives.
    Gathering: herbs and veins recorded when gathered, on the map and minimap; shared with the
      guild (see "What ChillQuest sends"); GatherMate2's read if it is installed.
    Bank: search (the same as the bags'), warband bank if the game has one, its contents
      remembered ("+ bank · warband" when searching your bags away from the banker); the bank
      window moves on its own.
    Combat: threat bar in a group, combo points, five-second rule (mana), red or blue frame around
      the portrait when health or mana is critical, target of target, "Pull" countdown in a group.
    Chat: player levels, font and outline, your name highlighted, whisper sound, anti-spam filter
      (hidden messages can be read again), clickable links instead of commands.
    Also: nameplates in class colour with its icon; gold per hour and your stats in the clock;
      other players' item level on hover; coordinates on the world map; mage: give water and food
      in one click; "CQ Repas" macro; decline duels, camera further away, game bars that fade out
      of combat (off by default). A /reload no longer resets the session.
    Fixed: error when the professions window opened from an action bar.
- New in 1.10.0:
    Fastest route (known flights, boats, zeppelins, tram, hearthstone, teleports), flight
    countdown, adventure journal, wishlist, target frame (debuffs to reapply), "Give it" your buff,
    spell ready in the middle of the screen, action bars in an arc or a circle.
- New in 1.11.0:
    Play helpers (kills before next level, crowd control timer, "Counterspell!", nearest NPC),
    buff for the whole group, "Drink first!", more visible group dispel.
- New in 1.12.0:
    Quest tracker redone, "Make room" window when the log is full, turn-in round, items marked
    "to sell", screen format (4:3 to 32:9), discreet combat, zone levels and docks on the map,
    reagent restock, "Train all".
    Other classes (only tested outside the game): shaman totems, warlock demon and stones,
    warrior Battle Shout, paladin aura.
- New in 1.19.0:
     Visibility slider on windows; tip of the day; flight times; compass that blinks as you
     get close and moves by its anchor.
    Alert when someone sells cheaper than you at the auction house; gold of all your characters
    when hovering the gold in your bags; loot in the end-of-dungeon summary.
- New in 1.18.0:
    Survival: drowning and fatigue alarm, elites and dangerous quests announced, "ready to go",
      potion and bandage reminder when leaving town;
    quest items better sorted in bags, unique items to keep announced, hearthstone in the
      consumables bar; quick replies up to 255 characters.
- New in 1.17.0:
    Floating button to use quest items;
    Alert when a monster is on you (in a group); clock that splits and resizes; magnet between
    frames; animated border per window; resizable quest tracker; tooltip on chat links and
    Wowhead address; bank: right-click a bag to empty it, slot purchase fixed; Hybris Guild
    Manager button; fewer false buff alerts.
- New in 1.16.0:
    "Getting started" and "What's new" window; new clock that fades without the mouse; window
    backgrounds and animated edges of your choice; bags: "New" and your own groups; boats timed
    and mini-games; missing-buffs alert, free spell, enemy nearby; events, gathering counter,
    quests read aloud; up / down arrows in chat; flight bar fixed.
- New in 1.15.0:
    Adjustable compass (colour, shape, 8 directions, letters, arrow, travel time); tooltip:
    where to get a reagent or consumable; hollow herb and vein markers; clearer item score;
    more visible interrupt alert; messages are prepared in the input box and Enter sends
    them (the game does not let an addon send them).
- New in 1.14.0:
    A small corner anchor to move things (no more Alt or Shift); a single icon bar; quiet chat
    by default; quest complete: offers the next one; quick replies to the
    channel you pick; potion cooldowns.
- New in 1.13.0:
    Dungeon and raid attunements and keys, optional guild sharing; out-of-combat buttons (mage
    water and food, portal or water requests, bandages, cooking, fishing lure); loot roll advice,
    "Before the dungeon", travel companions; recipes that still give skill, expiring mail, wrong
    gear, hearth, locked raids; collapsible quest tracker.
- Everything that belongs to ChillQuest can be moved with the mouse (the message feed:
  Alt + drag).
- Everything can be done with the mouse, without typing commands:
    gear at the top right of the clock, or the ChillQuest minimap button: the options.
    They are sorted in tabs, with a search box at the top left (type "bank", "arrow"...).
    Hover a setting to see what it does. Each
    module is turned on or off in one click. The "Shortcuts" tab lists every click and key
    of ChillQuest.
    "EN" at the top left of the clock (or right-click on the minimap button): switch language.
    Right-click on the "Idea" button: the list of your ideas.
- Keyboard keys to choose in the game (Esc > Options > Keybindings > AddOns > ChillQuest):
  options, bags, route window, spells to learn, write an idea, chat.
- Commands still work: type /chill help in game.


LANGUAGE
--------
ChillQuest speaks English, French, German, Spanish, Italian and Portuguese. It uses
the game's language (a game in another language: English). To switch: the
"Langue / Language" list in the options (General tab), or /chill language en, fr, de, es, it,
pt, ru. The button at the top left of the clock switches between English and the game's
language. /chill language auto: back to the game's language.
Languages other than English and French are machine-translated: found a mistake? Fix it on
ChillQuest's CurseForge page (Localization tab), or report it on GitHub (Issues tab).
Commands work in both languages: /chill arrow and /chill fleche do the same thing.


INSTALLATION
------------
1. Close the game.
2. Open the WoW Forever folder:  World of Warcraft\_forever_\Interface\AddOns
3. Copy the "ChillQuest" folder from the zip into it. You should get:
      ...\Interface\AddOns\ChillQuest\ChillQuest.toc
      ...\Interface\AddOns\ChillQuest\ChillQuest.lua   (and the other .lua files next to it)
4. Start the game. In game, the clock's gear (or /chill) opens the options.

Updating: with the game closed, replace the whole ChillQuest folder with the one from the zip.
Your settings are kept (they are not in this folder). The game must be closed, not just
/reload: it only sees new files when it starts.

Recommended addons (optional):
- Questie: provides the "where to find reagents" database, positions, and the monsters that
  drop a quest item.
- TomTom: shows the direction arrows.


SECURITY
--------
The official zip contains ONLY text files:
      ChillQuest.toc   the .lua files it names (one per feature, and the translations
      Locale_de, Locale_es, Locale_it, Locale_pt)
      Bindings.xml (the names of the keyboard keys)
      LISEZMOI.txt   README.txt   LICENSE.txt
No program. If you find an .exe, .bat, .cmd, .ps1, .dll, .vbs, .js file or an "installer",
it is NOT the official version: delete it without opening it.

What a WoW addon can do: only what the game allows, inside the game.
What it can NOT do (forbidden by Blizzard): read or write files on your computer, go on the
Internet, start a program, see your password or your account.

What ChillQuest saves, only on YOUR computer, in the file
      World of Warcraft\_forever_\WTF\Account\<your account>\SavedVariables\ChillQuest.lua
- your settings (clock, buttons, positions, text size, language...);
- the name, level and class of your characters (for upcoming spells);
- the summary of your last session;
- the spells seen at your class trainers and your class catalog;
- the items seen at vendors, with where the vendor was;
- the talent build chosen for each character, the builds you imported or saved, and the
  order in which each character placed its talent points;
- the ideas you write with /chill idea;
- where you moved the windows, the hidden bags, the grey quests kept aside, the new spells
  already pointed out, the gear you chose to keep and the locked items;
- the Lua errors caught (the error text, for the report to copy);
- the herbs and veins gathered (yours and those received from the guild), the prices seen at
  the auction house, the contents of your characters' bags and bank, the shopping list, your
  dungeon entries of the last hour.
To erase everything: delete this file while the game is closed.

What ChillQuest sends: never any mail, never anything outside the game. Since 1.8.0 there
is an exchange with the guild; here is EVERYTHING that can be seen or is sent:
(The game does not let an addon send a chat message: the messages below are only prepared
in the input box, they are sent only if you press Enter.)
- the "thank" emote (/thank) when a player buffs you, out of combat, once per player every
  10 minutes; turn it off with /chill thanks or in the options (General tab);
- the "out of mana" emote (/oom), only if you turn this option on (off by default);
- guild attunements, only if you turn them on (off by default): the list of your finished dungeon and raid
  attunements, sent to the guild through the hidden addon channel;
- mage: when someone whispers for a portal or water, the offered button invites them and answers "On my
  way!", only if you click it;
- on level up, a button offers to tell the guild: the message is only sent if you click it;
- pings, only when you send them yourself (Alt + click);
- the "Pull" countdown, only when you click it in a group: the game's countdown, or failing
  that one line ("Pull in 10s") prepared for the group chat;
- your whisper replies, only on your click or your Enter key: the bubble's buttons (Yes, No,
  On my way!...) and the input box of the conversations window;
- NEW: your gathering spots shared with the guild. When you pick a herb or mine a vein,
  ChillQuest sends to the guild members who have ChillQuest, through the hidden addon channel
  (not visible in chat): the map, the position (x, y), the kind (herb or vein) and the name of
  the node. Nothing else: not your name beyond what the game attaches to any message, not your
  bags, not your gold. You receive theirs the same way.
  To turn it off: options, "Gathering HUD" tab, "Herbs and veins: share with the guild".

Anyone can read the code: open the .lua files with Notepad (ChillQuest.lua, the core of
the addon, lists what each file does), or on GitHub, with the history of every change:
      https://github.com/Tyd46c/ChillQuest
Nothing is hidden or compressed.


OFFICIAL SOURCE
---------------
ChillQuest is ONLY downloaded from two places:
- the "ChillQuest" page on CurseForge (game: Forever):
      https://www.curseforge.com/wow/addons/chillquest
- its author's GitHub page, "Releases" tab:
      https://github.com/Tyd46c/ChillQuest/releases
(Since 1.8.0, ChillQuest is no longer shared on Discord.)
Never download it anywhere else, nor from a link received in a private message,
even from a guild member.


CHECK THAT YOUR ZIP IS THE RIGHT ONE
------------------------------------
Each version is published with its "fingerprint" (SHA-256): a unique code that changes if a
single character of the zip is modified.
To compute the fingerprint of your zip:
1. Right-click the Start menu > Terminal (or PowerShell).
2. Type (adapting the path and the version):
      Get-FileHash "$HOME\Downloads\ChillQuest-1.8.0.zip"
3. Compare the "Hash" line with the fingerprint published with the version (release notes
   on GitHub or CurseForge).
   Same: it is the official version. Different: do not install it.


LICENSE
-------
MIT license (see LICENSE.txt) - (c) 2026 Tyd46c (Frederic).
Flight times (FlightData.lua) come from the InFlight Taxi Timer addon
(c) TotalPackage, Deranjata, LudiusMaximus - MIT license, included in the file.


IDEAS AND BUGS
--------------
On GitHub (Issues tab) or in the comments of the CurseForge page.
(/chill idea keeps your ideas for yourself only: copy them there to share them.)
For a bug, say what you were doing and paste the error report: options, General tab,
"Lua errors (report)", then "Copy all" (or /chill errors).
