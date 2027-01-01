# 📜 Changelog

## 0.10.4

- **Shorter name in chat:** the Tavern's messages now start with **mTavern:**, in two colors, like the rest of the Mali family. Only the name in chat changes. The addon, its commands and its windows keep their names.

## 0.10.3

**A lot lighter, and color on the shuffleboard bar.**

- **About 120 MB smaller once installed.** The Tavern's art now comes as PNG instead of uncompressed TGA, which takes it from about 140 MB on disk to about 20 MB. Everything looks exactly the same.
- **The shuffleboard power bar** now shows your flavor's color sweep, like billiards. In Chill Mode it fills to 100%, and anything past that turns warning orange. In Clutch Mode the sweep climbs with the needle. On the way back it turns into a dark, greyer copy, so the colors around the mark stand out, and the Release! button takes that color too.

## 0.10.2

**Color on the billiards power bar.**

- **The billiards power bar** now shows your flavor's color sweep. The colors stay in place and pulling back uncovers them, dark to bright, with a thin light tip and a soft glow where the bar ends. Every flavor has its own, and if you've set your own colors, the sweep is made from them.
- **Soulstone is the new default flavor.** If you've picked a flavor before, you keep it.
- **The newest Mali Style,** shared with the rest of the Mali family. Small icons in menus and checkboxes stay crisp.

## 0.10.1

**Friends, invites and the turn clock, dialed in.** Thanks to everyone testing and sending feedback.

- **Friends find each other.** Once you've played a game with someone, you see each other in the lobby at every login, even if the friends list doesn't show them. The lobby marks them "You've played together". Both of you need 0.10.1 for this.
- **Moving between tables is easier.** If you're alone at your own table and no game has started, you can sit at or watch another table, or accept an invite, and your empty table closes as you move over.
- **Invites:**
  - Inviting someone again replaces your first invite.
  - If someone can't take an invite, you're told why: they're in a game, at another table, or answering another invite.
- **The turn clock:**
  - Billiards and shuffleboard give you 90 seconds.
  - Your time starts once the last shot or throw has stopped rolling on your screen.
  - Every game warns you with a tick at 15 seconds left. The nameplate clock turns red and pulses, and billiards and shuffleboard also show "15 seconds!".
- **Clutch Mode** keeps the needle steady through a hitch in the game, so a stutter can't throw for you.
- **`/mgg debug friends`** shows what your friends list gives the addon and who has answered, in case you ever need to report a connection problem.

## 0.10

**Shuffleboard, and a new look for every room.**

- **Shuffleboard, a new pub game for two.** Four pucks each down a long waxed table. Only the furthest puck scores: a point for each zone your pucks reach past your opponent's best, and 4 for a hanger over the far edge. Knock their pucks off to take their points away. Race to 11, 15 or 21.
  - **Two ways to throw:** Chill Mode, where you aim and set the power, or Clutch Mode, a swing meter with power on the way up and accuracy on the way back.
  - **A table for every room,** and eight puck sets to match or mix: Standard, Neon, Vintage, Brimstone, Celestial, Crystal, Marble and Pearl.
  - **Practice against Jester,** who learns how the table runs as the game goes on.
- **Billiards has a new table for every room:** mahogany in the Card Room, aged oak on wine felt in the Tavern, pink-veined black marble with glowing glass pockets in the Lounge, and obsidian in Eldritch, its cloth cracked with green light round a summoning circle. The old tables stay as Classic green, Violet, Crimson, Moss and Ice blue, and the balls and cue match the table.
- **Darts:** new Lounge and Celestial boards, glowing cracks on Eldritch's, and the dark boards glow in their cabinets. Aim lines take each board's own colour.
- **Card tables:** new Card Room, Lounge and Celestial tables, a striped ebony tabletop in the Tavern, and a new Celestial deck. In the gear menu you pick the room first, then the table and deck, which match the room unless you choose.
- **Two rooms have new names:** the Fel Den is now **Eldritch**, and Arcane is now **Celestial**.
- **Each game starts in a different room,** so you see them all. Shuffleboard starts in the Lounge.

## 0.9

**Chess, remade, and a school to learn it in.**

- **Kibitz's Chess School.** Open it from the pawn in the lobby's title bar, or the **?** on any chess table.
  - 39 lessons in four parts: How to play, Playing well, Openings and Checkmates, then a graduation game with coaching.
- **A daily chess puzzle:** a mate in two or three, with a streak to keep. All 653 were found by AI, playing nearly 20,000 games against itself on our own chess engine.
- **Every chess set is remade in 3D,** turned and lit in wood, marble, brass, pewter and crystal, and the Fantasy set is now painted miniatures with glowing magic.
- **Every board is remade,** each with its own frame and moves panel.

## 0.8.1

**A proper finish.**

- **Every game ends with a result plaque** over the board: "You win!", "Jester wins" or "It's a draw", with the score or the reason underneath ("3 racks to 1", "520 to 410", "Checkmate", "Ithras resigned").
  - Its buttons are what comes next: Rematch and Close table for the host, Ask for rematch and Leave table for a guest, Stop watching for a watcher. The × puts it away.
  - It waits a moment after the last move, or until the last shot has played out, and clears when the rematch starts.
- **Winning gets a celebration:** two bursts of confetti from the plaque and a shower across the table, gold light behind the plaque, a glowing rim and sparkles, and a fanfare that depends on your faction: bright brass, or hand drums and a wooden flute.
- **Losing gets a quieter version:** the table dims at the edges, a few muted pieces drift down, and a short falling tune for your faction. A draw, or watching, gets the plaque alone. With game sounds off, the fanfares are off too.
- **Billiards: the last rack says "Wins the match!"**
- **Fixed: the billiards head string was lost under the lamp.** It shows again, and glows gold while you place the cue ball behind it.
- **A shorter minimap tooltip:** how many are online and how many tables are open, with right-click mentioned only when it takes you back to your table or game.

## 0.8

**Mali's Tavern.** A new name, a lobby you can see, play with friends, and new art for the cards and rooms. Everyone at a table needs 0.8: the way the addon talks changed, so 0.7 players don't see 0.8 tables, and the other way round.

- **A new name: Mali's Tavern.** It isn't just guild games any more. The lobby, the welcome, the minimap button and the main-chat lines ("Tavern Lobby >" and "Tavern >") use the new name. `/mgg` still opens the lobby, and your settings carry over.
- **The lobby is a room.**
  - Each table stands on the floor as its game: card tables with the game on the felt, the billiards table with its rack, the chess board, and the dartboard with footprints to step up to.
  - Click a **+** seat to sit, or a table to watch. Your table glows and comes first, pills point to tables out of view, and a Room/List switch keeps the list for anyone who prefers it.
  - Lobby chat keeps the height you drag it to, and resizing a window no longer jumps.
- **Play with friends, guild or no guild.** Your WoW friends list is your friends list: you see each other's tables, sit or watch, and anyone seated can invite anyone by name. Players from different guilds can share a table; lobby chat stays with your guild. "Offline friends" remembers the friends the addon has seen.
- **The table window is a room too,** with your table drawn large, a token on every seat and the host's crown. Invites happen there: click Invite or an open seat for your guildmates and friends who are online, or type a name. A new table option, "Only I invite (guests can suggest)", lets guests suggest names instead.
- **A graphical New table window:** the game and its type on one pane of glass, and the options or house rules on another, each rule with room for its description.
- **New table becomes "Your table" while you're at one,** or "Back to table" while you watch one, and brings that table or your game to the front. Windows that are already open come to the front when you ask for them: New table, and your table when you click it in the lobby.
- **New cards.**
  - Smoother suits, new kings, queens and jacks with bigger art, and a new back for every deck: red harlequin diamonds for the Card Room, a neon moon for the Lounge, oak and leather for the Tavern, cracked stone and runes for the Fel Den, and a starry sky for Arcane.
  - The Lounge and Fel Den decks are dark decks you can read, with a coloured rim and glowing pips. Arcane has a light blue face.
  - Bigger cards on the table for the Spades and Hearts trick, the 31 deck and pile, and the Hold'em board.
  - Broken hearts and spades show as a cracked suit in your own nameplate.
- **New light.** Card tables glow from beneath in the room's colour, with a dark edge around the rail. Billiards and chess have a lamp over the table. Each room's lights move their own way: breathing in the Fel Den and Lounge, flickering lanterns in the Tavern, steady in the Card Room and Arcane.
- **One name for each room everywhere:** Card Room, Lounge, Tavern, Fel Den and Arcane, for decks, tables, cues, dartboards, chess boards and felts. The Classic deck is now Card Room, the Mali deck is Lounge and the Fel deck is Fel Den.
- **Each game opens in its own room** for new players: the lobby in the Lounge, chess in Arcane with the Fantasy set, 31 and Hold'em in the Card Room, Spades in the Tavern, Hearts in Arcane, darts in the Fel Den, and billiards in the Card Room with Vintage balls. Choices you've already made stay.
- **A Fantasy chess set:** humans against orcs, every piece on a short chess foot, lit warm from the front.
- **Jester chatter at practice tables.** Jester, Jinx, Jangles, Juggles and Jollo react to big moments, grumble when they lose, cheer you on and nudge you on a long think, each in their own voice and their nameplate's colour. Only you see it. Untick "Jester chatter at practice" in a game's gear menu to quiet them.
- **A welcome for new players** the first time the lobby opens each session, pointing to the gear, the ?, the seats and New table. It also says that chat is still logged by Blizzard and falls under its Code of Conduct. Tick "Don't show this again"; `/mgg welcome` brings it back.
- **Game windows:** the game's buttons sit in the title bar with a bigger chat below, Resign asks first, and chat logs show whole lines, with long lines wrapping instead of being cut.
- **Buttons look like the games' buttons,** coloured by what they do: green to go, purple to invite or open, red to leave.
- **A new crown** marks the dealer, the button, the breaker and the host, and **open seats are mint** everywhere.
- **Table chat goes only to the people at the table,** and practice tables have a chat of their own.
- **Billiards:**
  - Two new 8-ball house rules: "Sinking an opponent's ball ends your turn" and "British pub rules (two shots)".
  - Fouls name the ball: "Foul: hit the 8 first", or in 9-ball, "Foul: hit the 5 first (the 2 was lowest)".
- **31:** Jester only fills empty seats if you tick "Fill empty seats with Jester", so two people can play on their own.
- **Players outside your guild show their class colour.**
- **Fixed: Resign came back in Hold'em after you'd resigned.** At practice, resigning in Hold'em or darts now ends the game, as it does in the other card games, and the best of the rest wins. At a guild table, once you're out of a game that plays on, the button is Leave.
- **Fixed: text that went blank until a /reload,** like the List button.
- **Fixed: someone who had just logged in could look like a stranger** until the guild roster caught up, so their watch request or chat line was dropped.
- **Fixed: Hold'em could ask for your hole cards too early** after a new hand began.

## 0.7

**Billiards.** 8-ball and 9-ball for two, against a guildmate or Jester. Billiards needs 0.7 at the table; every other game still plays with 0.6.

- **New: Billiards,** a race to 1, 3 or 5 racks.
  - Real physics: spin from the dial, banks, combos, kicks, and every shot worked out the same for every player.
  - Aim with the mouse (hold Shift for fine aim), then pull back and let go. Guide lines show where the balls go, or just the aim line if the host chooses.
  - Call the 8 by clicking a pocket, before the shot or after letting go. With "call every shot", any of your balls that drops in the called pocket counts, combos included.
  - House rules: behind the line after a scratch, call every shot (8-ball), three fouls (9-ball, with a warning on two) and the push-out (9-ball).
  - Shouts for bank shots, combos, kicks and break-and-runs, shown big over the table. Replay the last shot any time.
  - Five tables with matching cues, plus your own pick of cue and ball set: Standard, Glass, Pearl, Vintage or Neon.
  - Jester plays at Easy, Normal and Hard, and takes a moment to line up before he shoots.
- **Voices at every table:** players say hello when they sit down and bye when they leave. On guild tables, someone yawns if a turn runs down to its last ten seconds.
- **The New table list is tidier:** grouped into card, board and pub games, each with its icon. Rules only show for the type of game you pick.
- **Fixed: dropdown lists showed parts of the window through them.**

## 0.6

**Hearts and 31.** Two more card games at the Spades table. Hearts and 31 need 0.6 at the table; Spades, Hold'em, chess and darts still play with 0.5.

- **New: Hearts,** for four, to 100.
  - Pass three cards left, right, across, then hold. The 2 of clubs leads, hearts break with a flash, the queen of spades is 13, and shooting the moon gives everyone else 26.
  - House rules the host can turn on: points on the first trick, the jack of diamonds at -10, the moon as -26 for you, and a game to 50.
  - Your pass travels hidden and only its new owner gets the cards. Every pass and every hand is checked when the hand ends.
- **New: 31,** for two to four.
  - Take from the deck or the pile and throw one back, or knock. Your chips are your lives: the lowest hand pays one into the pot (a low knocker pays two), 31 makes everyone else pay, and the last player with chips takes the pot. Play chips only.
  - House rules the host can turn on: 4 chips each, no free ride, three of a kind as 30½.
  - The cards you draw come to you alone, and every round is checked against the deal.
- **One table for the card games.** Spades, Hearts and 31 share it: the side nameplates sit level at the table, the crown marks the dealer as it does in Hold'em, and the log sits in the top left without a panel, like Hold'em's.
- **Fixed: a table that could stall.** If a player's move got lost and they moved again before it was resent, the lost move was never sent again. Every move now keeps being resent until everyone has it, and a player whose move still can't get through keeps asking for the game until it comes.
- **Fixed: a lost winning move.** If a guest's game-winning move got lost, the host never saw the game end.

## 0.5

**Four games, done properly.** 0.5 keeps the games people actually play, Spades, Hold'em, Chess and Darts, and puts the work into those. Hold'em, chess and darts still play with everyone on 0.4.1. Spades needs 0.5 at the table.

- **New: Spades,** Single or Teams, to 500.
  - Bid how many tricks you'll take (0 is nil, for 100 either way), with bags, and house rules the host can turn on: jokers high, deuce high, blind 0, a minimum bid, and a game to 300 or 1,000.
  - Jester fills any empty seat, takes over for a player who leaves, and plays your turn if you're away for a minute.
  - Your cards come to you alone. When a hand ends every hand is checked against the deal, so a card that wasn't held or a suit that wasn't followed is caught.
  - A log in the corner says who took each trick and with what, the plates show tricks against the bid, and breaking spades gets a flash and a call.
- **Chess has a modern look, now the default:** a framed board in a room, real-looking turned pieces in seven sets, name plaques, trays for captured pieces and a handwritten scoresheet. The classic board is still there in the options.
- **Darts is rebuilt** in a pub cabinet with chalkboard doors, real-size darts, an aim ring, and colors to match each board. New tables start on Cricket.
- **Every game fills its window,** with the room carried to every edge and the chat on a see-through panel over it. At a practice table the chat keeps its place and says it opens when guildmates join.
- **Rooms tidied up:** the night terrace and the Frost deck are now both called Arcane, and every game starts in the Tavern. Anything you already picked stays.
- **Retired:** Checkers, Four in a Row, Kablammo! and Greedle. They built the lobby and tables; the games people play get the attention now.
- **Fixed:** a "your turn" sound that played for moves that weren't yours.

## 0.4.1

**A tidier showdown and softer light.** Plays with everyone on 0.2 and newer.

- **Shown hands no longer overlap.** At the end of a hand, cards show under the top three nameplates and over the bottom two instead of beside them, and they're about a third bigger, so they're easier to read across the table.
- **Room lamps glow softly,** with no bright dot in the middle, and room light no longer spills past the table into the window's margins.
- **The lounge is lit from below:** pink lamps low in the corners and a magenta glow rising from the floor.

## 0.4

**Hold'em gets a room of its own.** Plays with everyone on 0.2 and newer.

- **Rooms:** the table now sits in a room that matches its deck: a card room, a velvet lounge, a tavern, a fel den or a night terrace, with candlelight that flickers and a pool of light on the felt. Pick any of them, or Plain, under Room in the Hold'em options.
- **MALI GAMES is printed in the felt,** tinted to each deck.
- **Character voices:** at the big moments you hear the player's own race and sex. The winner thanks the table after a showdown, laughs or blows a raspberry after a pot stolen with a bet, an all-in shouts "Charge!", a player knocked out sighs, and the table's winner cheers. The Jesters have voices of their own. It plays one line at a time and can be turned off in the Hold'em options.
- **Floating Combat Text glides** smoothly instead of stepping a pixel at a time.
- **Frost is the new default deck.**
- **Fixed:** a player who won more than one pot was named once per pot. Now it's one line with the total, and pots are named when they go to different players.
- **Fixed:** the letter in each nameplate ring now sits dead centre.
- **Fixed:** a game window could be dragged bigger than the screen, leaving its resize corner out of reach. Windows now stop at the screen's edge, and `/mgg reset` puts every window back to its first size and place.

## 0.3.1

- **Fixed blank numbers at the card table.** A chip count, often your own, could show nothing until it changed. The table now draws all its words again just after it opens.
- **The coach says "Well ahead"** where it used to say "Good raise" or "Good bet". It tells you where you stand, not how much to bet. Point at it and it adds that the size is up to you.
- **A tidier gear menu.** The hand log and fanned cards are simply always on now. The other options are renamed "Show Floating Combat Text" and "Use odds coach".
- **A shorter How to play,** down to the hand rankings, casual or tournament, and the odds coach.

## 0.3

**Hold'em gets an odds coach.** Plays with everyone on 0.2 and 0.2.1. Players on older versions just won't see anyone's coach bulb.

- **On your turn,** a small strip above your buttons shows what you're drawing to, your chance to win, and a word on the price: **Good raise** or **Good bet** when you're well ahead, **Good call** when calling pays, **Pricey call** when it doesn't.
- **Point at it for the sums:** what the call costs and what it wins, the chance you need for it to pay, and your outs.
- **It only uses what you can see,** and reads a bet or a raise as a sign of a stronger hand.
- **The host decides:** the coach is on in casual games and off in tournaments by default, or Always, or Off. A bulb on a player's nameplate shows they have it on. Turn yours off in the Hold'em options.
- **Fixed:** a player's chip count could go blank after they folded, until they bet again.

## 0.2.1

- **Fixed an error during combat.** The game sometimes hides whether you're away from addons while you're busy, and Mali Guild Games tripped over it. It now keeps your last known status until the game answers again. The guild list and chat ignore checks got the same protection.

## 0.2

**Texas Hold'em is here.** Sit down with up to five guildmates, or practice against a table of Jesters. Everyone at a Hold'em table needs 0.2. Every other game still plays with 0.1.3 and 0.1.4.

- **Hold'em for 2 to 6 players:** Casual, or a Tournament where the blinds double every 10 hands. Play chips only.
- **Your cards stay yours:** they're dealt to you in a private whisper, never on the guild channel, and watchers never see them. Every showdown is checked against a lock made at the deal, so nobody can show a hand they weren't dealt.
- **A proper card table:** a padded leather rail, your two cards fanned in front of you, and the winning hand lit up at the showdown. Five decks, each with matching chips and its own leather: Classic, Mali, Tavern, Fel and Frost.
- **Easy to follow:** each move floats up over the table, a short log keeps the last few, and the dealer wears a crown. The pot panel shows the street, your session result in Casual, or the next blinds in a Tournament.
- **Practice against up to five Jesters,** each with his own style: one careful, one a bluffer, one who calls too much.
- **A 60-second turn clock** at guild tables, so nobody stalls the game. Run out of time and you check if you can, or fold if you can't.
- **The New table list:** your favorites come first, then the rest by kind. Click a game's star to add it to your favorites or take it off.

**Coming next: friend play,** so you can bring friends from outside your guild to the table.

## 0.1.4

**A painted makeover for Kablammo!, and pieces that turn where you click.** Plays with everyone on 0.1.3, Kablammo! tables included.

- **All ten pieces are redrawn** as Warcraft-style machines of oak, iron and brass, with depth, light from the top-left, a clean outline and a soft shadow.
  - **Harbor:** an ironclad Juggernaut with paddle boxes and bombards, a Frigate under sail, a riveted Submarine, a canvas Zeppelin and a brass Gyrocopter.
  - **Siege:** a Demolisher with a throwing arm, the Siege Wagon (rolling on studded wheels behind a spiked roller), a Catapult, a saw-armed Shredder and a Rocket Cart.
- **The Siege Tank is now the Siege Wagon.**
- **New grounds:**
  - **Siege** is a dry meadow on a cleared battlefield, with stumps, fallen logs, burnt pines at the edges, cart ruts and faint scorch.
  - **Harbor** is deep water with light rippling through it.
- **Sunk pieces burn:** wrecks are charred and broken in two, and flames flicker across every square of them.
- **New marks:** craters dug into the field, splash rings on the water and a glowing fire for hits. Grid lines are scratched into the ground instead of drawn over it in white.
- **Sharper art:** everything is drawn at twice the old resolution, so it stays crisp in a bigger window.
- **Turning a piece during setup works where you click.** Right-click keeps the clicked square in place and slides the piece to the nearest spot that fits. "No room" only shows when nothing around that square fits. A piece you've picked up always turns in your hand.

## 0.1.3

**Kablammo!, lobby notices and a movable lobby chat.** Everyone at a Kablammo! table needs 0.1.3. Every other game still plays with 0.1.2.

- **New game: Kablammo!, for 2 players.** Two hidden fleets on 10×10 grids, in one of two themes picked by the host:
  - **Harbor:** Juggernaut, Frigate, Submarine, Zeppelin and Gyrocopter on open water.
  - **Siege:** Demolisher, Siege Tank, Catapult, Shredder and Rocket Cart on a scorched field.
  - **Setup:** click a piece to pick it up and click a square to put it down. Right-click turns it, and Shuffle places them at random. Ready locks your pieces for the rest of the game.
  - **Wrecks:** a sunk piece turns into a burnt, broken wreck where it lay, with smoke drifting off it, on both players' grids and for watchers.
  - **Fleet trackers:** a strip under each grid shows that side's five pieces, whole while afloat and wrecked once sunk. Hover one for its name and length.
  - **Fair play:** your layout stays on your own computer. Ready sends only a fingerprint of it, and your addon answers each shot for you. When the game ends, both fleets are revealed and checked against their fingerprints and every answer given, including where each sunk piece was said to lie. If anything doesn't match, the whole table is told, and a mismatched winner loses the win.
  - **Optional rules,** off by default: **Salvo** (a shot for each piece you have afloat, shown as pips under the board) and the **Mega Bomb** (one per player, hitting a square and the four around it; the bomb icon shows whether yours is still available).
  - **Practice against Jester:** he hunts on a checkerboard, and Hard weighs every square by how many pieces could still fit there. Once he scores a hit, he follows the line.
- **Lobby notices,** while the lobby window is closed. Each can be switched off in the lobby's gear menu, under "While the lobby is closed":
  - **Lobby chat in your main chat window,** as `MGG Lobby > Name: message`.
  - **New open tables,** as `MGG > Name opened a Darts table (Cricket).` Tables already open when you log in or /reload aren't announced, and neither are invite-only tables.
  - **A gold minimap button** while there's lobby chat you haven't seen. Opening the lobby clears it, and the tooltip says "New lobby chat".
  - **A soft notice sound,** at most once every 30 seconds. Off by default.
  - Your own messages and players you've ignored never make a notice.
- **The line above the lobby chat drags up and down,** a table row at a time. At least 2 tables always show, and the chat keeps room for about 5 lines. Making the window taller gives the extra room to the tables. Double-clicking the line resets it, and the setting is saved per character.
- **Long games sync in parts:** a saved game too long for one addon message is sent in numbered pieces and put back together. Anything that fits still goes as one message, as before.

## 0.1.2

**Getting messages through.** Everyone needs 0.1.2 to play together; older versions show up as **Older** in the player list.

- **Games and chat no longer depend on the guild channel alone.** Testing turned up a guildmate whose messages on the guild channel never reached anyone, while whispers worked fine. That meant their moves and chat silently went missing.
  - Each copy of the addon now checks that its guild messages reach every guildmate it hears from. Anyone they don't reach gets whispered copies instead: lobby chat, table listings and hellos.
  - Moves, table chat, resignations and draws also go by whisper to everyone seated at the table, so a game never hangs on the guild channel.
  - Copies that arrive both ways are used once.
- **Guildmates find each other more reliably:** a short hello every few minutes catches anyone who missed the first one, and someone nobody answers reaches out by whisper.
- **Easier to diagnose:**
  - `/mgg debug report` shows, for each guildmate, whether the guild channel reaches them, when you last heard from them each way, what's waiting to send, and any recent errors.
  - The message log now records what arrives, not just what goes out, and why anything was ignored.
  - An error while handling one message is logged and reported once, and never stops the next message.
- **Lobby:**
  - Lobby chat is now the **Guild Lobby**, named for your guild ("Hearth & Halberd Lobby").
  - Guildmates on another version show **Older** or **Newer** (instead of "Update"), and the tooltip explains what to do.
- **Fixes:**
  - A move waiting in a busy send queue no longer counts as unanswered. It used to be sent again and again, which made the backlog worse.
  - "Trouble getting through" is said once per game instead of every time.
  - Starting a table with empty seats no longer tries to message the empty seats.
  - A Darts game where someone had left could look different after a resync, which could make it resync again.

## 0.1.1

**Two new games, and a lot of polish.** Still early, so please keep the bug reports coming.

- **Darts, for 2 to 4 players:**
  - Aim with two sliders: stop the line sweeping across, then the one sweeping down, and the dart flies where they cross.
  - 301 (double in, double out), 501 (double out), Cricket and Cutthroat Cricket.
  - The host sets the aim speed (Easy, Normal or Hard) and whether the game stops after 20 rounds.
  - Scoreboards for each: remaining scores with a suggested finish, or / X ⊗ marks for Cricket.
  - Calls pop up where each dart lands, plus a summary after every turn.
  - Three boards (Classic pub, Fel, Arcane) on any wall, and throws shown as darts or X marks.
- **Greedle, a goblin's dice game for 2 to 6 players:**
  - Roll six dice, keep what scores, then bank or push your luck. First to 5,000 sets off the final round.
  - Glowing hints show which dice can score, and a pick that can't score tells you why.
  - Five dice sets and nine table surfaces to roll on.
- **Tables for more than two:** dice and darts tables can start with two players seated, and the rest play on if someone leaves.
- **Table modes and rules:** a game can offer more than one way to play, picked by the host when starting the table and shown everywhere the table is named.
- **How to play:** every game window has a **?** with the rules.
- **Chess and Checkers:** square selection frames instead of rings, and corner marks on squares you can capture.
- **Crisper art:** bigger player badges and smoother shrinking for every icon, piece and badge.
- **Fixes:**
  - Rematch and Show game no longer overlap in the table window after a game.
  - Red buttons stay red on hover.

## 0.1

**The first public release.** It's early days, so expect rough edges and please report bugs.

- **A guild game room:**
  - A lobby with tables, a player list and lobby chat.
  - Host a table, open to everyone or invite only. Guildmates sit or watch.
  - Every table has its own chat.
- **Three games:** Four in a Row, Chess and Checkers.
- **Practice against Jester, the computer,** on Easy, Normal or Hard, in any of the three games.
- **Spectators** see every move and stay for rematches.
- **Rematches** swap who goes first. Draw offers are there for chess and checkers.
- **A /reload mid-game is safe.** You come back to the same table and board.
- **Chess:**
  - Complete rules: castling, en passant, promotion and every draw rule.
  - A proper move list with piece icons.
  - Four piece sets (Staunton, Classic, Mali Shard, Arcane).
- **Checkers:** American rules, with forced and multi-jumps and crowning.
- **Twelve board colors,** shared by chess and checkers, or boards that follow your Flavor theme.
- **Mali Flavor theming** across every window, with options behind a gear in the lobby and in each game.
- **A minimap button.** Left-click opens the lobby; right-click takes you back to your game.
- **Network play built to survive a busy guild channel:**
  - Moves are confirmed and resent if lost.
  - Boards resync from the host if they ever disagree.
  - Chat never holds up a move.
- **Checkers** shows just the board and the taken pieces, without a move list.
