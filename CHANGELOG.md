# 📜 Changelog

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

## Test builds

### 0.10.1-test1

Fixes from the first game night with a friend:

- **Friends find each other.** Once you've played a game with someone, you see each other in the lobby at every login, even when the friends list doesn't help. The lobby marks them "You've played together". The friends list is also read again a few times after you log in, in case it's slow to load.
- **Invites:**
  - Sitting alone at your own table no longer makes you busy. Accept an invite and your empty table closes as you move over.
  - Inviting someone a second time replaces the first invite instead of bouncing off it.
  - When someone really is busy, the message says why: in a game, at another table, or answering another invite.
- **The turn clock in billiards and shuffleboard:**
  - 90 seconds instead of 60.
  - Your time starts once the last shot or throw has finished on your screen.
  - With 15 seconds left you get a "15 seconds!" callout and a tick.
- **The nameplate clock** turns red and pulses for the last 15 seconds, in every game.
- **Clutch Mode:** a hitch in the game no longer carries the needle past the mark and throws for you.
- **A new test tool:** `/mgg debug friends` shows what your friends list gives the addon, and who has answered.

### 0.10-test10

- **Shuffleboard, Clutch Mode:** a power click that came just as the needle turned at the top of the bar threw the puck at once, as far off line as it goes. Now a late power click still sets the power, and the needle comes back to the mark as usual.
- **Shuffleboard starts in the Lounge,** so new players get the Neon pucks.
- **The welcome tips** mention that each game starts in a different room, so you can find what you like.

### 0.10-test9

New billiards tables, and fixes for darts and shuffleboard:

- **Billiards:**
  - **Each room has a new table:**
    - **Card Room:** polished mahogany rails with a gold inlay, brass pockets and pearl diamonds.
    - **Tavern:** aged honey oak rails, hammered iron pockets and brass diamonds, on a deep wine felt.
    - **Lounge:** black marble rails veined in pink with a chrome edge, cyan glass pockets that glow, and neon diamonds, on a dark plum cloth.
    - **Eldritch:** black stone rails with green waves and ember seams, studded iron pockets that drop into a glowing abyss, and purple gem diamonds. The dark cloth is cracked with green light, spreading out from a summoning circle in the middle.
    - **Celestial** keeps its table.
  - **The old tables are still there,** as Classic green, Violet, Crimson, Moss and Ice blue.
  - **Balls and cue match the table** to start with, and each table has its own: Standard in the Card Room, Vintage in the Tavern, Neon in the Lounge and Celestial, Glass in Eldritch and Pearl on Ice blue. Pick any set or cue in the gear menu.
- **Darts:**
  - **The Lounge board's bull and double bull are easy to tell apart:** each glows on its own, with a dark ring between them.
  - **Aim lines** lost the dark edge around them and should move smoothly again.
- **Shuffleboard:** bigger glass beads on a brass rod keep the score, and scored beads glow on the boards that glow.

### 0.10-test8

- **Card games put the room first, like billiards and darts.** In the gear menu, pick the room, then the Table and the Card deck, which both start on "Match the room".
  - **The table is the whole table:** its rail, studs, lettering and top. Pick any room's table, or a plain violet, crimson or royal felt on the room's own table.
  - **The deck is the cards:** their faces, back and chips. Any room's deck can go on any table.
  - **Each game still opens in its own room:** 31 and Hold'em in the Card Room, Spades in the Tavern, Hearts in Celestial. With Plain, the table and deck are the Card Room's.

### 0.10-test7

New looks for the card tables, billiards and darts:

- **Two rooms have new names:** the Fel Den is now **Eldritch**, and Arcane is now **Celestial**. That covers every room, deck, table, board, felt and window style.
- **Card tables:**
  - **Card Room:** a polished cherry border inside the rail, and the felt's lettering laid in gold leaf.
  - **Lounge:** a buttoned plum leather rail, and purple velvet felt with glowing lettering.
  - **Celestial:** a violet lacquer rail with a silver inlay and star studs, on a starfield felt.
  - **Tavern:** a dark striped ebony tabletop in place of the old tavern felt.
- **The Celestial deck:** warm pearl cards with rose and deep violet suits and a gold rim. It has a violet starry back with a gold star, and star chips.
- **Felts tidied up:** the sand, ice, oak and old tavern felts are gone, and each room's own surface comes first in the list.
- **Billiards:** Celestial has a table of its own, with violet rails, gold pockets, a calm starfield cloth and a cue to match. The blue table and its cue are still there as **Ice blue**.
- **Darts:**
  - **New Lounge board:** neon pink and cyan rings glowing on dark plum velvet, with a little glitter.
  - **New Celestial board:** indigo and violet with faint stars, gold and lavender rings and a gold bull. It hangs in a violet lacquer cabinet with gold trim.
  - **Eldritch's board** has glowing cracks around its number ring.
  - **The dark boards light up.** The Lounge, Eldritch and Celestial cabinets are dark inside, with a glow behind the board that stays inside the cabinet. The Lounge breathes, Celestial breathes slowly, and Eldritch simmers, with a flash of lightning now and then.
  - **Aim lines in each board's own color,** with a dark edge so they stand out on anything they cross.
- **Shuffleboard:** Eldritch's far wall and its rails on the map aren't black anymore.

### 0.10-test6

Shuffleboard, new looks:

- **Every table has a look of its own.**
  - **Card Room:** a tournament table, with mahogany rails, brass pinstripes and card-suit inlays, green felt gutters and gold-leaf numbers.
  - **Lounge:** buttoned leather rails and a poured-resin top with neon lines.
  - **Fel Den:** obsidian rails and a slate top, its lines carved in and glowing green.
  - **Arcane:** a dark violet top full of stars, with gutters that drop away into the dark.
- **Two new puck sets:**
  - **Brimstone:** Ember and Soul. It's the Fel Den's own.
  - **Celestial:** Sun and Galaxy. It's Arcane's own.
- **Every puck set has its own side now:** wooden staves, a poker chip's edge, cut glass, marble, mother-of-pearl.
- **The faint line by the pucks is really gone this time.** It came from the edge of each puck's shadow.
- **The bar and buttons sit right at the bottom,** and more of the table shows.

### 0.10-test5

- **The faint line beside the pucks is gone.** Small pucks were picking up the edge of the puck drawn next to them in the art.
- **The bar and buttons sit lower,** clear of the table's near end.
- **The race and round** sit centred in their own strip over the map.

### 0.10-test4

Shuffleboard, a new layout and a new meter:

- **A new layout.** Each player's plate sits up top with their beads along it. The map and the race sit on the right and the log on the left, and the throw runs along the bottom under your puck: Replay, a much wider bar, and a bigger Throw button.
- **A cleaner meter.** The reading sits right on the bar, with no instructions over it.
- **Clutch Mode's swing:**
  - The button walks you through it: Throw, then Power! while the needle climbs, then Release! on the way back.
  - The needle climbs green and comes back blue.
  - As it comes back, colours light up round the mark: pale in the middle for a true throw, then green, yellow and red.
- **Power past 100% sticks** in Clutch Mode, up to 110%. It was cut back to 100%.
- **The needle climbs a little faster.**
- **The aim line** runs under the pucks, from just past yours to the ring, and lies flat on the table.
- **After each throw the aim follows the mouse again**, with no right-click needed.
- **The crown marks who throws first** in the round, and the other plate says Hammer.
- **Shorter puck names:** Light and Dark, Pink and Cyan, Silver and Gold.
- **Pucks that go off the far end** drop out of sight behind it.
- **The lobby's shuffleboard table** shows the scoring end with a few pucks on it.

### 0.10-test3

- **Shuffleboard loads again.** Test2's table never opened; this is test2 as it was meant to be.

### 0.10-test2

Shuffleboard, after the first round of play:

- **Power is measured against your aim.** At 100% the puck stops on the spot you aimed at, on a table that runs true. The bar runs to 110%; to knock a puck off, aim at it, or past it down the table, and give it more than 100%. Only the hardest throws wander now.
- **Clutch Mode's meter** says what 100% is, with a gold tick to click at. The needle climbs a little slower, and the band round the mark is wider and green, with a bright middle that keeps the throw true.
- **The aim is easier to see:** bigger dots with a dark outline, and a bolder ring where it lands at 100%.
- **The light follows the table** instead of a box behind it, with darker wall around.
- **The map is smaller and quieter:** it shows only where pucks can stop, from the foul line to the far end, level with the plates and bead board.
- **Pucks out of play leave the table** once a throw stops: off the end, into a gutter, or short of the foul line.
- **The numbers on the table** are all one size.
- **The crystal pucks' claws** read as claws now, not a stray mark.

### 0.10-test1

**Shuffleboard, a new pub game.**

- **Shuffleboard for two:** four pucks each, taken in turns down a long waxed table. Only the furthest puck scores: a point for each zone your pucks reach past your opponent's best, and 4 for a hanger over the far edge. The player without the hammer throws first, and whoever scores gives it up. Race to 11, 15 or 21.
- **You see the table from your end,** with a map of the far end beside it that shows exactly where every puck lies. Aim on either.
- **Two ways to throw, picked by the host:**
  - **Chill Mode:** click the table to aim, set the power with the bar or the mouse wheel, then Throw. Hold Shift to aim finely, and click the near end of the table to move your puck across.
  - **Clutch Mode:** a swing meter. Click Swing, click again for the power as the needle climbs, and once more as it comes back across the mark. The further off the mark, the further off line, and hard throws punish it more.
- **Every table plays a little differently:** a touch fast or slow, with some drift to one side. Hard throws wander a little in both modes.
- **A table for every room,** and six puck sets, each built its own way: Vintage keg lids in a hoop, Standard enamel with a heart or a spade, Neon, Crystal gems in silver claws, Marble with a star inlay, and Pearl in a scalloped rim. The table matches the room and the pucks match the table, or pick your own in the gear menu.
- **Practice against Jester** at Easy, Normal or Hard. He learns how the table runs as the game goes on, and he has opinions about knock-offs and hangers.
- **A bead scoreboard,** shouts for hangers and knock-offs, the scoring pucks lit up at the end of each round, sounds for the slide and the clack, and Replay.

### 0.9-test7

**Everything in 0.9-test6, with new Chess School badges, a way into the school from the chess help, and fixes from another run through it.**

- **New badges, coloured by rarity:** each part's badge is a coin in a loot-rarity colour, with its piece centred: a grey pawn, a green knight, a blue bishop, a purple rook, and a legendary orange queen when you graduate. Kibitz's king coin is legendary too, with a flare round it.
- **The chess help opens the school:** the ? on a chess table now starts with "New to chess?" and an Open the Chess School button. In the middle of your own game against a person it waits ("It'll be here after your game.") and lights up as soon as the game ends.
- **The daily puzzle doesn't give the answer away:** a wrong move just gets a reason, however many you try. Hint still gives a clue, and a second Hint shows the move.
- **Changing lessons starts clean:** the chat clears and the new lesson's board goes up at once, openings included, instead of the last lesson's pieces staying until Kibitz moved one.

### 0.9-test6

**Everything in 0.9-test5, with harder daily puzzles and the Chess School tuned after a second run through it.**

- **Harder daily puzzles:** a new set of 653, every one a mate in two or three. Mates in one are gone.
  - Each has exactly one first move that works and no quicker mate, and that first move takes finding: a quiet move, a real sacrifice, or a check among several that don't work.
  - Kibitz answers with his toughest defence. In a mate in three, any second move that still mates in time counts, and he answers it himself.
  - The hint says what kind of first move to look for. The Checkmates lessons have new example puzzles too.
- **Kibitz just says what to do:** the "Your turn" lines are gone and the instruction itself is in sky blue. The daily puzzle gives no instructions, and nobody gets nudged for taking their time.
- **Kibitz talks slower,** and says when he's moving on to a new position ("Here's another game, a few moves further along") instead of jumping straight to it.
- **Highlighted, outlined and arrows,** said the same way in every lesson.
- **Openings play out twice:** Kibitz plays the whole line while you watch, then waits for a click on the board before you learn it, and plays it once more at the end. Each opening now opens with its strengths, weaknesses and when to pick it, and ends with where to go from there.
- **A themed promotion picker:** a plate in the board's own style, "Promote your pawn" on top and each piece's name underneath, in place of the black box.
- **Fixes:** Castling early shows both arrows; the four-move mate takes the queen to f3 as well as h5; the Queen's Gambit lesson counts the pawns right; the Part 4 header isn't cut off; and when a move promotes a pawn, Kibitz says what it becomes, including when he shows you the answer.

### 0.9-test5

**Everything in 0.9-test4, with the Chess School reworked after the first run through it.**

- **Kibitz's lessons are rewritten so nothing is left to guess:**
  - Every step ends with a "Your turn" line saying exactly what to do. A wrong move or square is named, and the line comes again. Sit quietly a while and Kibitz checks you're still there, once.
  - When a step is about one piece, Kibitz picks it up for you: its moves show, the arrow points the way and the square it goes to is outlined, so you just click where it goes. In a hunt your piece stays picked up between captures. Steps where finding the move is the point leave the finding to you.
  - Clicking is only spelled out where it's the lesson: naming squares, and picking up a piece yourself once, in the rook lesson.
  - In the school a piece's moves always show, even with "Show where pieces can move" turned off.
  - The pawn lesson now comes before the king lesson, which asks you to dodge pawn attacks.
  - Ranks count up from White's side, with a word on how the board looks when you're Black.
  - The daily puzzle says what to do too.
- **Arrows lie on top of the pieces again, each drawn whole:** they start just past their piece and stop just short of the one they point at, measured for every piece in every set, so a one-square pawn push or king step still gets a real arrow. A knight's L passes over whatever it jumps. No more lines or boxy glow where the parts of an arrow met, and two knight arrows that bent the wrong way are fixed.
- **Neon square marks in each board's own colours:** highlighted squares and outlines are lit lines that glow inward, in colours picked to stand out on that board: gold on Fel Den slate, orange on Frosted glass, sky blue on the rest, with red for attacks. Arrows use the same colours.
- **The black pieces of the dark sets glow softly** (Staunton wood and marble, Café wood, Slim marble), so they stand out on dark squares.
- **The school's panel stays inside its frame,** Kibitz types a touch slower, the chat starts fresh when you switch between the puzzle and the school, and his reply waits until your move has landed.
- **A new testing tool:** /mgg debug school reset starts the school over on your character, and /mgg debug school unlock opens every lesson.

### 0.9-test4

**Everything in 0.9-test3, with Kibitz's Chess School and a daily chess puzzle.**

- **A pawn in the lobby's title bar,** beside the gear, opens a small chess menu: the daily chess puzzle and Kibitz's Chess School, each with where you are (your streak, your lessons done). A dot on the pawn means today's puzzle is still waiting.
- **Kibitz's Chess School,** taught by Grandmaster Kibitz in the chat, in the normal chess room and board.
  - 39 lessons in four parts, then graduation: How to play (13), Playing well (7), Openings (9) and Checkmates (10).
  - Every lesson opens with what it's for, when it's useful and when it isn't. You make the moves; a wrong one gets a reason, and after two misses Kibitz shows the right move.
  - The school's panel sits where the captured-piece trays go: the part's lessons with checks, the task, the step, Hint and Restart. Done lessons can be replayed, and lessons open in order.
  - The moves panel keeps the notation going while Kibitz says each move in words, and Reading the moves explains it.
  - Pawn Wars, mate drills against Kibitz, and a graduation game with coaching.
- **Teaching marks on the board,** in one colour key for every lesson: gold for the move, red for an attack or a target, blue for a defence.
  - Slim arrows with a soft glow start and end a little inside their squares and never touch a piece. A knight's arrow bends in an L.
  - Target squares get an outline under the piece.
- **Medals on the plaques:** Kibitz's gold king, and your badge, which moves up a piece with each part (pawn, knight, bishop, rook) and becomes a queen when you graduate.
- **The daily chess puzzle:** a mate in one or two that the whole guild shares, from 365 that don't repeat within a year, with a streak, hints, and "Hit me again" for more. Every puzzle comes from games our own engine played, each with exactly one move that works.
- **New players' chess matches the room:** the Pieces option starts on "Match the room", so Arcane opens with Staunton marble. A set you picked stays.
- **Fixed: a long result ran off the moves panel.** The score and the reason now take a line each.
- **Show game is in the Mali purple** in the table window.

### 0.9-test3

**Everything in 0.9-test2, with the Café set brought down to size.**

- **The Café set stands at 88%:** it's meant to be short and chunky, but it had grown as tall as Staunton and wider than any other set. Now its foot is about Staunton's size and every piece stands shorter.

### 0.9-test2

**Everything in 0.9-test1, with the Fantasy set remade as painted miniatures.**

- **Every Fantasy piece is sculpted and lit like the other sets,** painted like a tabletop miniature: a dark wash in the creases and light on the edges.
- **The magic glows and lights the figure around it:** the battle mage's orb and crown of flame, the sorceress's green fire, the chieftain's storm staff and eyes, the priest's holy light, the bone priest's smouldering skull, the king's hammer rune, the tower's lit window and the palisade's torch.
- **New pieces:** a stone tower with a door and banner, a palisade of stakes with a skull and torch, an armoured king in a red cape, a horned chieftain in furs, and pawns with spear and shield or an axe.
- **A smaller chess foot,** the same under every Fantasy piece. The horse and wolf keep their look and stand on it.
- **Clear heights:** the kings stand tallest, and the pawns are about 70% of a king, as in the other sets.

### 0.9-test1

**Chess, remade.**

- **Every piece set is rendered in 3D:** real turned pieces, lit and shaded, with grain that runs through the wood, veined stone, polished metal and cut glass.
- **Each set has its own materials:** boxwood and ebony, Carrara and black marble, caramel and rosewood, alabaster and lapis, brass and pewter, frost and fel.
- **New shapes:** the knights are sculpted and turned toward you, the slim king wears a big cross, and every rook has a proper castle top.
- **Every board is remade,** each with its own frame and studs:
  - Tavern: maple and walnut in a burl frame.
  - Card Room: tooled leather.
  - Lounge: veined marble.
  - Fel Den: split slate.
  - Arcane: a starfield.
  - Frosted glass.
- **A moves panel for each board** in place of the notebook: a chalk slate, a leather scorecard, an ivory card, a stone tablet, a star chart and a frosted pane, each written in its own ink.
- **Every piece stands inside its square,** the Fantasy set included.
- **Dark pieces show up on dark squares:** the black marble and lapis catch a rim of light along their edges.

### 0.8.1-test1

**Everything in 0.8.1 above, with the plaque's glow fixed.**

- **Fixed: the glow behind the result plaque was a lopsided box.** It sat about 30 pixels out at the sides but tight to the top and bottom, with the table showing between. It now sits on the plaque's edge all the way round, corners included, for a win and for a loss.

### 0.8-test11b

**The Jesters react instead of repeating the table's announcements, talk in their own colours, and the testing tools are tidied away.** Plays with 0.8-test11 at the table.

- **Jester chatter reacts to big moments instead of announcing them.** The table already says who won the rack or busted, so a Jester answers in character: "Hmph. I was just warming up, Mali." instead of "Mali takes the rack!" Every game's moment lines are rewritten this way, and so are the few end-of-game lines that named the winner.
- **Each Jester's name is in their own colour,** the same as their nameplate: Jester green, Jinx pink, Jangles blue, Juggles orange and Jollo gold. In the grey lines about what a Jester is up to, the name is coloured too.
- **A shorter testing-tools list.** `/mgg debug` lists the everyday tools in eight lines (guild, chatfill, conjure, fresh, sounds, fonts and net). `/mgg debug net` lists the connection tools, and `/mgg debug conjure ?` lists conjure's options. The regular `/mgg` help no longer mentions them.

### 0.8-test11

**New card art for every deck, new card backs, dark decks you can read, bigger cards on the table, broken suits in your own nameplate, Jester chatter at practice tables, and a lobby chat that keeps the height you give it.** Plays with 0.8-test10 at the table.

- **New card faces for every deck.** Each suit is now one smooth outline with a softer bevel, and the diamond has sharp points with slightly curved sides. The picture cards are new: the king's crown has an orb and cross, the queen wears a velvet crown with pearls, and the jack's helmet has a brooch. Each one carries a jewel in the shape of its own suit. The frame around the pictures is gone, so the art is bigger, and it stays clear of the corner marks.
- **New backs for every deck:**
  - Card Room: red harlequin diamonds with the jester's cap and bells.
  - Lounge: a neon art-deco frame, with a crescent moon around the shard.
  - Tavern: oak planks in a stitched leather border, with iron corners and a stein burned into the wood.
  - Fel Den: cracked stone with glowing veins, a ring of runes and an ember flame.
  - Arcane: a starry sky, with an arcane circle and a four-point star.

  The backs are fully solid now; before, the table showed through their criss-cross lines.
- **Dark decks you can read.** Lounge and Fel Den cards have a charcoal face, a rim and a fine inner frame in the room's colour, and pips that glow in their own suit's colour. Lounge has pink hearts and diamonds, sky-blue spades and clubs, and purple picture cards. Fel Den has orange-red and violet suits, with calm fel-green picture cards.
- **Arcane has some magic:** a light blue face, a blue rim and frame, a soft blue shimmer on the pips, and magenta-violet and indigo suits.
- **Bigger cards on the table:** the Spades and Hearts trick, the 31 deck and pile, and the Hold'em board.
- **Card tables have an edge:** a dark outline and a soft shadow around the rail, so the glow reads as light from under the table.
- **Broken hearts and spades show in your own nameplate,** as a cracked heart or spade where the other nameplates show their card count. Hover it for a reminder. The "HEARTS BROKEN!" call stays, and the line above the table is gone.
- **Jester chatter at practice tables.** The Jesters remark on big moments, grumble when they lose, cheer you on, nudge you on a long think, and now and then you'll see what one of them is up to. Each has their own way of talking:
  - Jester: the smug ringleader.
  - Jinx: superstitious and dramatic.
  - Jangles: cheerful, and cheers for everyone.
  - Juggles: a show-off and a sore loser.
  - Jollo: laid-back, and always snacking.

  Only you see it. It's a line now and then with pauses between, and no line comes round again until the rest of its set has. Untick "Jester chatter at practice" in a game's gear menu to quiet them.
- **Lobby chat keeps the height you give it.** Drag the line above it to any height. Resizing the window only changes how many tables fit, and the rows of tables spread evenly in the space. The "more" pill has its own strip under the tables, with or without a guild.
- **Chat logs show whole lines,** so the top line is never cut in half.
- **The practice-table notice is gone** from the table chat.
- **Billiards fouls name the ball:** "Foul: hit the 8 first", or in 9-ball, "Foul: hit the 5 first (the 2 was lowest)". On an open 8-ball table any ball but the 8 may be hit first.
- **The Fantasy pawns are smaller,** 85% as tall, so they read as pawns.
- **`/mgg debug fresh`** puts things back to what a new player sees, after a /reload: game options, the lobby room and view, window sizes and places, the welcome tips, and the pulsing ? on each game you've opened.
- **The pretend guild is called Mali Collegium.** Its screen-only note goes to your main chat instead of the lobby log, and `/mgg debug chatfill` lines read like real chat.

### 0.8-test10

**Game buttons in the title bar with a bigger chat, a check before you resign, softer table lighting, a new Fantasy chess set, each game opening in its own room, a welcome for new players, and a pretend guild for trying lobby chat.** Plays with 0.8-test9 at the table.

- **Game buttons sit in the title bar,** left of the ? and the gear: Resign, Offer draw, Rematch and the rest, in their game colours. The chat below takes their old space and shows about five lines instead of two. A long window title stops short of the buttons.
- **Resign asks first.** The first click turns it into "Really resign?" (or "Really leave?") for three seconds. Click again to go through; otherwise it goes back to Resign.
- **Softer light under the card tables:** the glow under Hold'em, Spades, Hearts and 31 is turned down.
- **Billiards and chess light sits between test8 and test9:** the glow stays closer to the table and is a little dimmer, so the room's edges go dark again.
- **A new Fantasy chess set.** The humans are a holy knight-king, a battle mage queen, a priest and footsoldier pawns, with the stone tower and the charger. The orcs are a shaman chieftain, a sorceress queen, a bone priest and labourer pawns, with the wooden tower and the wolf. The wolf now wears an iron collar spiked up and down, and his eye is a tapered red slash with a hot core. Every piece stands on a short chess foot with a trim band, lit warm from the front with a cool rim.
- **Each game opens in its own room** until you choose otherwise:
  - the lobby in the Lounge
  - chess in Arcane, with the Fantasy set
  - 31 and Hold'em in the Card Room
  - Spades in the Tavern, Hearts in Arcane
  - darts in the Fel Den
  - billiards in the Card Room, with Vintage balls

  Everything else follows the room or deck. Choices you've already made stay as they are.
- **A welcome for new players.** The first time the lobby opens each session, a short window points to the gear, the ?, the + seats and New table, and the minimap button and /mgg. It also explains lobby and table chat, and says that chat is still logged by Blizzard and falls under its Code of Conduct. Tick "Don't show this again" to stop it; `/mgg welcome` brings it back.
- **`/mgg debug guild`** makes a pretend guild on your screen only, so you can try lobby chat without one. Nothing you type is sent, and a made-up guildmate answers a few seconds later; close the lobby to see the main-chat line and minimap glow. `/mgg debug conjure` brings made-up guildmates and their chat along, and `/mgg debug chatfill` fills lobby chat when you're not at a table.

### 0.8-test9

**Light from under every table, a last-move highlight that suits each chess board, one name for each room everywhere, private table chat, and a fix for blank button text.** Plays with 0.8-test8 at the table.

- **Card tables are lit from beneath.** Hold'em, Spades, Hearts and 31 now have a glow in the room's colour spreading out around the table, in place of the wall lamps. It breathes in the Fel Den and the Lounge and holds steady elsewhere.
- **Billiards and chess glow further out,** so the light spreads across the floor around the table instead of outlining it.
- **The chess last-move highlight suits each board:** a soft glow inside the square with a thin edge, strongest where the piece landed. It's green on Fel Den slate, pink on Lounge marble, orange on Tavern inlay, red on Card Room leather and blue on Arcane starlight.
- **One name for each room, in every list:** Card Room, Lounge, Tavern, Fel Den and Arcane. Card decks, billiards tables and cues, dartboards, chess boards and table felts all use them, and each room's own option comes first, in room order. The Classic deck is now Card Room, the Mali deck is Lounge, and the Fel deck is Fel Den.
- **Table chat goes only to the people at the table,** by whisper: everyone seated, watching or hosting. Other guildmates' clients no longer receive it at all. Lobby chat still goes to the guild.
- **Practice tables have a working chat** that only you can see; nothing is sent. `/mgg debug chatfill` now works without a guild.
- **Text that went blank until a /reload** (like the List button) should stay drawn: button labels, name plates and other text in the addon's own font now get the same first-open fix as the rest.
- **`/mgg debug fonts`** lists any text that isn't drawing. If something goes blank, run it before you /reload.

### 0.8-test8

**New lighting for billiards and chess, rooms whose lights move their own way, log lines that wrap instead of being cut, a lobby that resizes without jumping, and pointers to tables out of view.** Plays with 0.8-test7 at the table.

- **Billiards has a lamp over the table:** three soft pools of light down the felt, like a pool-table lamp with three shades, and a glow in the room's colour from under the table. The room's wall lamps and haze are out, since they only lit the floor under it.
- **Chess has a lamp over the board** and a glow from under its frame, which fades out before the chat below instead of stopping in a hard line.
- **Each room's lights move their own way.** In the Fel den and the Lounge everything breathes slowly: lamps, the light on the table and the glow under it. The Tavern's lanterns flicker like candles, but the light over and under the table holds steady. The Card room is steady, and the Arcane sky holds still.
- **Log lines are never cut off.** A line too long for the log carries on, indented, on the next line, with names keeping their colours. The billiards log is wider too, and "sank the other player's ball" is now "sank their ball: turn over". This covers the logs in Billiards, Hold'em, Spades, Hearts and 31.
- **Resizing the lobby no longer jumps.** The grip now sizes the window itself: the top left corner stays put and the size follows the mouse from where you pressed. This applies to every window with a grip.
- **Pointers show tables out of view.** When the lobby has more tables than fit, a pill in the room's colour says how many are below ("3 more"), and once you've scrolled, how many are above. Click it to scroll a row; the chevron bobs gently. The players column gets a chevron of its own.
- **Friends play:** if the friends list gives only a first name, a friend is still recognised by their full name, and takes it once they've said hello.

### 0.8-test7

**A graphical New table window, and darts spots you click to step up.** Plays with 0.8-test6 at the table.

- **The New table window is graphical:** the same room as your lobby, with the game and its type on one pane of glass, and the table's options or its house rules on another. Table and House rules are purple-or-dark tabs, and Create and Cancel sit below the glass.
- **House rules have room for their descriptions.** Each rule takes exactly the space its description needs, and the window grows to fit, so long ones like the pub rules no longer run into the buttons.
- **A free spot at a darts board is just mint footprints,** a little bigger, with no ring and no Join game button. Click the footprints to step up to the board. They brighten under the mouse.

### 0.8-test6

**Game-style buttons everywhere, a graphical Invite panel, and roomier lobby tables.** Plays with 0.8-test5 at the table.

- **Buttons look like the games' buttons now,** filled and shaded, with colours that say what they do:
  - green to go: Start, Rematch, Sit, New table, Create, Accept, Join game
  - Mali purple to invite or open: Invite, Suggest invite, Open, and the selected Room or List
  - red to leave: Close table, Leave seat, Stop watching, Close and Leave on your list row, Decline
  - dark for the rest
  A button that can't be pressed yet, like Start while you wait for players, turns grey.
- **The Invite panel is graphical:** the same room as your lobby, the people online and the name box on glass, and purple Invite buttons that turn grey and say "Invited" once used.
- **Seats keep clear of their tables in the lobby.** The card tables are drawn a touch smaller with their seats further out, the billiards seats moved out from the rails, and each row of tables has a little more room, so seats don't crowd the captions.
- **A free spot at a darts board shows mint footprints with the open seats' glow,** brighter under the mouse. (Replaced in test7.)
- The table window is now at least 480 wide, so all its buttons fit even when they're all showing.

### 0.8-test5

**A new crown, smaller open seats, roomier player rows, and two 8-ball house rules.** Plays with 0.8-test4 at the table, except Billiards, which needs test5 at the table.

- **A new crown,** worn by the player's token: its band curves with the ring and sits on its top-left, tipped back. The outer points curl like a jester's cap, with pearl bells, and there's an amethyst in the band. It marks the dealer, the button and the breaker in every game, and the host in the table window, where the host's name now sits beside it.
- **Open seats are smaller,** with a tighter glow, so they sit alongside the players' tokens instead of towering over them. This is in the lobby, the list and the table window.
- **The player rows have the status under the name,** with a bigger token. A name can use the whole width, so the longest two-part names fit. The Players panel is a little wider, and the Invite panel matches.
- **New 8-ball house rules:**
  - "Sinking an opponent's ball ends your turn": if one of theirs drops, your turn ends, even if yours went down too. It isn't a foul.
  - "British pub rules (two shots)": sinking their ball is a foul, and every foul gives the other player two shots instead of ball in hand. The cue ball stays where it stopped, or goes behind the line after a scratch. Pub rules cover the other rule, so it shows ticked and greyed out.
  - Neither applies on an open table, and Jester plays by both.

### 0.8-test4

**A graphical table window, invites that live at the table, and mint open seats.** Plays with 0.8-test1 to test3 at the table, except 31, which needs test4 at the table.

- **The table window is now a room,** the same one as your lobby. Your table is drawn large in the middle, with a token and a name for every seat and a crown on the host's. A header says what the table is and where things stand. Start, Invite and Leave sit on glass, with the table chat below.
- **Inviting moves to the table window.** Invite (or clicking an open seat) opens a panel beside the window, with your guildmates and friends who are online and not seated, plus a box for anyone else by name. The Players list in the lobby just lists people now.
- **New table option: "Only I invite (guests can suggest)".** With it on, a guest's Invite becomes Suggest invite. The host sees "Bo suggests inviting Vera" with Invite and Dismiss, and nothing reaches Vera unless the host invites.
- **Open seats are mint,** with a soft glow and a dark edge, so they stand out on every room and felt. It's the same everywhere: the lobby, the list and the table window. They glow brighter under the mouse.
- **Friends are your WoW friends list,** nothing else. The addon's own list and its "Add friend" box are gone. "Offline friends" lists the friends the addon has seen with it before, and remembers them between sessions.
- **31: Jester only fills empty seats if you tick "Fill empty seats with Jester"** on the New table panel. Otherwise empty seats sit out, so two people can play just the two of them.
- **Watching a table and want in?** Click an open seat in the table window to sit.

### 0.8-test3

**The lobby, tidied from Mali's first look in game.** Plays with 0.8-test1 and test2 at the table.

- **Even light in the lobby.** The room's lamps and haze stayed where they were while the window grew, so they pooled in odd places. The lobby floor now has one soft, even light, redrawn to fit whenever the window is resized. The game windows keep their lamps.
- **Players outside your guild show their class colour.** Colours only came from the guild roster, so friends were grey. Each player's hello now carries their class. Players still on test2 stay grey until they update.
- **Open seats are easier to see:** a dark token with a bright ring and plus, lit in your accent colour under the mouse. This is in the room, the list, and at the table.
- **Darts in the lobby is just the dartboard,** with no cabinet or wall.
- **No more friend dot.** Friends and guildmates are already grouped in the Players list.
- **List view:** each game's icon sits on its own colour (Hold'em green, Spades indigo, Hearts red, 31 amber, Billiards teal, Chess brown, Darts orange), and rows are a little taller, so two 6-seat tables no longer overlap.

### 0.8-test2

**Conjure a lobby full of company, for testing.** Plays with 0.8-test1 at the table.

- **New: `/mgg debug conjure`** fills the lobby with made-up tables, players and lobby chat, so you can see how it looks without anyone online. It's all on your screen only: nothing is sent, nobody else sees it, and a /reload clears it.
  - `conjure` on its own: one table of every game in mixed states, a few guildmates and friends, and an offline friend.
  - `conjure <game> [open|full|playing|private]`: one table. The games are holdem, spades, hearts, 31, billiards (add 9 for the 9-ball rack), chess and darts. Repeat it to stack up tables and test scrolling.
  - `conjure players [n]`, `conjure invite [game]` (an invite from a made-up friend), and `conjure clear`.
  - Seats, Join game, watching and accepting a made-up invite just say it's for looking only. Without a guild, everyone made up is a friend.
- **Table captions in the lobby keep their words inside the dark pill,** and a name too long to fit is cut off instead of spilling out.

### 0.8-test1

**Friend play and a lobby you can see.** Plays only with 0.8-test1: the message format changed, so 0.7 players don't see 0.8 tables and the other way round.

- **Play with friends, guild or no guild.**
  - Your friends are your WoW friends plus any names you add in the lobby. You see each other's open tables and can sit or watch.
  - No guild needed: two friends with no guild at all can find each other and play.
  - Anyone seated can invite anyone by name, so a friend of a friend can join a table where they only know one player.
  - Players from different guilds can share a table. Lobby chat stays guild-only, and it's hidden if you're not in a guild.
  - Invites from people outside your guild and friends still show up. A new option in the lobby gear turns them off.
  - A friend who logs off leaves your table after about half a minute.
- **The lobby is a room now.**
  - Each table stands on the floor and looks like its game, in the style you picked for that game: a card table with the game's icon and name on the felt, the billiards table with its rack (a triangle for 8-ball, a diamond for 9-ball), the chess board, and the darts board on the wall with a spot on the floor for each player.
  - Seats are player tokens. Click a "+" to sit, or "Join game" under a darts board. Click a table to watch it, or to open your own.
  - Your table has a gold edge and comes first. A small blue dot marks your friends.
  - Players are grouped as Guild, Friends and Offline friends. "Add friend or invite by name" opens a box to add or remove a friend, or invite someone to your table.
  - The chat, the players and the buttons sit on dark glass over the room, like the game windows. A Room/List switch keeps the old list for anyone who prefers it.
  - Pick the lobby's room in the gear (the Tavern to start).
- **Fixed: someone who logged in just now could look like a stranger** until the guild roster caught up, so their watch request or a whispered chat line got dropped.
- **Fixed: Hold'em could ask for your hole cards too early** after a new hand began.

### 0.7-test6

**Billiards: honest bank shots, more voices, your own cue. Every table: hello, bye and a yawn.** Plays with 0.7-test2 to test5 at the table.

- **Fixed: "Bank shot!" for shots that weren't banks.** A ball clipping the pocket's jaw, touching the rail right at the pocket, or rolling down the rail into it got called a bank. Now a bank has to go off one or two rails and across to a pocket that isn't on those rails. Kick shots no longer count a jaw either.
- **More voices at billiards:**
  - a charge on a hard break
  - a nod or a no for the 9-ball push-out choice
  - a good shot gets either the shooter's cheer or "Congratulations" from the other player, taking turns
  - a scratch now and then gets a laugh from the other player, alongside the shooter's sigh
  - the match winner says thanks
  - losing the match on the 8 gets a cry
  - every other break and run gets a train
- **Hello and bye at every game's table:** a player says hello when they sit down and bye when they leave, in their own character's voice. Jester greets you at a new practice table. A /reload or reconnect isn't greeted.
- **Yawns on guild tables:** when a turn's clock gets to 10 seconds left, the next player yawns. Once a turn, and once a minute at a table at most. Never on Jester's turns or at practice tables.
- **Pick your cue:** a new Cue option (Match the table, or any of the five cues). It only changes your screen.
- **"Show next ball" is now "Highlight targets",** since in 8-ball it lights up your whole group.

### 0.7-test5

**Billiards: smoother shots, a paced Jester, new tables, cues and ball sets, big shot callouts.** Plays with 0.7-test2 to test4 at the table.

- **Smoother shots against Jester.** He no longer thinks while a shot is rolling, and when he does think it's in small pieces, so frames stay even.
- **Jester takes a breath.** He waits about two seconds after the balls stop (half a second more with ball in hand), so you can see what he just did. In the last moment his cue swings onto his line and draws back before he shoots.
- **New tables:** rails, cushions, pockets and sights redrawn at a much higher resolution, with a soft light over the cloth and a shadow under the table. The fel table's glow now runs right into the pockets.
- **New cues, one for each table**, with a shadow on the cloth.
- **Ball sets:** Standard, Glass, Pearl, Vintage and Neon. Only the material changes; every ball keeps its colour, and Neon keeps the 7 maroon apart from the 3 red. The set is your own choice and doesn't change anyone else's table.
- **Options read like darts now:** pick the Room first; the Table matches it unless you choose another.
- **Big callouts:** the shot's main news (a rack won, a shout or a foul) shows large over the middle of the table, under the player's name in their colour. Solids/Stripes still shows by the player's plate.

### 0.7-test4

**Billiards: call after you shoot, fine aim, shouts and replays.** Plays with 0.7-test2 and test3 at the table.

- **Call your pocket after letting go.** When a shot needs a call and you haven't made one, letting go holds the shot: aim, power and spin lock, the cue stays drawn back, and every pocket glows. Click a pocket and the shot goes. Right-click or Esc backs out to re-aim. Calling first still works the same, and right-click now takes a call back.
- **Fine aim:** hold Shift and the cue turns a tenth as far as the mouse. Let go and the aim stays where it is.
- **Shouts for good shots:** "Bank shot!", "Combo!" and "Kick shot!" when they keep the table, and "Break and run!" (or "On the break!") when you take the whole rack from your break.
- **Replay:** plays the last shot again from where it started, then puts the table back. It's next to the log whenever there's a shot to replay.
- **Smoother start to each shot:** the animation's clock starts on the first frame drawn, so nothing at the start of a shot is skipped.

### 0.7-test3

**Billiards polish, a cleaner New table list, and a tidy-up.** Plays with 0.7-test2 at the table.

- **Guide lines moved to the Table tab** when you set up a billiards table. It's how the table plays, not a house rule.
- **The 8-Ball/9-Ball picker is called Type,** so it no longer reads "Game" twice.
- **Spin resets to center after every shot,** so leftover draw can't sneak into your next one.
- **Spin is told in tips from center,** the way players say it: "Draw 1½ tips", "Right ¾ tip". The edge of the dial is 2 tips. The shot still uses exactly where you put the dot.
- **The New table list is tidier:** Card games, Board games and Pub games, each game with its icon, and the chosen game's icon on the button. The favorite stars are gone.
- **Fixed: dropdown lists showed parts of the window through them.** A window brought to the front pulled its open list under its own buttons. Lists now always draw on top, in every window.
- **Under the hood:** removed a few bits of code and one icon nothing used any more.

### 0.7-test2

**Billiards, from Mali's first games.** Billiards needs 0.7-test2 at the table. A test1 player can't join a test2 table.

- **Real pockets:** round, dark holes cut through the rail, with the trim on the rim. Before, the rail and cloth covered most of each hole.
- **Shooting hint:** the power box says "Hold and pull back to shoot" until your first shot.
- **Nothing gives the shot away early.** The win and loss sounds, the result, Rematch, the floating text and the players' voices all wait for the balls to stop. The scratch sigh plays the moment the cue ball drops. The usual move click no longer plays over the cue strike.
- **Bigger balls on the plates:** in 8-ball the nameplate is taller, with "Solids" or "Stripes" in words and your seven balls in a row underneath. When you've cleared them, the 8 joins the row with a gold ring. The 9-ball row at the top is the same size.
- **Scoring lights up:** a ball's slot flashes gold as it drops, then shows an empty ring. Balls still on the table stay bright. In 9-ball the lowest ball wears a gold ring.
- **New table rule, Guide lines:** Full, as before, or Aim only, which shows the line to the first ball and the ghost ball but not where anything goes after contact. The host picks it, so both players play by the same lines.
- **Calling a pocket is your choice now:** when the 8 (or, with "call every shot", any ball) needs a call, click the pocket. It gets a gold ring, and pointing at a pocket doesn't move your aim. No pocket lights up on its own anymore, and the shot won't go until you've called.

### 0.7-test1

**Billiards: 8-ball and 9-ball.** First playable build, for testing. Billiards needs 0.7-test1 at the table; everything else still plays with 0.6.

- **New: Billiards,** 1v1, 8-ball or 9-ball, a race to 1, 3 or 5 racks.
  - Move the mouse to aim: dots run to a ghost ball where the cue ball meets the first ball, a gold line shows where that ball goes, and a faint one shows where the cue ball glances off. In 8-ball, the pocket the 8 is heading for lights up.
  - Hold the left button and pull back to set the power, then let go to shoot. Right-click cancels.
  - Spin dial in the corner: click for top, draw or side, right-click to center it.
  - Ball in hand: click where the cue ball goes. On the break, and after a scratch with the behind-the-line rule, only behind the head string.
  - **Show next ball** gives the balls you may hit a short glow: the lowest in 9-ball, your group (or the 8) in 8-ball.
  - House rules the host can turn on: behind the line after a scratch, call every shot (8-ball), three fouls (9-ball, on by default) and push-out (9-ball).
  - Five tables to match the card decks: Classic, Mali, Tavern, Fel and Arcane, in the deck's room.
  - Sounds for the cue, ball on ball, cushions and pockets, louder for harder hits.
  - Jester plays at Easy, Normal and Hard, and waits for your shot to stop rolling before he takes his.
  - Every shot is worked out the same way, to the bit, for every player, so all players see the same table. The log and the plates wait for the balls to stop before they say what happened.

### 0.6-test4

- **The log moves to the top left** in Spades, Hearts and 31, the way Hold'em does it: four lines straight on the room, no panel, the older lines fading. In a wide window it goes to the room's corner, with the score below it.
- **Room between your 31 cards and your nameplate.** Your three cards are a little smaller and sit lower, so they no longer touch your plate, even when they rise as you hover over them.

### 0.6-test3

- **Side nameplates sit level at the table,** left and right at its widest point, in Spades, Hearts and 31. The table is a little narrower to make room. Before, the left plate sat high and the right one low, and in a smaller window they drifted away from the table.
- **31's showdown hands sit side by side** under each player's nameplate, every card in full view. Before, the cards overlapped, and the overlaps drew in a jumble with dark stripes.

### 0.6-test2

- **The crown marks the dealer** in Spades, Hearts and 31, as it already did in Hold'em. The gold "D" badge is gone. When a game ends the crown goes too, and the winner is still called out with words, a float and a cheer.

### 0.6-test1

- **New: Hearts,** for four, to 100. Pass three cards left, right, across, then hold. The 2 of clubs leads, hearts break with a flash, the queen of spades is 13, and shooting the moon gives everyone else 26. House rules: points on the first trick, the jack of diamonds at -10, the moon as -26 for you, and a game to 50.
- **New: 31,** for two to four. Take from the deck or the pile and throw one back, or knock. Your chips are your lives: the lowest hand pays one into the pot (the knocker pays two), 31 makes everyone else pay, and the last player with chips takes the pot. Play chips only. House rules: 4 chips each, no free ride, three of a kind as 30½.
- **Both are fair at guild tables like Spades.** Your cards come to you alone. A pass travels hidden and only its new owner gets it. A card drawn from the deck goes only to whoever drew it. Every hand and the deck's order are checked when the hand ends. Jester fills empty seats, takes over for anyone who leaves, and plays your turn if you're away for a minute.
- **Fixed: a table that could stall.** If one player's move got lost on its way to the host and they moved again before it was resent, the lost move was never sent again. Every move now keeps being resent until everyone has it. A player whose move still can't get through keeps asking the host for the game until it comes. Spades in 0.5 could stall this way.
- **Fixed: a lost winning move.** If a guest's game-winning move got lost, the host never saw the game end. It's now resent like any other move.

### 0.5-test12

- **Fixed: Resign in Spades.** At practice it now ends the game, won by the best of the other players. At a guild table the button says Leave: you leave the table and Jester plays your seat so the others can finish. Before, your seat quietly passed to Jester and the game played itself while you sat there.
- **Fixed: a "your turn" ping that wasn't yours.** With the game window closed, the host heard it every time a Jester seat moved, and in Hold'em every time the board was dealt. It now only plays when you have to act.
- **Fixed: the turn clock at a Blind 0 table** looks at a walked-away player's cards and bids as soon as they arrive, instead of waiting another full minute.
- **Lighter:** the card games' background clock sleeps unless you're at a guild table, and Spades reuses its rules instead of rebuilding them on every check.

### 0.5-test11

- **A smaller bid.** On your turn to bid, a small box pops up over your nameplate: "How many tricks?" with 0 to 13 in two rows. Jester's pick for your hand is in green, and 0 is in purple. It's gone as soon as you pick. At a Blind nil table it has a Blind 0 button until you look at your cards.
- **The score moves to the corner.** In a wide window it sits in the room's lower left corner, just above the chat. When the window is too narrow for that, it stays beside your hand.

### 0.5-test10

- **A bigger Spades table.** The table is about a fifth bigger, and your cards are too. The side players sit where the table narrows, Jester up on the left and Jangles down on the right, so no nameplate touches the rail. Your nameplate sits centered above your hand.
- **Nameplates say just what you need:** tricks taken against the bid ("2 / 4"), green once the bid is made and orange past it. A 0 bid shows "1 / 0" in red once it's broken. The other players' plates show one card with how many they still hold.
- **The score sits lower left,** like the pot at Hold'em, with this hand's tricks, the score and the bags. Teams shows Us and Them.
- **Bidding is clearer:** a Bid panel on the table with 0 to 13 and a line saying what 0 means. "Nil" is now simply 0.
- **Blind 0** (the Blind nil house rule): your cards arrive face down. Click them to see them, or bid Blind 0 before you do. Without that house rule nothing changes.
- **Spades broken** gets a moment: a flash across the felt, the words rising from the table, a chime, and a shout from whoever broke them.
- **More voices:** a 0 bid that gets broken sighs, and Jester's seats at a guild table speak too.
- **Single and Teams** replace "For yourself" and "Partners". The New table window names each game's choice: Play as for Spades, Game for darts, Style for Hold'em.
- **The chat panel is a little shorter** in every game.

### 0.5-test9

- **Spades, for four.** Play For yourself or as Partners, sitting across from each other. Bid your tricks, follow suit, and don't lead a spade until they're broken. Making your bid is worth 10 a trick, nil is worth 100, and ten bags cost 100. The first side to 500 wins.
- **House rules** have their own tab when you start a Spades table, each with a line saying what it does: jokers high, deuce high, blind nil, a minimum bid, and a game to 300 or 1,000. They're all off unless the host turns them on.
- **Jester keeps the table full.** He sits in any empty seat at a guild table, takes over for a player who leaves, and plays your turn if you're away for a minute. At practice, three Jesters join you.
- **Your cards are yours alone.** They come to you in a private whisper. When a hand ends, every hand is shown and checked against the deal and the cards played, so a card someone didn't hold, or a suit they didn't follow, is caught and their side scores the hand as missed. With blind nil on, your cards stay face down until your turn to bid.
- **The chat keeps its place at a practice table,** greyed out with a note that it opens when guildmates join, so nothing moves when someone sits down.
- **The rooms' dark edges stay the same width** when you make a window bigger.
- **Darts starts on Cricket.**
- **Arcane is one name now.** The night terrace room and Hold'em's Frost deck are both called Arcane. The Arcane room hangs the Arcane dartboard, and chess gets a violet Arcane starlight board for it. The old Frost dartboard is now Ice blue.
- **Every game starts in the Tavern,** Hold'em included, with the Tavern deck. Anyone who already picked a deck or a room keeps it.

### 0.5-test8

- **Hold'em fills the window too,** like darts and chess: the room reaches every edge and the chat sits on the see-through panel.
- **The window holds its size** when the chat folds away at a practice table or comes back (including with `/mgg debug chatfill`). The board takes up or gives back the space instead.
- **A tidier gear menu.** Chess shows only the settings for the look you're using (Room, Board and Pieces for Modern; Piece style, Board colors and Move notation for Classic), and it changes as soon as you switch. The options come in groups, with the sound ones together at the bottom, and the rows sit a little closer.
- **The scoresheet's middle line is gone;** the two columns read fine on their own.

### 0.5-test7

- **Modern chess, now the default look.** The board sits in a frame in one of the five rooms, with the whole window as the room like darts. On the left are name plaques with a glowing marker for whose turn it is, and felt trays with the pieces each player has taken. On the right is a scoresheet with the moves handwritten. Pieces slide to their square, a captured piece fades away, "Check!" and "Checkmate!" are called out, and the winner gets a word in.
- **Real-looking pieces:** turned on a lathe and lit, in seven sets. Staunton in wood or marble, Café in wood, Slim in marble or in brass and pewter, Crystal, and Fantasy, with humans against orcs as busts on chess bodies.
- **Material boards:** wood inlay, marble, fel slate, card room leather and frosted glass. Each room picks its own board and set unless you choose.
- **Classic is still there,** the flat board with its move list, under Look in the gear menu. It switches in place.
- **`/mgg debug chatfill`** fills the chat of the table you're at with lines from its players, in your own window only. It shows the chat even at a practice table, until you leave, so you can check how the chat looks without a guild.

### 0.5-test6

- **The darts room fills the whole window.** The wall carries on to every edge, so a wide window shows more of the room instead of dark bands, while the lamps stay put over the cabinet. The wall is the room's own, drawn at the board's scale, so its boards and stones line up with the cabinet.
- **The chat sits on a see-through panel** under the cabinet, over the room, with the status line ("Your turn", "Jester is thinking...") at its top and the buttons at its bottom. The separate footer row is gone, which gives the board a little more height than before. At a practice table the panel keeps just the status and the buttons.
- **Resizing is guarded as before:** the window can't grow past the screen, it can shrink at least as far as it used to, the resize grip stays on top, and the wall never catches the mouse, so you can drag the window by any bare stretch of wall.
- Hold'em and chess are unchanged.

### 0.5-test5

- **A bigger board again.** The nameplates are gone (the chalkboard already showed every name and score), so the cabinet fills the whole picture: it's 560 tall instead of 460, and the dartboard is about 500 across instead of 404. The darts, the aim ring and the sliders grow with it.
- **The chalkboard shows whose turn it is.** Names are chalked in each player's class color (Jester has his own), with a little chalk arrow over whoever is throwing and the others a shade dimmer. The dash under each name is that player's dart color.
- **A new DART line** on the right door, "2 of 3", for whoever is throwing. When the game ends it becomes WINNER and the winner's name. The old "click to stop the line" hints are gone; the help explains the two clicks.
- **Click anywhere on the game picture to throw,** not just on the board.
- **Cricket's two vertical lines are gone,** so BULL no longer runs into them, and the rows are spread over the taller board. 301 and 501 keep the last 13 totals instead of 10.
- **Four players fit their columns.** A name too wide for its column shows as one letter, or two when someone else shares the first ("Ma" and "Mi"). Cricket marks shrink to fit narrow columns, and a three-digit score that would touch its neighbour drops half a line.

### 0.5-test4

- **The aim ring.** After your second click, a ring glows where the lines crossed, sized to the wobble: your dart lands somewhere inside it a quarter second later, then the ring fades. Its glow takes the board's color (gold on the classic board, green on fel, ice blue on frost), so it follows the board even when the board and room don't match. Only your own throws get a ring.
- **New darts, at real size.** Seen from where you threw, nose in the board with the flights nearly end-on. They're scaled to the board, so the flights span about what a real 38 mm flight would, small enough to see the next target past them.
- **Dots,** a third way to show throws, next to darts and X marks.
- **Player colors that match the board,** used for the flights, marks, dots, nameplate rings and a dash of chalk under each name on the scoreboard. A **Basic** option keeps the old red, blue, yellow and green.

### 0.5-test3

- **A much bigger dartboard.** The cabinet's doors are narrower, so the cabinet now fills the window's height: the board is 404 pixels across instead of 290, nearly twice the area to aim at. The chalkboards are taller too, with more room between the Cricket rows and the last ten totals in 301 and 501.
- **The wobble is explained** in the darts help: each dart lands a little off from where the lines cross, sometimes enough to drift into or out of the bull.

### 0.5-test2

**Darts in the rooms.** Still reports itself as 0.4.1.

- **The dartboard hangs in a pub cabinet on the room's wall,** in the same five rooms as Hold'em, each with its own cabinet: mahogany and brass in the card room, dark lacquer in the lounge, worn oak in the tavern, iron-banded wood in the fel den and pale weathered wood on the night terrace. The window is now the same size as Hold'em's.
- **Three new boards,** Mali, Tavern and Frost, and the board follows the room unless you pick one. The Wall option is gone.
- **The cabinet's doors are the scoreboard.** The left door is printed like a real board (the numbers, Bull and the lines) with the names, totals and Cricket marks in chalk. In 301 and 501, old totals are crossed out under the new one. The right door has the round, the aim speed, this turn, the last turn, and the finish or the numbers still open.
- **The board sits dead center,** with the aiming tracks inside the cabinet's edges. The lines, markers and darts now slide between pixels instead of stepping.
- **Floating Combat Text:** each dart's call floats up from where it landed, with what it scored underneath, and each turn ends with a summary.
- **Nameplates** for up to four players under the cabinet, with the turn glow and the score.
- **Character voices** for darts: a cheer for a bullseye or a 180, a sigh for a bust and a thank-you from the winner. Each player's race and sex now travel in a message every game shares, and Hold'em still understands players on 0.4.

### 0.5-test1

**A fresh start: Hold'em, chess and darts.** Still reports itself as 0.4.1.

- **Checkers, Four in a Row, Kablammo! and Greedle are retired.** They were the experiments that built the lobby and tables. Their code, art and tests are gone from the addon, which makes it smaller and quicker to load. A guildmate still on 0.4 who opens one of those tables shows up as "a game you don't have yet", and nothing breaks.
- **The lobby steps aside while you play.** It hides when a game opens and comes back when you leave the table, if it was open before. The table window already stepped aside.
- **New table** now opens on Chess, the first game in the list, and darts sits under "Pub games".
- **Behind the scenes:**
  - The nameplates and Floating Combat Text moved out of Hold'em into a shared table kit, so Spades, chess and darts can use them. Hold'em looks exactly the same.
  - A code review for the new lineup: a never-used "practice only" switch removed, comments that described the retired games rewritten, and the art scripts cleaned of everything for the retired games.

### 0.4.1-test2

- **Room light stays in the room.** Lamps, the pool on the table and the haze used to spill past the edge of the table area into the window's margins. Any light reaching an edge now stops there.
- **The lounge is lit from below,** like the Fel den: pink lamps low in the corners and a magenta glow rising from the floor, with the top of the wall left dark.

### 0.4.1-test1

Still reports itself as 0.4.

- **Shown hands no longer overlap.** At the end of a hand, players show their cards under the top three nameplates and over the bottom two, instead of beside them, where the top seats ran into each other. The cards are about a third bigger, so they're easier to read across the table. At the sides they line up with the nameplate's outer edge, clear of the chips, and the top seat's chips sit a little to the left to make room.
- **Room lamps glow softly.** The bright dot in the middle of each lamp is gone: the light now spreads evenly over the wall and fades at the edges, and still flickers.

### 0.4-test4

- **A stolen pot gets a laugh or a raspberry.** When someone bets or raises and everyone else folds, the winner laughs or blows a raspberry, picked at random, in their own voice. A pot of only the blinds still goes by quietly, and a showdown still gets a thank-you.

### 0.4-test3

- **Floating Combat Text glides.** The words are now made of letter pictures, which can move by less than a pixel, so they drift up smoothly instead of stepping. They float the same distance and in the same places as before.
- **Character voices** (off by default; turn on in the Hold'em options). At the big moments you hear the player's own race and sex: a thank-you from the winner after a showdown, "Charge!" on an all-in, a sigh from a player knocked out, and a cheer from whoever wins the table. The Jesters each have a voice of their own. It's one line at a time, and silent when Game sounds is off.

### 0.4-test2

- **Fixed: Mali and Fel cards had a big coloured blob over them.** The rooms' light shared a file name with the cards' glow and replaced it. The cards have their own glow back, and every room picture now has a name of its own.
- **The letter in each nameplate ring sits dead centre,** nudged by how each Poppins capital actually sits in its space.

### 0.4-test1

**Rooms.** Still reports itself as 0.3.1.

- **The table now sits in a room** that matches the deck: the card room for Classic, the lounge for Mali, the tavern for Tavern, the fel den for Fel and the night terrace for Frost. Lamps and candles flicker gently, and a pool of light falls on the table. Pick any room, or Plain for the old look, under Room in the Hold'em options.
- **MALI GAMES is printed in the felt,** arched under the rail and tinted to each felt.
- **A player who wins more than one pot is named once,** with the total ("You win 5,010 with straight, Eight high"). When pots go to different players, each line names its pot. The line over the cards works the same way.

### 0.3-test2

- **The coach strip lines up** with the buttons below it: same width, same left and right edges.
- **A flush and straight draw together** now reads "Flush + straight", so the longest line fits. Any line that's still too long drops one text size instead of running past the edges.

### 0.3-test1

**The odds coach.** Still reports itself as 0.2.1 and plays with everyone on 0.2 and 0.2.1. Players on 0.2.1 just won't see anyone's coach bulb.

- **On your turn, a strip above your buttons** shows what you're drawing to, your chance to win, and a word on the price: **Good raise** or **Good bet** when you're well ahead, **Good call** when calling pays, **Pricey call** when it doesn't.
- **Point at the strip for the sums:** what the call costs and what it wins, the chance you need for it to pay, your outs and the chance to hit them.
- **It only uses what you can see.** It plays the rest of the hand out a few thousand times, and reads a bet or a raise as a sign of a stronger hand. On the river against one player it counts every hand exactly.
- **The host decides:** a new table rule, Odds coach, is on in casual games and off in tournaments by default, or Always, or Off.
- **A bulb on the ring** of anyone who has the coach on, opposite the dealer's crown, so the whole table can see who's using it. Turn yours off in the Hold'em options.
- **Fixed:** a player's chip count could go blank after they folded and stay blank until they bet again. Nameplates now redraw their words whenever a player folds, comes back in, goes all in or is out.

### 0.2-test3

**Hold'em at guild tables.** Still reports itself as 0.1.4, so every other game plays with 0.1.3 and 0.1.4. Everyone at a Hold'em table needs this build.

- **Guild tables are open.** Hold'em is no longer practice only. Pick it from New table, sit 2 to 6 players, and let anyone watch.
- **Your cards are yours:** the host's addon deals each player their two cards in a private whisper. Nothing about them goes on the guild channel, and watchers never get them. If a deal goes missing, your addon asks for it again, and your cards come back after a /reload.
- **No faked hands:** when a hand is dealt, the table gets a lock on every player's cards. At a showdown each player's own addon shows their cards, and every addon checks them against the lock, so nobody can show a hand they weren't dealt. Folded hands stay hidden.
- **A 60-second turn clock** at guild tables: a bar drains along the bottom of the nameplate of the player to act, and turns red for the last 10 seconds, when you also hear a tick on your own turn. If time runs out, your addon checks for you if it can, and folds if it can't. Practice tables have no clock.
- **Leaving:** a player who leaves mid-hand folds and is out, and the game goes on. If the host leaves, the table closes, as with every game.
- **The log is on by default,** and the first move on each street says which street it is ("Flop · Jangles checks").
- **The New table list is organized:** favorites first, then board games, card games, and dice and darts. Click the star beside any game to add it to your favorites or take it off. Hold'em, Chess and Darts start as favorites.

### 0.2-test2

**The Hold'em table, rebuilt to look like the concept.** Still practice only, and it still reports itself as 0.1.4.

- **Sharper cards.** Every card is now drawn whole at four times size and shrunk once, instead of being put together from small pieces, so the suits and letters stay crisp. Mali and Fel glow more softly.
- **Your two cards fan out** in front of you, with smooth edges, on clients that can turn them. Otherwise they lie flat. There's a switch for this in the gear menu.
- **A table that looks the part:** a padded leather rail with a pebbled grain, stitching along both edges and metal studs, a gold line inside it, a faint oval round the middle of the felt, and a shadow under the table. Plain felts stretch across the table as one cloth.
  - **Each deck has its own leather:** black with violet stitching and antique silver studs for Mali, brown with brass for Classic, tan with bronze for Tavern, dark with fel-green stitching and gunmetal studs for Fel, and pale blue-grey with silver for Frost.
- **Its own lettering:** the table uses one bold, rounded typeface for names, chips, bets and buttons, so everything lines up the same way every time.
- **Floating action text** shows what each player does, like "Jinx raises to 40", in large outlined text over their bet. It holds just long enough to read and then fades. A player's newer move replaces their last one, and wins show in gold on the felt. You can turn it off in the gear menu.
- **A short action log,** off by default, keeps each player's last few moves in the top-left corner. Names are in each player's color, with a line between hands and wins in gold. Turn it on in the gear menu.
- **The dealer wears a crown:** a small tilted gold crown perched on the dealer's nameplate replaces the dealer button on the felt.
- **A better pot panel:** the pot counts every bet on the table, the street shows next to the hand number ("Hand 9 · Flop"), and the panel shows how you're doing this session in a casual game, or the next blinds in a tournament.
- **Buttons you can feel:** shaded, edged and shadowed. They light up under the mouse and sink when pressed. Call and Raise show the amount large ("Raise to" over 164).
- **An easier bet slider:** it moves gently through small bets and quickly toward all in. The mouse wheel over the slider or the amount box steps one big blind at a time, or one small blind with Shift held.
- **"Cash game" is now "Casual."** The chips are only for the game, as the rules now say.
- **The end of a hand:** the five winning cards light up and the rest go dark. The winning hand is named on one line above the cards.
- **New nameplates:** rounded and dark, with a colored ring and initial for each player. Every Jester has his own color. The Folded and All in tags sit beside the chips, so they no longer cover the name, and the tags stay above the turn outline. Names and chips are evenly spaced.
- **Bigger bet amounts,** a roomier pot panel, red Fold, green Call and gold Raise buttons, and nothing overlapping on the table.
- **Jesters take a moment longer at Hold'em,** about 1.6 to 2.8 seconds per move, so you can follow what they do.
- **A slightly bigger table window.**
- **Guild tables** come in a later test build.

### 0.2-test1

**Texas Hold'em, practice only for now, at a table of up to five Jesters.** This build still reports itself as 0.1.4, so it plays every other game with everyone on 0.1.3 and 0.1.4.

- **New game: Hold'em, for 2 to 6 seats.** Play chips only. Pick the starting chips (500 to 5,000) and blinds (5/10 to 50/100) when you make the table.
  - **Casual** keeps the blinds where they start. **Tournament** doubles them every 10 hands, so the game always ends.
  - Side pots, split pots, short all-ins and heads-up blinds follow the usual rules.
- **Practice against 1 to 5 Jesters:** Jester, Jinx, Jangles, Juggles and Jollo. Each one plays a little differently: one is careful, one bluffs, and one calls far too much. Easy, Normal and Hard decide how well they read their cards.
- **The table:** an oval table with a padded rail, the cards dealt in the middle, and your two cards over the rail in front of you, with your hand named underneath ("Pair of Aces").
  - **Nameplates** show each player's chips and when they hold cards. A gold outline shows whose turn it is. Folded players fade with a red **Folded** tag, and **SB** and **BB** sit on the blinds.
  - **Chips** sit in stacks at the rail. Bets go out on the felt and sweep into the pot at the end of each round, then out to the winner.
  - **The pot panel** in the lower left shows the blinds, the hand number, the pot as a growing pile of chips, and any side pots.
  - **Your controls** in the lower right: Fold, Call and Raise, with ½ Pot, Pot and All in, a slider and an amount box above them. While you wait, **Check / Fold**, **Check** and **Call any** answer for you when your turn comes.
  - **Showdown:** cards turn over beside each nameplate, and the winning hand is named on the felt.
- **Five card decks, each with matching chips and rail:** Classic, Mali (void violet and soul-shard magenta), Tavern, Fel and Frost. The table surface can match the deck or be any of the dice surfaces. Both are in the gear menu.
- **Your cards stay yours.** The deck is shuffled and kept on the dealer's own computer, and nobody's cards are in the game everyone shares until they're shown at a showdown.
- **Why practice only:** guild tables need each player's cards sent privately to them. That comes in the next test build.

### 0.1.4-test2

**A painted makeover for Kablammo!** This test build reported itself as 0.1.3.

- **All ten pieces are redrawn** as Warcraft-style machines of oak, iron and brass, lit from the top-left with real depth and soft shadows.
  - **Harbor:** an ironclad Juggernaut with paddle boxes and bombards, a Frigate under sail, a riveted Submarine, a canvas Zeppelin and a brass Gyrocopter.
  - **Siege:** a Demolisher with a throwing arm, the Siege Wagon (rolling on studded wheels behind a spiked roller), a Catapult, a saw-armed Shredder and a Rocket Cart.
- **The Siege Tank is now the Siege Wagon,** a better fit for what it is.
- **New grounds:**
  - **Siege** is a logged, fought-over forest floor of red clay, with stumps, fallen and burnt pines, dry grass, cart ruts and scorch marks.
  - **Harbor** is deep water with light rippling through it.
- **Sunk pieces burn:** wrecks are charred and broken in two, and flames flicker across every square of them, each square on its own timing.
- **New marks:** craters dug into the field, splash rings on the water, and a glowing fire for hits.
- **Grid lines** are scratched into the ground instead of drawn over it in white.
- The art is drawn at twice the old resolution, so it stays sharp in a bigger window.

### 0.1.4-test1

**Kablammo! pieces turn where you click.** This test build reported itself as 0.1.3.

- **Right-click turns a piece around the square you clicked.** If it doesn't fit exactly there, it slides along its new direction to the nearest spot that still covers that square. "No room" now only shows when nothing around the square fits. Before, a piece always turned from its first square, so it often said there was no room when there was.
- **A piece you've picked up always turns.** Right-click flips it in your hand, the outline under your cursor shows the new direction, and it's checked for room when you put it down. Pressing Ready with a piece in hand leaves it where it was.

### 0.1.3-test2

**Lobby notices and a movable chat divider.** This test build reported itself as 0.1.2, so it played with everyone on 0.1.2.

- **Lobby notices,** while the lobby window is closed. Each can be switched off in the lobby's gear menu, under "While the lobby is closed":
  - **Lobby chat in your main chat window,** as `MGG Lobby > Name: message`.
  - **New open tables,** as `MGG > Name opened a Darts table (Cricket).` Tables already open when you log in or /reload aren't announced, and neither are invite-only tables.
  - **A gold minimap button** while there's lobby chat you haven't seen. Opening the lobby clears it, and the tooltip says "New lobby chat".
  - **A soft notice sound,** at most once every 30 seconds. Off by default.
  - Your own messages and players you've ignored never make a notice.
- **The line above the lobby chat drags up and down,** a table row at a time. At least 2 tables always show and the chat keeps room for about 5 lines. Making the window taller gives the extra room to the tables, and double-clicking the line resets it. The setting is saved per character.
- **A saved game that fits in one addon message always goes as one,** as it did in 0.1.2. Only games too long for that, like Kablammo!, go in parts.

### 0.1.3-test1

**Kablammo!, for 2 players.**

- **Two hidden fleets on 10×10 grids**, in one of two themes picked by the host:
  - **Harbor:** Juggernaut, Frigate, Submarine, Zeppelin and Gyrocopter on open water.
  - **Siege:** Demolisher, Siege Tank, Catapult, Shredder and Rocket Cart on a scorched field.
- **Setup:** click a piece to pick it up and click a square to put it down. Right-click turns it, and Shuffle places them at random. Ready locks your pieces for the rest of the game.
- **Fair play:**
  - Your layout stays on your own computer. Ready sends only a fingerprint of it, and your addon answers each shot for you.
  - When the game ends, both fleets are revealed and checked against their fingerprints and every answer given. If one doesn't match, the whole table is told, and a mismatched winner loses the win.
- **Optional rules,** off by default:
  - **Salvo:** a shot for each piece you have afloat, shown as pips under the board.
  - **Mega Bomb:** one per player, hitting a square and the four around it. The bomb icon shows whether yours is still available.
- **Practice against Jester:** he hunts on a checkerboard, and Hard weighs every square by how many pieces could still fit there. Once he scores a hit, he follows the line.
- **Long games sync in parts:** a saved game too long for one addon message is sent in numbered pieces and put back together. Kablammo! is the first game that needs it.

### 0.1.1-test8

- **Darts calls pop up where the dart lands,** rise and fade, over a dark backing so they read on any board.
  - Bigger and brighter for better hits: plain singles, doubles in the secondary color, triples in the accent color, and the bullseye in gold with a pop.
  - Each call says what the dart did: its points in 301 and 501 ("Triple 20  60", or "No double yet"), or "Closed 20", "+40" and "+38 to Jester" in Cricket and Cutthroat.
- **A turn summary** pops up in the middle of the board after each turn: "Turn: 100", "5 marks" or "Bust!".

### 0.1.1-test7

- **Darts table rules,** picked by the host in New table and the same for everyone at the table:
  - **Aim speed:** Easy (the lines sweep slower), Normal or Hard (faster).
  - **Stop after 20 rounds:** on by default. Turn it off and the game runs until someone checks out or closes everything.
  - The scoreboard shows the rules in play, and so does the table's tooltip in the lobby when they differ from the defaults.
- **Show throws as X marks:** a new gear menu option. A small X in the thrower's color shows where each dart landed, instead of the dart itself.
- **Fixes:**
  - The scoreboard's game name no longer runs into the round counter.
  - The status line uses smaller text and wraps.
  - The footer no longer repeats the throwing instructions.
- **Darts is now version 2:** players on test6 and test7 can't sit at the same darts table, since their games would drift apart.

### 0.1.1-test6

**Darts, for 2 to 4 players.**

- **Aiming with sliders:** a line sweeps across the board, and you click to stop it. Then a line sweeps up and down, and you click again. The dart flies where they cross, give or take a steady hand. The lines move fastest through the middle, so the 20 takes timing.
- **Four games:**
  - **301:** nothing counts until you hit a double, and you finish on a double.
  - **501:** any dart starts you scoring, and you finish on a double.
  - In both, going below zero or leaving 1 is a bust: your score goes back to where the turn started.
  - **Cricket:** 15 to 20 and the bull. Three marks close a number, and extra hits score while anyone else is still open. Close everything with the most points to win.
  - **Cutthroat:** extra hits give points to everyone still open, and the fewest points wins.
  - After 20 rounds, the best score wins.
- **Scoreboards:**
  - For 301 and 501: each player's remaining score and last turn, plus a suggested finish (for example "T20 T19 D12") whenever one is possible.
  - For Cricket: / X ⊗ marks in a grid with everyone's points.
- **Practice against Jester:** he aims like a pub regular, at the right finish in 301 and 501 and at the best number in Cricket. Easy sprays the board, and Hard hits triples often but not always.
- **Your choice of board** (Classic pub, Fel or Arcane) **and wall** (any table surface, oak by default).
- **Table modes:** a game can now offer more than one way to play. The host picks it in New table, and the lobby, the table window and the game window all show it, for example "Darts · Cricket".

### 0.1.1-test5

- **Oak table is now one solid slab** of oak, with grain arcing across the whole top, a knot and an oiled sheen. No more planks or seams.
- **Removed Rune circle, Hide drum, Dwarven forge and Sidewalk.** Their seams and stitches showed where the picture repeated, so they looked like tiles instead of a table. If you had one picked, you're back on Tavern felt.

### 0.1.1-test4

- **Table surfaces for Greedle:** the dice now land on a table instead of a plain panel, and each die casts a soft shadow. Choose one under "Table surface" in the gear menu:
  - Tavern felt (the default), Crimson felt, Royal felt and Arcane felt.
  - Goblin casino, Oak table, Sidewalk, Fel-scorched stone, Dwarven forge, Hide drum, Rune circle, Desert sand and Frozen lake.
  - Your theme keeps the plain panel.
- **Fix:** after a game, Rematch and Show game no longer sit on top of each other in the table window.
- **Fix:** red buttons (Close, Leave, Close table, Leave seat) stay red when you hover over them, instead of filling with the Flavor's highlight color.

### 0.1.1-test3

- **Greedle tells you what scores:**
  - The dice you could keep glow softly. You can turn that off in the gear menu.
  - Picking one that can't score says why, for example "A single 6 doesn't score. Keep 1s, 5s, or three or more of a kind."
- **The Greedle scoreboard uses character first names,** with your own row marked "(you)".
- **Square selections:**
  - Chess and checkers mark the selected piece with a square border, not a ring. Checkers pieces that must jump get the same border.
  - Chess squares you can capture on get corner marks.
  - Picked Greedle dice get an outline the shape of the die.
- **Fix:** Greedle's doubled scores always stay whole numbers, so a saved game loads back exactly.

### 0.1.1-test2

**Greedle: a goblin's game of greed.**

- **The game:** 2 to 6 players.
  - Roll six dice, set aside the ones that score, then bank your points or roll the rest for more.
  - A roll with nothing to keep loses the whole turn.
  - Set aside all six and you roll all six again (hot dice).
- **Scoring:**
  - Single 1: 100. Single 5: 50.
  - Three of a kind: the face × 100 (three 1s: 1,000). Each extra matching die doubles it.
  - A 1 to 6 straight or three pairs: 1,500.
- **The finish:** first to 5,000 sets off the final round, and everyone else gets one last turn to beat them.
- **Tables for more than two:** the host can start once two players are seated. If someone leaves mid-game, the rest play on.
- **Five dice sets:** Classic, Tavern Bone, Mali Shard, Arcane and Fel, picked in the gear menu. Dice tumble when they roll (you can turn that off).
- **Practice against Jester,** who plays whole turns on his own, from careless on Easy to properly greedy on Hard.
- **How to play:** a **?** in every game's window opens a short rules panel. It pulses the first time you play a game, so new players find it.

### 0.1.1-test1

- **Crisper small icons.**
  - Player badges are bigger: 24 px in the lobby and at the table.
  - The seats on lobby table pictures go from 17 to 22 px, and the pictures themselves grow to match.
- **Smoother shrinking for all of the addon's art.** Pieces, icons and badges now shrink using pre-made smaller copies (trilinear filtering) rather than blended pixels, which keeps thin rings and letters sharp.


These are the private test builds that led up to 0.1, newest first.

### 0.1-test12d

**Checkers is here.**

- **American checkers rules:**
  - Dark moves first.
  - Jumps are required, and a jump sequence must be finished.
  - Plain pieces move and jump forward only; kings go both ways.
  - Reaching the far row crowns a piece and ends the turn.
  - You win by taking every piece or leaving your opponent no moves.
  - Draws come from three repetitions, forty moves each with no jump or plain-piece move, or agreement.
- **Playing:**
  - Click a piece, then where it goes.
  - For a multi-jump, click each landing in turn, or just the final square when there's only one way there.
  - When a jump is required, the pieces that can make it are outlined.
- **The board:**
  - Square numbers, matching the move list's standard notation, like 11-15 and 22x15x6.
  - The last move highlighted.
  - Pieces each side has taken.
  - The same move list as chess.
  - All 12 board colors.
- **Practice against Jester** on Easy, Normal or Hard.
- New checkers pieces and a checkers icon, drawn in the Mali style.

**Minimap button**

- **Always shown.** The hide option is gone, and a button hidden in an earlier test build comes back.
- **Right-click** takes you back to your game, or your table if no game is running. Away from a table it opens the lobby, the same as left-click. The addon compartment entry works the same way.

**Network fixes** (from a full review of the messaging code):

- **Chat never holds up a move.** Game messages go ahead of chat, and only a few chat lines can wait at once. You're told if one doesn't go out.
- **Whispers go out while guild messages wait,** so move confirmations arrive quickly even after a burst of chat.
- **Resignations and accepted draws also go straight to the other player,** so a lost message can't leave them waiting.
- **A resync now carries how a game ended** (resigned, left, agreed draw), and a player who reloads after a game sees the final board.
- **If a move can't get through after its retries,** the game resyncs from the host instead of stalling.
- **A player who missed the end of a game** catches up as soon as the next table update arrives.
- **Moves that arrive after a game has ended** are ignored, and the late player is sent the result.
- **A brief roster hiccup no longer ends a game.** Someone the guild list shows offline, but who was heard from in the last 30 seconds, gets a second look first.

### 0.1-test12c

- **New player badges:** each player's initial is now drawn art, so it sits dead center at every size. There are two styles, switched in the lobby's gear menu:
  - **Ring-style** (the default): a dark token with a ring and letter in your class color.
  - **Knockout:** a class-color token with a dark letter.
  - Names starting with an accented letter use the plain letter (É shows E).
- **The lobby has a gear menu** in place of the Flavor button. It holds:
  - player badge style
  - game sounds
  - show or hide the minimap button
  - Flavor
- **Lobby layout cleanup:**
  - One margin all around.
  - The Tables and Players headings line up.
  - New table sits in its heading row.
  - The chat box and players list end on the same line.
  - The footer line is gone, since your table is already marked in the list. "Joining..." now shows next to New table while you wait for a seat.
- **Table pictures in the lobby:**
  - The tabletop shows the game: a knight for chess, a disc grid for Four in a Row.
  - Empty seats show a plus.
  - Hovering says who's playing and whether a seat is open.
- **Move list piece icons** are a little bigger and sit level with the text.
- The game window's gear menu uses the same menu as the lobby's, so they look and behave alike.

### 0.1-test12b

- **Two new chess piece sets:**
  - **Staunton:** the carved tournament look, and the new default.
  - **Arcane:** a footsoldier, a watchtower, a hooded mage, a wolf, a circlet queen and a horned king.
- **Eight new boards:** Mali, Walnut, Slate, Arcane, Fel, Ember, Frost and Coral, alongside Midnight, Wood, Marble and Tournament green. Each board colors the outline on dark pieces too, so Mali gives black pieces orange edges. Boards are shared, so future board games like checkers get them all.
- **New defaults:** the Mali Flavor, and for chess, the Midnight board with Staunton pieces. If you already chose your own, you keep it.
- **A proper move list:**
  - Lined-up columns for the move number, white and black.
  - Faint shading on every other row.
  - The latest move highlighted.
  - A result line at the end, such as "0-1  Checkmate" or "½-½  Repetition".
  - It follows the game, but if you scroll back to look, it stays where you are.
- **Piece icons in the move list:** "Nf3" shows the knight itself, in your piece set. Switch back to letters under Move notation in the gear menu.
- **Who's ahead:** captured pieces show the material lead, such as "+2".
- **Lobby:**
  - Your own table says **Your table**, is tinted, and sits at the top.
  - A table you've joined says **You're here**, and one you're watching says **Watching**.
- **Practice tables** are named after you, like "Mali's practice table".
- **Avatar letters** are centered in their circles.

### 0.1-test12

**The game window is the room now.** (This build includes everything from 0.1-test11b.)

- **Table chat sits under the board,** the same conversation as the table window. Practice tables leave it out, because there's nobody to talk to, and the window gives that height back.
- **An eye and a watcher count** in the game window's title bar. The host can hover over it to see who's watching. Everyone else sees how many are watching.
- **The table window steps aside while the board is up,** and comes back when you close the board, if you're still at the table.
  - Opening your table from the lobby during a game brings the board forward.
  - If the other player leaves after a game, the board closes and you're back at the table.
- **Spectators:**
  - **Stop watching** is right in the game window.
  - The title says "(watching)."
  - The status line says whose move it is by color, for example "Mali to move (white)" or "Ithras to move (rings)."
  - Spectators stay for the rematch, and the next game shows up on the same board.
- **Chess** just says "Your turn." under the board. The click-a-piece hint is gone.
- **Fix: the gear menu's tick boxes.** The menu sat underneath parts of the board, so ticks seemed slow or missing. It now floats above everything.

### 0.1-test11b

- **Jester takes its time:** 1.5 to 2.5 seconds before each move, so you get a moment to look at the board.
- **Draw offers against Jester:**
  - **You can see the answer.** The status under the board shows "Jester is considering your draw offer," then the answer. The button reads "Declined" until the next move.
  - **Jester judges the right side.** It was checking whether *you* were losing, when it should check whether *it* is.
  - **Jester looks before it answers.** It searches a move ahead with captures followed through, so a position mid-trade doesn't fool it.
  - **When Jester accepts:** it takes a draw when it's losing, or in a level ending with little left. On Easy it takes one whenever it isn't ahead.
  - Jester always answers before it moves.
- **When a player declines your draw offer,** the game window says so, not only table chat.
- **The gear menu in every game** now has **Game sounds** (the same switch as in Flavor, so they stay in step) and a **Flavor...** button. Boards set to your theme repaint as you change it.
- **Dropdown lists** are as wide as their button, not wider. They only grow for a scrollbar or a long entry.

### 0.1-test11

**Practice against the computer.** Jester, the computer player, takes the other seat when nobody's around to play.

- **New table → Practice against the computer.** Pick a game and a level (Easy, Normal or Hard). The game starts right away.
- **Practice tables stay on your client.** Nobody else sees them, and nothing goes out over the guild channel.
- **Four in a Row:**
  - Easy makes mistakes but always takes a win it can see.
  - Normal looks four moves ahead and blocks your threats.
  - Hard looks seven moves ahead.
- **Chess:**
  - Easy plays loosely and sometimes just moves a piece.
  - Normal looks two moves ahead and follows every capture to the end, so it won't hang a piece to a simple trade.
  - Hard thinks for up to about two and a half seconds a move.
- Jester waits a moment before moving, thinks a little each frame so your screen never freezes, and takes a draw only when it's losing.
- Resign, Offer draw and Rematch all work at a practice table. Rematches switch who goes first, as usual.
- A `/reload` mid-game brings the practice table and game back, and Jester picks up where it left off.

### 0.1-test10

**Chess is here.**

- **All the rules:** castling (both sides, never out of, through or into check), en passant, promotion to any piece, check, checkmate and stalemate.
- **Automatic draws:** repeating the same position three times, fifty moves without a capture or pawn move, or too few pieces left to checkmate. You can also offer a draw. Offers last until the next move.
- **Moving:** click a piece and its moves light up, with dots for moves and rings for captures. Click where you want it to go.
  - **Castling** works however you like: click the king and then its destination, the king and then the rook, or the rook and then the king.
  - **Promotion** asks which piece you want.
- **The board:**
  - Your pieces are always at the bottom.
  - The last move and a king in check are highlighted.
  - Coordinates appear along the edges.
  - A move list in standard notation (e4, Nf3, O-O, exd5+) and the captured pieces sit beside the board.
- **Gear menu** in the game window, with options saved just for you:
  - move hints
  - last-move highlight
  - coordinates
  - flip the board
  - **piece style** (Classic or Mali Shard)
  - **board colors** (your theme, Wood, Tournament green, Marble or Midnight)
- **Four in a Row** gets its own gear menu: turn off the landing preview or the newest-disc outline.
- New Mali chess pieces: true white and black pieces, with black pieces outlined and lightly glowing in your theme's accent, so they're easy to see on any square.
- A `/reload` mid-game keeps the whole move list.

### 0.1-test9

- **Chat boxes stay active after you send,** so you can keep talking. Press Enter on an empty box or Esc to go back to the game. Closing the window, or clicking another one, does the same.
- **Slash commands typed in our chat boxes** (`/g`, emotes, `/mgg …`) go to the game's chat box, ready to send.
- **Rematch:**
  - The host always sees Rematch in the game window after a game. It's greyed out until the table is full again.
  - Guests get **Ask for rematch**. It tells the host in table chat and makes their Rematch button pulse.
- **Four in a Row:** the newest disc gets an outline in your theme's secondary color, so you can see what was just played.
- **Versions are easier to spot:**
  - The Players list tags guildmates on an older Mali Guild Games with **Update**, and the tooltip shows their version.
  - A host whose guest can't join because of a version mismatch is told why.
- The Flavor window now comes to the front when you open or click it, like the other windows.
- Fixed: accepting a table invite could do nothing if the table's announcement hadn't reached you yet.

### 0.1-test8c

- The minimap button now works with minimap button collectors (such as EllesmereUI's addon button bag), and it uses the standard round minimap-button border.
- A waiting invite now shows as a small pulsing dot on the icon, which stays visible when the button is in a collector.

### 0.1-test8b

- **Minimap button** with the jester's cap. Left-click opens the lobby, right-click opens Flavor, and you can drag it around the minimap's edge. It glows while an invite is waiting. `/mgg minimap` hides or shows it. Mali Guild Games is also in the minimap's addon dropdown, if your client has one.
- **Your table's row in the lobby** has **Close** (if you host it) or **Leave** (if you're sitting or watching), so it's easy to see you're still at a table.
- **Game sounds** for dropping a disc, your opponent's move, a nudge when it's your turn and the game window is closed, and the end of the game. Turn them off in Flavor with **Game sounds**.
- **Tables stay in sync better:**
  - Hosts re-announce their table every 30 seconds, so a missed update fixes itself.
  - Tables whose host goes quiet disappear after about a minute and a half.
  - If you leave a seat and the host somehow missed it, your addon tells the host again.
  - While the lobby is open, the guild roster refreshes every 30 seconds, so people who logged off drop out of the Players list.
- New testing tools: `/mgg debug tables` lists every table your client knows about, and `/mgg debug sounds` plays each game sound so we can pick the best ones.

### 0.1-test8

- **The game has its own window.** It opens when a game starts and is titled with the game and its players ("Four in a Row: Mali vs Ithras"). Resign and Rematch live there too. Closing it doesn't leave the table, and **Show game** in the table window brings it back.
- **The table window is back to being the room:** seats, status, table chat and the Start and Leave buttons.
- **Drag the corner grip to resize any window.**
  - A bigger lobby shows more tables, chat and players.
  - A bigger table window gives table chat more room.
  - A bigger or smaller game window scales the board.
  - Each window remembers its size.
- **Tables check game versions.** If your addon doesn't have the table's game, or has a different version of it, the table says so and you can't sit or watch until you update. The same goes for invites.
- The game picker in New table is narrower.

### 0.1-test7

**Four in a Row is playable.**

- When the host clicks **Start**, the board appears in the table window. Hover over a column to see where your disc will land, and click to drop it.
- Your discs are solid in your theme's accent color. Your opponent's are rings in a contrasting color, so the board stays readable in any theme.
- Four in a row in any direction wins, and the winning discs pulse. A full board with no winner is a draw.
- **Resign** ends the game, and leaving your seat mid-game counts as resigning. The host can **Rematch**, and players take turns going first.
- Watchers see every move.
- Moves that get lost are sent again, and if two boards ever disagree they quietly resync from the host's.
- A `/reload` mid-game is fine: a player gets their seat and game back, and a host gets the whole table back.

### 0.1-test6

Chat, Yahoo Games style.

- **Lobby chat:** type in the box under the tables and press Enter. Everyone with the addon sees it, separate from guild chat.
- **Table chat:** a chat box in the table window, seen only by the people sitting at or watching that table. It clears when you leave the table.
- Names show in their class color, and chat uses the game's chat font, so every language displays properly.
- Players on your ignore list don't show up in either chat.
- If a message can't be sent (for example while addon messages are blocked in an instance), chat tells you.
- The table window is tidier: the "waiting for players" line sits above the chat instead of in a big box at the bottom.

### 0.1-test5c

- Fixed an error when opening the lobby, caused by the chat input box having no font.

### 0.1-test5b

- Fixed windows overlapping wrongly, where parts of the table window showed through the lobby. Clicking a window now brings all of it to the front.
- The table window opens beside the lobby, remembers where you put it, and fits its number of seats.
- The lobby lists every table, with your own first, then open tables, then games in progress. The game tabs are gone.
- The lobby has room for chat under the tables, and the table window has room for table chat. Both arrive in the next test build.
- Bigger table pictures, with initials on the seats, and tidier text and icon alignment.

### 0.1-test5

A new lobby built around tables, Yahoo Games style. Games aren't playable yet: starting a game gets you as far as "The game is on".

- `/mgg` opens the lobby: game tabs, a list of tables, and a list of guildmates with the addon.
- **New table** sets up a table for Four in a Row. Tables are open to everyone or invite only, and can allow watchers.
- Each table shows a small picture of its seats. Click an empty seat or **Sit** to join, or **Watch** to look on.
- The host invites guildmates with the **+** next to their name and starts the game once every seat is filled.
- Guildmates show as In lobby, Seated, Playing, Watching or Away, with their first initial in their class color.
- Tables close when the host leaves, reloads or goes offline, and a seat frees up when its player does.
- The addon now has its own icon in the AddOns list.
- `/mgg debug chat` checks that the kind of message lobby chat will use works on your client.

### 0.1-test4

The lobby and invites. There's no game board yet: accepting an invite gets you as far as "Matched".

- `/mgg` opens the lobby: guildmates online with the addon, marked Available or Busy, each with an Invite button.
- Invites show a small panel with Accept and Decline and expire after 60 seconds. You can cancel an invite while you wait.
- An invite that arrives during combat waits until combat ends.
- Someone who is already in an invite or a game answers "busy" automatically.
- Invites and matches are dropped cleanly if either player reloads or goes offline.
- The Flavor window (`/mgg flavor`, or the Flavor button) sets the theme, colors and text size, like the other Mali addons.
- The testing commands moved under `/mgg debug`.

### 0.1-test3

- The addon now recognizes your own character properly. Before, it could list you in `/mgg who`, let you ping yourself and count your own burst messages, because on WoW Forever the game's own name lookup returns only your first name.
- Hyphenated names are kept whole.
- `/mgg status` shows the name the addon knows you by.

### 0.1-test2

- Fixed a stray "No player named ..." message after logging in. The addon didn't recognize its own hello and tried to whisper you back under a name with a dash on the end.
- Names are now used exactly as the game shows them, spaces included, since WoW Forever has no realms. `/mgg ping` ignores capitals, so `/mgg ping mali gnosis` works.

### 0.1-test1

A test build for checking that guild messaging works before any games are built on it. There is no window yet, only chat commands.

- `/mgg hello` announces you to guildmates who have the addon, and `/mgg who` lists who answered. This also happens on its own a few seconds after you log in or `/reload`.
- `/mgg ping <name>` measures the round trip to one guildmate.
- `/mgg burst <n>` and `/mgg burst raw <n>` test the guild message rate limit.
- `/mgg status` shows connection details, and `/mgg log` keeps a message log for bug reports.
- Trial and veteran accounts get a clear notice, since WoW Forever doesn't let them send addon messages.
