local _, ns = ...

-- Built-in game sounds, looked up by name so a sound Forever lacks is simply skipped.
-- The first name that exists on the client is used for each moment.
local CANDIDATES = {
    drop = { "IG_MAINMENU_OPTION_CHECKBOX_ON", "U_CHAT_SCROLL_BUTTON" },
    move = { "IG_MAINMENU_OPTION_CHECKBOX_OFF", "U_CHAT_SCROLL_BUTTON" },
    turn = { "MAP_PING", "TELL_MESSAGE" },
    win = { "UI_EPICLOOT_TOAST", "LEVELUPSOUND", "READY_CHECK" },
    lose = { "IG_QUEST_FAILED", "IG_QUEST_LOG_ABANDON_QUEST" },
}
local ORDER = { "drop", "move", "turn", "win", "lose" }

local function Find(moment)
    for _, name in ipairs(CANDIDATES[moment] or {}) do
        local id = SOUNDKIT and SOUNDKIT[name]
        if id then
            return id, name
        end
    end
end

function ns.SoundsOn()
    return not (ns.db and ns.db.gameSounds == false)
end

function ns.GameSound(moment)
    if not ns.SoundsOn() or not PlaySound then
        return
    end
    local id = Find(moment)
    if id then
        pcall(PlaySound, id, "SFX")
    end
end

-- Flavor and every game's gear menu share this one switch.
function ns.SetSoundsOn(on)
    ns.db.gameSounds = on and true or false
    ns.flavor.Refresh()
    ns.Notify("SOUNDS")
end

ns.flavor.Configure({
    toggles = {
        {
            label = "Game sounds",
            get = function() return ns.SoundsOn() end,
            set = ns.SetSoundsOn,
        },
    },
})

-- Plays every candidate one after another, so the best ones can be picked by ear.
local function Audition()
    local list = {}
    for _, moment in ipairs(ORDER) do
        for _, name in ipairs(CANDIDATES[moment]) do
            list[#list + 1] = { moment = moment, name = name }
        end
    end
    local index = 0
    local function Next()
        index = index + 1
        local entry = list[index]
        if not entry then
            ns.Print("That's all of them.")
            return
        end
        local id = SOUNDKIT and SOUNDKIT[entry.name]
        if id and PlaySound then
            pcall(PlaySound, id, "SFX")
            ns.Print(index .. ". " .. entry.moment .. ": " .. entry.name)
        else
            ns.Print(index .. ". " .. entry.moment .. ": " .. entry.name .. " (not on this client)")
        end
        C_Timer.After(2, Next)
    end
    Next()
end

ns.debugCommands.sounds = Audition
