# 📜 Changelog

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
