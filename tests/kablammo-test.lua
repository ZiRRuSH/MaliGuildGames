-- Kablammo! rules tests. Run from the addon folder: texlua tests/kablammo-test.lua

local ROOT = (arg and arg[0] and arg[0]:match("^(.-)tests[/\\]")) or ""
local ns = { charDB = {} }
for _, file in ipairs({ "Games.lua", "games/Kablammo.lua", "games/KablammoBot.lua" }) do
    assert(loadfile(ROOT .. file))("MaliGuildGames", ns)
end
local K = ns.games.kablammo

local passed, failed = 0, 0
local function Test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
        print("ok    " .. name)
    else
        failed = failed + 1
        print("FAIL  " .. name .. "\n      " .. tostring(err))
    end
end

local function Check(condition, message)
    if not condition then error(message, 2) end
end

local LAYOUT_A = "00h10h20h30h40h"
local LAYOUT_B = "99v09v05v50h77h"

local function Play(state, seat, move)
    Check(K.Legal(state, seat, move), "illegal for seat " .. seat .. ": " .. move)
    K.Apply(state, seat, move)
end

local function Started(rules, layouts, key)
    local state = K.New(2, 1, key or 4242, nil, "harbor", rules)
    Play(state, 1, K.Commit(state, 1, (layouts or {})[1] or LAYOUT_A))
    Play(state, 2, K.Commit(state, 2, (layouts or {})[2] or "09v18v27v36v65h"))
    return state
end

local function Answer(state)
    local defender = K.Turn(state)
    Play(state, defender, K.AutoMove(state, defender))
end

Test("layouts: pieces must fit and can't overlap", function()
    Check(K.ParseLayout(LAYOUT_A), "a simple layout")
    Check(K.ParseLayout("96h10h20h30h40h") == nil, "a 5 running off the right edge")
    Check(K.ParseLayout("00v10h20h30h40h") == nil, "overlapping pieces")
    Check(K.ParseLayout("60v10h20h30h40h") == nil, "a 5 running off the bottom")
    Check(K.ParseLayout("00h10h20h30h") == nil and K.ParseLayout("00x10h20h30h40h") == nil, "bad format")
    for _ = 1, 300 do
        Check(K.ParseLayout((K.RandomLayout())), "a random layout didn't fit")
    end
end)

Test("fingerprints change with the layout and the secret", function()
    local a = K.Fingerprint(LAYOUT_A, "abc")
    Check(#a == 16 and a == K.Fingerprint(LAYOUT_A, "abc"), "not repeatable")
    Check(a ~= K.Fingerprint(LAYOUT_A, "abd") and a ~= K.Fingerprint("00h10h20h30h41h", "abc"), "collision")
end)

Test("setup: both get ready, then the board is locked", function()
    local state = K.New(2, 2, 7, nil, "siege", { salvo = false, mega = false })
    Check(not K.Legal(state, 1, "f0"), "fired during setup")
    Play(state, 1, K.Commit(state, 1, LAYOUT_A))
    Check(not K.Legal(state, 1, K.Commit(state, 1, LAYOUT_B)), "got ready twice, which would move pieces")
    Check(state.phase == "setup" and K.Turn(state) == 2, "waiting on seat 2")
    Play(state, 2, K.Commit(state, 2, LAYOUT_B))
    Check(state.phase == "play" and K.Turn(state) == 2, "seat 2 goes first in game 2")
    Check(K.SeatName(state, 1) == "5 pieces afloat" and K.PieceName(state, 4) == "Shredder", "names")
end)

Test("firing: miss, hit and sunk, answered by the defender's own layout", function()
    local state = Started()
    Check(not K.Legal(state, 2, "f5") and not K.Legal(state, 1, "f5,6"), "wrong shooter or too many shots")
    Play(state, 1, "f9")
    Check(K.Turn(state) == 2 and K.Automatic(state, 2) and not K.Legal(state, 1, "f8"), "waiting for the answer")
    Answer(state)
    Check(state.shots[1][1].result == "h" and K.Turn(state) == 2 and not K.Automatic(state, 2), "a hit, then turns pass")
    Play(state, 2, "f99")
    Answer(state)
    Check(state.shots[2][1].result == "m", "a miss")
    for i, cell in ipairs({ 19, 29, 39 }) do
        Play(state, 1, "f" .. cell)
        Answer(state)
        Play(state, 2, "f" .. (90 + i))
        Answer(state)
    end
    Play(state, 1, "f49")
    Answer(state)
    Check(state.shots[1][5].result == "s109v" and K.Afloat(state, 2) == 4, "the Juggernaut sank, and where it lay")
    Check(not K.Legal(state, 2, "f99"), "fired at the same square twice")
end)

Test("salvo: a shot for each piece afloat", function()
    local state = Started({ salvo = true, mega = false })
    Check(K.ShotsAllowed(state, 1) == 5 and not K.Legal(state, 1, "f1,2,3,4"), "five shots to start")
    Play(state, 1, "f9,19,29,39,49")
    Answer(state)
    Check(K.Afloat(state, 2) == 4 and K.ShotsAllowed(state, 2) == 4, "seat 2 lost a piece, so fires four")
    Play(state, 2, "f0,1,2,3")
    Answer(state)
    Check(K.ShotsAllowed(state, 1) == 5, "four hits but nothing sunk yet")
    Play(state, 1, "f90,91,92,93,94")
    Answer(state)
    Play(state, 2, "f4,95,96,97")
    Answer(state)
    Check(K.ShotsAllowed(state, 1) == 4, "seat 1 lost its 5 and now fires four")
end)

Test("mega bomb: once each, a plus that stops at the edge", function()
    local plain = Started()
    Check(not K.Legal(plain, 1, "b44"), "mega bomb without the rule")
    local state = Started({ salvo = false, mega = true })
    Play(state, 1, "b0")
    Check(#state.shots[1] == 3 and state.last.mega, "a corner bomb covers three squares")
    Answer(state)
    Play(state, 2, "f55")
    Answer(state)
    Check(not K.Legal(state, 1, "b44"), "a second mega bomb")
    Check(K.Legal(state, 1, "f44"), "a normal shot after the bomb")
    local cells = K.MegaCells(state, 1, 10)
    Check(#cells == 2 and cells[1] == 20 and cells[2] == 11, "already-shot squares left out of the plus")
end)

Test("the whole fleet sunk: both reveal, and the fingerprints check out", function()
    local state = Started()
    local targets = { 9, 19, 29, 39, 49, 18, 28, 38, 48, 27, 37, 47, 36, 46, 56, 65, 66 }
    local misses = 50
    for _, cell in ipairs(targets) do
        Play(state, 1, "f" .. cell)
        Answer(state)
        if state.phase ~= "play" then break end
        Play(state, 2, "f" .. misses)
        misses = misses + 1
        Answer(state)
    end
    Check(state.phase == "reveal" and state.winner == 1 and not state.result, "the game waits for the reveal")
    Check(K.Automatic(state, 1) and not K.Legal(state, 1, "f60"), "only reveals now")
    Play(state, 1, K.AutoMove(state, 1))
    Play(state, 2, K.AutoMove(state, 2))
    Check(state.result and state.result.winner == 1 and state.result.reason == "sunk" and not state.result.flagged,
        "clean win")
end)

local function NextFree(state, seat, from)
    for cell = from or 0, 99 do
        if not K.ShotAt(state, seat, cell) then return cell end
    end
end

Test("a piece moved after Ready is caught at the reveal", function()
    local state = Started()
    ns.charDB.kablammo[state.key .. "-2"].layout = "09v18v27v36v75h"
    while state.phase == "play" do
        Play(state, state.turn, "f" .. (NextFree(state, state.turn, state.turn == 2 and 50 or 0) or NextFree(state, state.turn)))
        Answer(state)
    end
    while not state.result do
        local seat = K.Turn(state)
        Play(state, seat, K.AutoMove(state, seat))
    end
    Check(state.bad[2] and (state.result.flagged == 2 or state.result.reason == "mismatch"), "the moved fleet passed")
end)

Test("a false answer is caught, and a cheating winner loses", function()
    local state = Started()
    Play(state, 1, "f9")
    Play(state, 2, "am")
    for _, cell in ipairs({ 0, 1, 2, 3, 4, 10, 11, 12, 13, 20, 21, 22, 30, 31, 32, 40, 41 }) do
        if state.phase ~= "play" then break end
        if state.turn == 2 then
            if not K.ShotAt(state, 2, cell) then
                Play(state, 2, "f" .. cell)
                Answer(state)
            end
        end
        if state.phase == "play" and state.turn == 1 then
            local shot
            for c = 50, 99 do
                if not K.ShotAt(state, 1, c) then shot = c break end
            end
            Play(state, 1, "f" .. shot)
            Answer(state)
        end
    end
    Check(state.phase == "reveal" and state.winner == 2, "seat 2 should have sunk seat 1 first")
    Play(state, 1, K.AutoMove(state, 1))
    Play(state, 2, K.AutoMove(state, 2))
    Check(state.result.winner == 1 and state.result.reason == "mismatch" and state.result.flagged == 2,
        "the liar kept the win")
end)

Test("a hit claimed on empty water is caught too", function()
    local state = Started()
    Play(state, 1, "f0")
    Play(state, 2, "ah")
    while state.phase == "play" do
        local seat = state.turn
        local cell
        for c = 0, 99 do
            if not K.ShotAt(state, seat, c) then cell = c break end
        end
        Play(state, seat, "f" .. cell)
        Answer(state)
    end
    while not state.result do
        local seat = K.Turn(state)
        Play(state, seat, K.AutoMove(state, seat))
    end
    Check(state.bad[2], "a made-up hit passed the check")
end)

Test("a wreck placed where the piece wasn't is caught at the reveal", function()
    local state = Started(nil, nil, 6161)
    for _, cell in ipairs({ 65, 56 }) do
        Play(state, 1, "f" .. cell)
        Answer(state)
        Play(state, 2, "f" .. (90 + cell % 10))
        Answer(state)
    end
    Play(state, 1, "f66")
    Check(K.AutoMove(state, 2) == "as565h", "the honest answer names the piece and where it lay")
    Play(state, 2, "as556v")
    while state.phase == "play" do
        local seat = state.turn
        local cell
        for c = 0, 99 do
            if not K.ShotAt(state, seat, c) then cell = c break end
        end
        Play(state, seat, "f" .. cell)
        Answer(state)
    end
    while not state.result do
        local seat = K.Turn(state)
        Play(state, seat, K.AutoMove(state, seat))
    end
    Check(state.bad[2], "a wreck in the wrong place passed the check")
end)

Test("ready goes one player at a time, so moves never cross", function()
    local state = K.New(2, 1, 77, nil, "harbor")
    local secondReady = K.Commit(state, 2, "09v18v27v36v65h")
    Check(not K.Legal(state, 2, secondReady), "seat 2 could send Ready before seat 1")
    Check(not K.Automatic(state, 2), "seat 2's addon would send it out of turn")
    Play(state, 1, K.Commit(state, 1, LAYOUT_A))
    Check(K.Automatic(state, 2) and K.AutoMove(state, 2) == secondReady, "seat 2's waiting Ready doesn't go now")
    Check(K.Commit(state, 2, LAYOUT_A) == secondReady, "a second Commit replaced the locked layout")
end)

Test("answers can't be malformed or sink a piece twice", function()
    local state = Started()
    Play(state, 1, "f9")
    Check(not K.Legal(state, 2, "ax") and not K.Legal(state, 2, "am,m") and not K.Legal(state, 2, "as9")
        and not K.Legal(state, 2, "as1"), "bad answers")
    Check(not K.Legal(state, 2, "as509h"), "sank a piece whose other square was never hit")
    Play(state, 2, "ah")
    Play(state, 2, "f0")
    Answer(state)
    Play(state, 1, "f19")
    Play(state, 2, "ah")
    Play(state, 2, "f1")
    Answer(state)
    Play(state, 1, "f8")
    Check(not K.Legal(state, 2, "as509v"), "a wreck that doesn't cover the square that sank it")
    Check(not K.Legal(state, 2, "as407h"), "a wreck over a square never shot")
    Play(state, 2, "as508h")
    Play(state, 2, "f2")
    Answer(state)
    Play(state, 1, "f18")
    Check(not K.Legal(state, 2, "as518h"), "sank the same piece twice")
    Check(K.Legal(state, 2, "ah"), "a plain hit should still be fine")
end)

Test("save and load: whole games in both themes and every rule come back exactly", function()
    math.randomseed(5)
    for game = 1, 24 do
        local rules = { salvo = game % 2 == 0, mega = game % 3 == 0 }
        local state = K.New(2, 1 + game % 2, 1000 + game, nil, game % 2 == 0 and "siege" or "harbor", rules)
        local moves = 0
        while not state.result and moves < 400 do
            local seat = K.Turn(state)
            local move = K.Bot(state, seat, ({ "easy", "normal", "hard" })[game % 3 + 1])
            Play(state, seat, move)
            local text = K.Save(state)
            Check(K.Save(K.Load(text)) == text, "round trip broke: " .. text)
            Check(not text:find(":"), "a colon would break the message")
            if state.phase == "play" then
                local secret = K.Secret(state, 1)
                Check(not text:find(secret.layout, 1, true), "a hidden layout leaked into the shared game")
            end
            moves = moves + 1
        end
        Check(state.result and not state.result.flagged, "game " .. game .. " didn't end cleanly")
    end
    Check(K.Load("nonsense") == nil, "bad save")
end)

Test("Jester: a harder Jester needs fewer shots", function()
    math.randomseed(9)
    local function Average(level)
        local total = 0
        for game = 1, 12 do
            local state = K.New(2, 1, 5000 + game, nil, "harbor", { salvo = false, mega = false })
            Play(state, 1, K.Bot(state, 1, level))
            Play(state, 2, K.Bot(state, 2, level))
            local shots = 0
            while state.phase == "play" do
                if state.pending then
                    Answer(state)
                elseif state.turn == 1 then
                    Play(state, 1, K.Bot(state, 1, level))
                    shots = shots + 1
                else
                    state.turn = 1
                end
            end
            total = total + shots
        end
        return total / 12
    end
    local easy, hard = Average("easy"), Average("hard")
    Check(hard < easy - 10, string.format("hard %.1f shots vs easy %.1f", hard, easy))
end)

local function TgaSize(path)
    local file = io.open(path, "rb")
    if not file then return nil end
    local header = file:read(18)
    file:close()
    local function Word(at) return header:byte(at) + header:byte(at + 1) * 256 end
    return Word(13), Word(15)
end

Test("every piece, wreck, ground and mark has its art, at sizes WoW can load", function()
    local media = "media/kablammo/"
    local wanted = {}
    for mode, names in pairs(K.ART) do
        Check(#names == #K.FLEET and #K.PIECES[mode] == #K.FLEET, mode .. " doesn't name every piece")
        for _, name in ipairs(names) do
            for _, suffix in ipairs({ "", "-up", "-wreck", "-wreck-up" }) do
                local w, h = TgaSize(media .. name .. suffix .. ".tga")
                local up = suffix:find("up$") ~= nil
                Check(w == (up and 64 or 512) and h == (up and 512 or 64),
                    name .. suffix .. " is missing or the wrong size: " .. tostring(w) .. "x" .. tostring(h))
                wanted[name .. suffix .. ".tga"] = true
            end
        end
        local w, h = TgaSize(media .. "ground-" .. mode .. ".tga")
        Check(w == 512 and h == 512, "ground-" .. mode .. " is missing or the wrong size")
        wanted["ground-" .. mode .. ".tga"] = true
    end
    for name, size in pairs({ splash = 64, crater = 64, fire = 64, flames = 256, ["mega-bomb"] = 64, shot = 32 }) do
        local w, h = TgaSize(media .. name .. ".tga")
        Check(w == size and h == size, name .. " is missing or the wrong size")
        wanted[name .. ".tga"] = true
    end
    local listing = io.popen("ls " .. media)
    for file in listing:lines() do
        Check(wanted[file], "media/kablammo has a file nothing uses: " .. file)
    end
    listing:close()
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
