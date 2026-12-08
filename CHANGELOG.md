# 📜 Changelog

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
