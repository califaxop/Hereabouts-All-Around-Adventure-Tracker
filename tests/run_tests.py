#!/usr/bin/env python3
"""Hereabouts offline tests: python3 tests/run_tests.py  (needs: pip install lupa)

Loads the addon's files (in the toc's order) against a mock of the game client (tests/mock.lua)
and checks the logic: settings defaults and reset, session statistics, quest turn-in events, the
Questie set watcher, and the quest item buttons' association with their quests. What the real
client does is checked in game (DEVELOPMENT.md, "In-game checklist"), never claimed from these.
"""
import os, sys
from lupa.lua51 import LuaRuntime

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
FILES = [l.strip() for l in open(os.path.join(ROOT, 'Hereabouts.toc')) if l.strip().endswith('.lua') and not l.startswith('#')]
VERSION = [l.split(':', 1)[1].strip() for l in open(os.path.join(ROOT, 'Hereabouts.toc')) if l.startswith('## Version:')][0]


def load(saved=None, start=True):
    L = LuaRuntime()
    L.globals().TOC_VERSION = VERSION
    L.execute(open(os.path.join(HERE, 'mock.lua')).read())
    if saved:
        L.execute(saved)
    ns = L.eval('{}')
    run = L.eval('function(src, n, ns) return assert(loadstring(src, "@" .. n))("Hereabouts", ns) end')
    for f in FILES:
        run(open(os.path.join(ROOT, f)).read(), f, ns)
    L.globals().NS = ns
    if start:
        L.execute('MOCK.Fire("ADDON_LOADED", "Hereabouts"); MOCK.Fire("PLAYER_LOGIN"); MOCK.Fire("PLAYER_ENTERING_WORLD", true, false); MOCK.RunTimers()')
    return L


failures, count = [], 0


def test(name, saved=None):
    def wrap(fn):
        global count
        count += 1
        try:
            L = load(saved)
            L.execute(fn.__doc__)
            print('ok   ', name)
        except Exception as e:  # noqa
            failures.append(name); print('FAIL ', name, '\n     ', str(e).replace('\n', '\n      '))
        return fn
    return wrap


@test("loads: every file runs against the mock, settings are set up")
def _():
    """
    assert(NS.db and NS.db.maxQuests == 8, "settings loaded")
    """


# ---------------------------------------------------------------------------------------------
# B. Settings defaults and reset
# ---------------------------------------------------------------------------------------------
@test("defaults: changing a table setting leaves the default alone; reset restores every nested default")
def _():
    """
    local db, D = NS.db, NS.DEFAULTS
    assert(db.sessionStats ~= D.sessionStats and db.hideInCombat ~= D.hideInCombat, "copies, not the defaults")
    db.hideInInstance.quests = true; db.hideInCombat.pickup = true
    db.sessionStats.xph = nil; db.sessionStats.xp = true
    assert(D.hideInInstance.quests == nil and D.hideInCombat.pickup == nil, "1.6.1: the defaults changed with them")
    assert(D.sessionStats.xph == true and D.sessionStats.xp == nil)
    db.pos = { "TOPLEFT", 10, -20 }; db.ignoredQuests[123] = { name = "x", level = 5 }
    db.maxQuests = 3
    NS.ResetDB()
    db = NS.db
    assert(db.hideInInstance.quests == nil and db.hideInCombat.pickup == nil, "hide settings back to none")
    assert(db.sessionStats.xph == true and db.sessionStats.gph == true and db.sessionStats.xp == nil)
    assert(db.maxQuests == 8)
    assert(db.pos and db.pos[2] == 10 and db.ignoredQuests[123], "position and ignored quests kept")
    -- a nested default added later is copied too
    D.futureThing = { a = { b = 1 } }
    NS.ResetDB()
    NS.db.futureThing.a.b = 2
    assert(D.futureThing.a.b == 1, "nested deep copy")
    """

SAVED_OLD_SETTINGS = '''
HereaboutsDB = { maxQuests = 5, sessionStats = { xph = true }, borderVersion = 2, borderColor = { 1, 0, 0 } }
'''

@test("defaults: saved settings stay as they are (a missing stat stays off); missing ones are filled", saved=SAVED_OLD_SETTINGS)
def _():
    """
    local db = NS.db
    assert(db.maxQuests == 5 and db.sessionStats.xph == true and db.sessionStats.ttl == nil, "the player's own table untouched")
    assert(db.borderColor == nil and db.borderVersion == nil, "2.1.0: the border colour setting removed")
    assert(db.hideInCombat and next(db.hideInCombat) == nil and db.hideInCombat ~= NS.DEFAULTS.hideInCombat, "filled with a copy")
    """

# ---------------------------------------------------------------------------------------------
# A. Quest turn-in: XP, not money
# ---------------------------------------------------------------------------------------------
@test("turn-in: QUEST_TURNED_IN (questID, xpReward, moneyReward) counts the XP, never the money")
def _():
    """
    MOCK.xp, MOCK.xpMax = 0, 10000
    NS.Session.Reset()
    MOCK.Fire("QUEST_TURNED_IN", 123, 1000, 2500)
    local v = NS.Session.Values()
    assert(v.quests:find("1 quest", 1, true), v.quests)
    assert(v.quests:find("~10 to level", 1, true), "10000 left / 1000 XP a quest (the money would give ~4): " .. v.quests)
    MOCK.Fire("QUEST_TURNED_IN", 124, 3000, 7)
    v = NS.Session.Values()
    assert(v.quests:find("~5 to level", 1, true), "average 2000 XP: " .. v.quests)
    MOCK.Fire("QUEST_TURNED_IN", 125, 0, 9999)   -- a quest with no XP: counted, adds no XP
    v = NS.Session.Values()
    assert(v.quests:find("3 quests", 1, true) and v.quests:find("~8 to level", 1, true), v.quests)
    """

# ---------------------------------------------------------------------------------------------
# H. Session statistics
# ---------------------------------------------------------------------------------------------
@test("session (2.4.0): right-clicking a session bar asks first; No keeps the session, Yes resets it")
def _():
    """
    local shown
    StaticPopupDialogs = {}
    StaticPopup_Show = function(name) shown = name end
    MOCK.xp, MOCK.xpMax = 0, 10000
    NS.Session.Reset()
    MOCK.Fire("QUEST_TURNED_IN", 123, 1000, 0)
    assert(NS.Session.Values().quests:find("1 quest", 1, true))
    NS.Session.Paint()
    local bar = NS.Session.bars[1]
    assert(bar and bar._scripts.OnMouseUp, "a session bar")
    bar._scripts.OnMouseUp(bar, "RightButton")
    local d = StaticPopupDialogs[shown or ""]
    assert(d and d.text == "Do you want to reset your current session stats?", "asked: " .. tostring(shown))
    assert(d.button1 and d.button2, "Yes / No")
    -- No (the dialog closes, OnAccept isn't called): nothing reset
    assert(NS.Session.Values().quests:find("1 quest", 1, true), "No: kept")
    -- Yes
    d.OnAccept()
    assert(not NS.Session.Values().quests:find("1 quest", 1, true), "Yes: reset")
    -- a left click doesn't ask
    shown = nil; bar._scripts.OnMouseUp(bar, "LeftButton"); assert(shown == nil)
    StaticPopupDialogs, StaticPopup_Show = nil, nil
    """

@test("session: XP across one level-up is exact; several at once is marked approximate")
def _():
    """
    local S = NS.Session
    local d, short = S.Gain(800, 1000, 20, 150, 21); assert(d == 350 and not short, "200 to finish + 150")
    d, short = S.Gain(800, 1000, 20, 150, 22); assert(d == 350 and short, "the level in between isn't known")
    d, short = S.Gain(500, 1000, 20, 400, 20); assert(d == 0 and not short, "XP never goes down as a gain")
    d = S.Gain(500, 1000, 21, 600, 20); assert(d == 0, "a lower level: nothing counted")
    MOCK.level, MOCK.xp, MOCK.xpMax = 20, 800, 1000
    S.Reset()
    MOCK.level, MOCK.xp, MOCK.xpMax = 21, 150, 1100; MOCK.Fire("PLAYER_XP_UPDATE", "player")
    local v = S.Values(); assert(v.xp == "350 XP" and not v.approx, v.xp)
    MOCK.level, MOCK.xp, MOCK.xpMax = 23, 50, 1300; MOCK.Fire("PLAYER_XP_UPDATE", "player")
    v = S.Values(); assert(v.xp == "~1350 XP" and v.approx, "350, then 950 + 50 with the level in between unknown: " .. v.xp)
    """

@test("session: a /reload carries it on; bad or old saved data starts afresh (never half-restored)")
def _():
    """
    local S = NS.Session
    MOCK.xp, MOCK.money = 300, 5000
    S.Reset()
    MOCK.xp = 500; MOCK.Fire("PLAYER_XP_UPDATE", "player")
    MOCK.money = 6000; MOCK.Fire("PLAYER_MONEY")
    MOCK.Fire("QUEST_TURNED_IN", 1, 150, 10)
    MOCK.now = MOCK.now + 600
    MOCK.Fire("PLAYER_LOGOUT")
    local saved = HereaboutsCharDB.session
    assert(saved.gained == 200 and saved.earned == 1000 and saved.questXP == 150, "saved")
    -- the reload: a moment later, a little more XP during the loading screen
    MOCK.clock = MOCK.clock + 5; MOCK.xp = 520
    assert(S.Restore() == true)
    local v = S.Values()
    assert(v.xp == "220 XP" and v.gold:find("10s", 1, true), v.xp .. " " .. v.gold)
    -- bad saved data
    for _, bad in ipairs({ { elapsed = -5 }, { elapsed = 0/0 }, { elapsed = 60, gained = "lots" },
                           { elapsed = 60, lastLevel = 20.5 }, { elapsed = 60, earned = math.huge }, "nonsense" }) do
      HereaboutsCharDB.session = bad
      if type(bad) == "table" then bad.savedAt = MOCK.clock end
      assert(S.Restore() == false, "refused")
      if type(bad) == "table" then assert(S.restoreNote and S.restoreNote:find("bad"), tostring(S.restoreNote)) end
    end
    HereaboutsCharDB.session = { elapsed = 60, savedAt = MOCK.clock - 3600, gained = 10 }
    assert(S.Restore() == false, "an hour old: a real login, not a reload")
    """

@test("session: gold gained counts money in only; labels say so")
def _():
    """
    local S = NS.Session
    MOCK.money = 10000; S.Reset()
    MOCK.money = 15000; MOCK.Fire("PLAYER_MONEY")
    MOCK.money = 2000; MOCK.Fire("PLAYER_MONEY")     -- spent
    MOCK.money = 2500; MOCK.Fire("PLAYER_MONEY")
    assert(S.Values().gold == "+55s 0c", S.Values().gold)
    local labels = {}
    for _, st in ipairs(S.STATS) do labels[st[1]] = st[2] end
    assert(labels.gph == "Gold: per hour and gained" and labels.xph == "XP: per hour and time to level" and labels.gold == nil)
    """

# ---------------------------------------------------------------------------------------------
# D. Questie set watcher
# ---------------------------------------------------------------------------------------------
@test("questie: the set watcher tells every different set apart ({1,4} vs {2,3}), no false changes")
def _():
    """
    local Q = NS.Questie
    local snap = Q.Snapshot({ [1] = true, [4] = true })
    assert(not Q.SameSet({ [2] = true, [3] = true }, snap), "same count and sum, different quests")
    assert(Q.SameSet({ [4] = true, [1] = true }, snap), "the same set")
    assert(not Q.SameSet({ [1] = true }, snap) and not Q.SameSet({ [1] = true, [4] = true, [5] = true }, snap))
    assert(not Q.SameSet({}, nil), "nothing seen yet: a change")
    assert(Q.SameSet({}, Q.Snapshot({})))
    """

# ---------------------------------------------------------------------------------------------
# C. Quest item buttons
# ---------------------------------------------------------------------------------------------
@test("item buttons: each knows its quest; in combat a changed list marks it stale, never moves it")
def _():
    """
    local QI = NS.QuestItems
    local function Row(top) local r = MOCK.obj(); r._left, r._top = 100, top; return r end
    local rowA, rowB = Row(500), Row(470)
    QI.Update({ { itemID = 11, title = "A", questID = 1, row = rowA }, { itemID = 22, title = "B", questID = 2, row = rowB } })
    local b1, b2 = QI.buttons[1], QI.buttons[2]
    assert(b1.questID == 1 and b2.questID == 2 and b1._attr.item == "item:11" and b2._attr.item == "item:22")
    assert(b1.at.y == 492 and not b1.stale, "centred on its row (500 to 484): " .. tostring(b1.at.y))
    MOCK.combat = true
    -- the same layout again (a redraw in combat): nothing stale
    QI.Update({ { itemID = 11, title = "A", questID = 1, row = Row(500) }, { itemID = 22, title = "B", questID = 2, row = Row(470) } })
    assert(not b1.stale and not b2.stale and b1._alpha == 1)
    -- quest A turned in during the fight: B's row moves up to where A was
    QI.Update({ { itemID = 22, title = "B", questID = 2, row = Row(500) } })
    assert(b1.stale and b2.stale, "A gone, B moved: both stale")
    assert(b1._alpha == 0.3 and b1._attr.item == "item:11" and b1.questID == 1, "dimmed, still A's item (nothing protected changed)")
    assert(b2._attr.item == "item:22", "B's button wasn't given A's place or item")
    -- combat ends: placed again for the new list
    MOCK.combat = false
    MOCK.Fire("PLAYER_REGEN_ENABLED")
    assert(b1.questID == 2 and b1._attr.item == "item:22" and not b1.stale and b1._alpha == 1, "B's item at the top")
    assert(not b2._shown and b2.questID == nil, "the second button hidden")
    """

@test("item buttons: an item used up, a quest abandoned or a scroll in combat: stale, then fixed after")
def _():
    """
    local QI = NS.QuestItems
    local function Row(top, shown) local r = MOCK.obj(); r._left, r._top = 100, top; if shown == false then r._shown = false end; return r end
    QI.Update({ { itemID = 11, title = "A", questID = 1, row = Row(500) } })
    local b = QI.buttons[1]
    MOCK.combat = true
    QI.Update({ { itemID = 11, title = "A", questID = 1, row = Row(500, false) } })  -- scrolled out of view
    assert(b.stale, "its row isn't visible")
    QI.Update({ { itemID = 11, title = "A", questID = 1, row = Row(500) } })        -- scrolled back
    assert(not b.stale and b._alpha == 1, "back beside its quest")
    QI.Update({})                                                                    -- abandoned
    assert(b.stale and b._shown, "still shown (can't hide in combat), marked")
    MOCK.combat = false; MOCK.Fire("PLAYER_REGEN_ENABLED")
    assert(not b._shown, "hidden once combat ends")
    """

@test("item buttons: centred on the quest's whole entry (its title to its last line), with a border")
def _():
    """
    local QI = NS.QuestItems
    local title = MOCK.obj(); title._left, title._top, title._h = 100, 500, 16
    local last = MOCK.obj(); last._left, last._top, last._h = 110, 460, 14      -- its last objective line
    QI.Update({ { itemID = 11, title = "A", questID = 1, row = title, last = last } })
    local b = QI.buttons[1]
    assert(b.at.y == (500 + 446) / 2, "the entry's middle: " .. tostring(b.at.y))
    assert(b._points[1] == "RIGHT", "its right edge beside the entry, centred: " .. tostring(b._points[1]))
    assert(b.ring, "a bronze line inside its dark outline")
    """

@test("item buttons: only beside quest rows wholly inside the list's visible part (never over the pinned bar or the minimap)")
def _():
    """
    local QI = NS.QuestItems
    local function Row(top) local r = MOCK.obj(); r._left, r._top, r._h = 100, top, 16; return r end
    local view = NS.TrackerView
    NS.TrackerView = function() return 480, 100 end      -- the visible part: 480 down to 100
    QI.Update({ { itemID = 11, title = "A", questID = 1, row = Row(700) },   -- scrolled far up (by the minimap)
                { itemID = 22, title = "B", questID = 2, row = Row(486) },   -- half under the bar
                { itemID = 33, title = "C", questID = 3, row = Row(470) } }) -- wholly in view
    local shown = {}
    for _, b in pairs(QI.buttons) do if b._shown then shown[#shown + 1] = b.questID end end
    assert(#shown == 1 and shown[1] == 3, "only C: " .. table.concat(shown, ","))
    NS.TrackerView = view
    """

# ---------------------------------------------------------------------------------------------
# Diagnostics
# ---------------------------------------------------------------------------------------------
@test("diagnostics: an error is printed once, counted after; /hab status and /hab errors report")
def _():
    """
    PRINTS = {}
    NS.NoteError("drawing the list", "boom"); NS.NoteError("drawing the list", "boom")
    assert(#PRINTS == 1 and NS.errors[1].n == 2, "printed once, counted twice")
    PRINTS = {}
    SlashCmdList.XPPLANNER("status")
    local all = table.concat(PRINTS, " / ")
    assert(all:find("Questie (off): Not installed", 1, true) and all:find("quest item buttons: 0 shown") and all:find("errors caught: 1"), all)
    PRINTS = {}; SlashCmdList.XPPLANNER("errors")
    assert(PRINTS[1]:find("drawing the list %(x2%): boom"), PRINTS[1])
    """


# ---------------------------------------------------------------------------------------------
# Milestone 2: quest location, objectives, combat focus
# ---------------------------------------------------------------------------------------------
@test("location: one rule over every source; Questie here beats the game's elsewhere; unknown stays unknown")
def _():
    """
    local D = NS.LocationDecide
    local here, why, src = D({ instance = { here = true, why = "in this dungeon" }, game = { here = false, where = "Westfall" } })
    assert(here == true and src == "game", "a dungeon's quest")
    here, why, src = D({ game = { here = true, where = "Elwynn Forest" } }); assert(here and src == "game" and why:find("Elwynn"))
    here, why, src = D({ onMap = true }); assert(here and src == "game")
    here, why, src = D({ game = { here = false, where = "Westfall" }, questie = { maps = { [1429] = "objective: Kobold (mob/NPC)" }, here = "objective: Kobold (mob/NPC)" } })
    assert(here == true and src == "questie" and why:find("Kobold"), "a quest over two zones: what's left is here (1.7.0: elsewhere)")
    here, why, src = D({ game = { here = false, where = "Westfall" } }); assert(here == false and src == "game" and why:find("Westfall"))
    here, why, src = D({ questie = { maps = { [1436] = "x" } } }); assert(here == false and src == "questie")
    here, why, src = D({ questie = { maps = {} }, heading = { text = "Elwynn Forest", zone = "Elwynn Forest" } })
    assert(here == true and src == "text", "Questie can't place what's left: the heading decides (1.7.0: elsewhere)")
    here, why, src = D({ heading = { text = "Westfall", zone = "Elwynn Forest" } }); assert(here == false and src == "text")
    here, why, src = D({ questie = { maps = {} } })
    assert(here == nil and src == "none" and why:find("Questie knows the quest"), "nothing places it: unknown, not elsewhere")
    here = D({}); assert(here == nil)
    """

@test("location: with 'only this zone' on, a quest no source can place stays listed; one placed elsewhere doesn't")
def _():
    """
    NS.db.activeZoneOnly = true
    NS.Questie.GameQuestZone = function() return nil end
    NS.Questie.ActiveQuestMaps = function() return nil end
    local quests = {
      { questID = 1, title = "Nowhere", level = 20, xp = 100, complete = false, objectives = {}, zone = nil },
      { questID = 2, title = "Over There", level = 20, xp = 100, complete = false, objectives = {}, zone = "Westfall" },
      { questID = 3, title = "Right Here", level = 20, xp = 100, complete = false, objectives = {}, zone = "Elwynn Forest" },
    }
    local s = NS.BuildSuggestions(quests)
    local shown = {}
    for _, q in ipairs(s.quests) do shown[q.title] = true end
    assert(shown["Nowhere"] and shown["Right Here"] and not shown["Over There"], "unknown listed, elsewhere not")
    assert(s.questsElsewhere == 1, tostring(s.questsElsewhere))
    """

@test("objectives: a name matches a finished objective exactly, never by part of it")
def _():
    """
    local keys = { [NS.ObjectiveKey("Wolf Pelt: 5/5")] = true, [NS.ObjectiveKey("Kobold Vermin slain: 10/10")] = true }
    assert(not NS.ObjectiveMatches("Wolf", keys), "Wolf isn't Wolf Pelt (1.7.0: it was)")
    assert(NS.ObjectiveMatches("Wolf Pelt", keys) and NS.ObjectiveMatches("kobold vermin", keys))
    assert(not NS.ObjectiveMatches("Kobold", keys) and not NS.ObjectiveMatches("", keys) and not NS.ObjectiveMatches(nil, keys))
    assert(NS.ObjectiveKey("1/8 Tumbled Crystal") == NS.ObjectiveKey("Tumbled Crystal: 1/8"))
    """

@test("combat focus: the fingerprint holds each quest's objectives (any order), not who you're fighting")
def _():
    """
    local a = NS.FocusKey({ ["Q1"] = { ["wolf"] = true, ["bear"] = true }, ["Q2"] = {} })
    local b = NS.FocusKey({ ["Q2"] = {}, ["Q1"] = { ["bear"] = true, ["wolf"] = true } })
    assert(a == b, "order doesn't matter")
    assert(NS.FocusKey({ ["Q1"] = { ["wolf"] = true } }) ~= a, "an objective changed: a new key (1.7.0: titles only, the same key)")
    assert(NS.FocusKey(nil) == "")
    """

@test("combat focus: enemies counted one by one; the threat API or the threat text, either is enough")
def _():
    """
    MOCK.combat = true
    local T = { title = 17, player = 18, obj = 8 }
    Enum = { TooltipDataLineType = { QuestTitle = T.title, QuestPlayer = T.player, QuestObjective = T.obj } }
    local tips = {}
    C_TooltipInfo = { GetUnit = function(u) return tips[u] end }
    local function mob(name, threatLine)
      local lines = { { leftText = name, type = 0 }, { leftText = "Wolf Hunt", type = T.title }, { leftText = "2/8 Wolf", type = T.obj } }
      if threatLine then lines[#lines + 1] = { leftText = "100% Threat", type = 0 } end
      return { lines = lines }
    end
    local plates = {}
    C_NamePlate = { GetNamePlates = function() return plates end }
    local onList = {}
    UnitThreatSituation = function(_, u) return onList[u] end
    tips["nameplate1"], tips["nameplate2"] = mob("Wolf", true), mob("Wolf", false)
    plates = { { namePlateUnitToken = "nameplate1" }, { namePlateUnitToken = "nameplate2" } }
    onList["nameplate2"] = 1
    local titles, label, how = NS.CombatQuests()
    assert(titles and titles["Wolf Hunt"]["wolf"], "the quest and its objective")
    assert(label == "Wolf x2", "two of one kind: " .. tostring(label))
    assert(how:find("threat API") and how:find("threat text"), how)
    tips["nameplate3"] = mob("Bear", true); plates[3] = { namePlateUnitToken = "nameplate3" }
    local _, label2 = NS.CombatQuests(); assert(label2 == "3 enemies", tostring(label2))
    onList["nameplate2"] = nil
    local _, label3 = NS.CombatQuests(); assert(label3 == "2 enemies", "not fighting you: left out: " .. tostring(label3))
    local report = table.concat(NS.CombatFocusReport(), " / ")
    assert(report:find("fighting 2 enemies") and report:find("Wolf Hunt: wolf"), report)
    """

@test("ranking: the focused quest first; by level when sorting by level, else finished then XP")
def _():
    """
    NS.db.activeZoneOnly = false
    local function Q(id, level, xp, extra) local q = { questID = id, title = "Q" .. id, level = level, xp = xp, complete = false, objectives = {} }
      for k, v in pairs(extra or {}) do q[k] = v end; return q end
    local list = { Q(1, 18, 500), Q(2, 21, 100), Q(3, 19, 900, { complete = true }), Q(4, 15, 50, { focused = true }) }
    NS.db.sortByLevel = true
    local s = NS.BuildSuggestions(list)
    local order = {}
    for i, q in ipairs(s.quests) do order[i] = q.questID end
    assert(table.concat(order, ",") == "4,2,1", "focused, then by level (the finished one is in Turn In): " .. table.concat(order, ","))
    NS.db.sortByLevel = false; NS.db.showTurnIn = false
    s = NS.BuildSuggestions({ Q(1, 18, 500), Q(2, 21, 100), Q(3, 19, 900, { complete = true }) })
    order = {}
    for i, q in ipairs(s.quests) do order[i] = q.questID end
    assert(table.concat(order, ",") == "3,1,2", "finished first, then XP: " .. table.concat(order, ","))
    """


# ---------------------------------------------------------------------------------------------
# Milestone 3: integrations
# ---------------------------------------------------------------------------------------------
@test("questie: its modules behind one boundary; nothing written into its tables; missing parts reported")
def _():
    """
    -- a Questie with its database and available set, a broken quest log and no map markers
    local QA = { __availableQuests = { [101] = true }, CalculateAndDrawAll = function() end }
    local QDB = { IsDoable = function() return true end,
      GetQuest = function(id) return { name = "Quest " .. id, level = 20, zoneOrSort = 12, Starts = {} } end,
      QuestPointers = {}, QueryNPCSingle = function() return nil end, QueryObjectSingle = function() return nil end,
      QueryQuestSingle = function() return nil end }
    local MODULES = { QuestieDB = QDB, QuestXP = { GetQuestLogRewardXP = function() return 500 end }, AvailableQuests = QA,
      QuestiePlayer = { currentQuestlog = "not a table" }, QuestieMap = {} }
    QuestieLoader = { ImportModule = function(_, name) return MODULES[name] end }
    Questie = { API = { RegisterOnReady = function(fn) fn() end } }
    local before = {}
    for k in pairs(QA) do before[k] = true end
    assert(NS.Questie.Init() and NS.Questie.Available(), "bound")
    MOCK.RunTimers()
    for k in pairs(QA) do assert(before[k], "wrote " .. tostring(k) .. " into Questie's module (1.8.0: xppHooked)") end
    assert(NS.Questie.Count() == 1, "the available set scanned: " .. NS.Questie.Count())
    local caps = {}
    for _, c in ipairs(NS.Questie.Capabilities()) do caps[c[1]] = c[2] end
    assert(caps["database"] and caps["available set"] and caps["quest XP"], "there")
    assert(not caps["its quest log"] and not caps["its map markers"] and not caps["zones"], "reported missing")
    local maps = NS.Questie.ActiveQuestMaps(101, false, {})   -- the broken quest log: no error
    local st = NS.Integrations()[1]
    assert(st[1] == "Questie" and st[2] == "partial" and st[3]:find("Missing: zones.", 1, true), "only zones (its quest log and markers are optional): " .. st[3])
    PRINTS = {}; NS.Questie.Diagnose(print)
    assert(table.concat(PRINTS, " "):find("its map markers.-not available"), table.concat(PRINTS, " / "))
    """

@test("what's training: a changed API empties only the Training section; the rest of the list is built")
def _():
    """
    WT_API = { IsReady = function() return true end }   -- no GetSpells, no Status
    local T = NS.Training
    assert(T.Ready() and #T.List(10) == 0, "no spells, no error")
    WT_API.IsReady = function() error("changed") end
    assert(T.Ready() == false, "an error is 'not ready'")
    local s = NS.BuildSuggestions({})
    assert(s and s.training, "the list is built")
    WT_API = { IsReady = function() return true end, GetSpells = function() return {} end, Status = {} }
    local miss = {}
    for _, c in ipairs(T.Capabilities()) do if not c[2] then miss[#miss + 1] = c[1] end end
    assert(table.concat(miss, ",") == "trainers,pet abilities,updates", table.concat(miss, ","))
    """

@test("tracker replacement: the tracker's parent and own alpha come back; an unreadable EllesmereUI setting isn't 'on'")
def _():
    """
    local f = MOCK.obj("ObjectiveTrackerFrame")
    f._parent = UIParent; f._alpha = 0.6
    f.SetParent = function(self, p) if MOCK.combat then error("blocked") end self._parent = p end
    f.GetParent = function(self) return self._parent end
    NS.db.replaceTracker = true; NS.ApplyReplace()
    assert(f._parent ~= UIParent and f._alpha == 0, "hidden away")
    NS.db.replaceTracker = false; NS.ApplyReplace()
    assert(f._parent == UIParent and f._alpha == 0.6, "its own alpha back (1.8.0: 1): " .. tostring(f._alpha))
    -- in combat: nothing moves until it ends
    NS.db.replaceTracker = true; MOCK.combat = true; NS.ApplyReplace()
    assert(f._parent == UIParent, "not in combat")
    MOCK.combat = false; MOCK.Fire("PLAYER_REGEN_ENABLED")
    assert(f._parent ~= UIParent and f._alpha == 0, "after combat")
    -- EllesmereUI's tracker setting
    _G._EQT_SetSuppressed = function() end
    EllesmereUIQuestTracker = { Cfg = function() error("changed") end }
    assert(NS.EUITrackerOn() == nil, "can't tell (1.8.0: true)")
    EllesmereUIQuestTracker.Cfg = function() return false end; assert(NS.EUITrackerOn() == false)
    EllesmereUIQuestTracker.Cfg = function() return true end; assert(NS.EUITrackerOn() == true)
    -- first login with an unreadable setting: replacing isn't switched on by itself
    EllesmereUIQuestTracker.Cfg = function() error("changed") end
    NS.db.replaceTracker = false; NS.db.trackerOffered = nil
    MOCK.Fire("PLAYER_ENTERING_WORLD", true, false)
    assert(NS.db.replaceTracker == false, "not switched on by an unreadable setting")
    """

@test("tomtom: one Hereabouts arrow at a time (the last one taken off first)")
def _():
    """
    local added, removed, uid = {}, {}, 0
    TomTom = { AddWaypoint = function(_, m, x, y, o) uid = uid + 1; added[#added + 1] = uid; return uid end,
      RemoveWaypoint = function(_, u) removed[#removed + 1] = u end }
    C_Map.SetUserWaypoint = nil
    NS.SetWaypoint({ map = 1429, x = 0.4, y = 0.5 }, "A")
    NS.SetWaypoint({ map = 1429, x = 0.6, y = 0.5 }, "B")
    assert(#added == 2 and #removed == 1 and removed[1] == 1, "the first arrow removed before the second")
    local tt
    for _, it in ipairs(NS.Integrations()) do if it[1] == "TomTom" then tt = it end end
    assert(tt[2] == "on", tt[2])
    """


# ---------------------------------------------------------------------------------------------
# Milestone 4: the location model
# ---------------------------------------------------------------------------------------------
WORLD = """
-- a world: each map is a 1000 x 1000 yard square on continent 1, placed side by side by map ID
CreateVector2D = function(x, y) return { x = x, y = y } end
C_Map.GetWorldPosFromMapPos = function(map, v)
  if map == 999 then return 2, { x = v.x * 1000, y = v.y * 1000 } end   -- another continent
  return 1, { x = (map % 100) * 1000 + v.x * 1000, y = v.y * 1000 }
end
C_Map.GetPlayerMapPosition = function() return { GetXY = function() return MOCK.px or 0.5, MOCK.py or 0.5 end } end
"""

@test("locations: checked map IDs and points; Questie's 0-100 spawns become 0-1; no point means somewhere on the map")
def _():
    """
    local L = NS.Locations
    assert(L.New("giver", 0, 0.5, 0.5) == nil and L.New("giver", 12.5) == nil and L.New("bogus", 1429) == nil)
    local a = L.New("giver", 1429, 0.5, 0.5, "Marshal Dughan"); assert(a.map == 1429 and a.x == 0.5 and a.source == "questie")
    local b = L.New("giver", 1429, -0.01, -0.01); assert(b and b.x == nil, "an instance spawn: on the map, no point")
    local spawns = { [12] = { { 41.5, 65.9 }, { -1, -1 } }, [40] = { { -1, -1 } }, [77] = { { 10, 10 } } }
    local toMap = function(area) return ({ [12] = 1429, [40] = 1436 })[area] end
    local list = L.FromSpawns(spawns, "objective", "Kobold", toMap)
    table.sort(list, function(p, q) return p.map < q.map end)
    assert(#list == 2, "area 77 has no map: left out")
    assert(list[1].map == 1429 and math.abs(list[1].x - 0.415) < 1e-9 and math.abs(list[1].y - 0.659) < 1e-9)
    assert(list[2].map == 1436 and list[2].x == nil, "only an instance spawn: somewhere on that map")
    local many = {}
    for i = 1, 60 do many[i] = { i, 50 } end
    assert(#L.FromSpawns({ [12] = many }, "objective", "x", toMap) == L.MAX_POINTS, "capped per area")
    local maps = L.Maps(list); assert(maps[1429] == "Kobold" and maps[1436] == "Kobold")
    assert(#L.Filter(list, { giver = true }) == 0 and #L.Filter(list, { objective = true }) == 2)
    """

@test("locations: distances on one continent, the nearest point, and a nearest-next route", saved=WORLD)
def _():
    """
    local L = NS.Locations
    local from = { 1, 29500, 500 }                    -- on map 1429 (x 29000-30000), its middle
    local near = L.New("objective", 1429, 0.6, 0.5, "near")
    local far = L.New("objective", 1429, 0.9, 0.5, "far")
    local other = L.New("objective", 999, 0.5, 0.5, "another continent")
    local nopoint = L.New("objective", 1429, nil, nil, "somewhere")
    assert(math.abs(L.Yards(near, from) - 100) < 1e-6 and L.Yards(other, from) == nil and L.Yards(nopoint, from) == nil)
    local best, yd = L.Nearest({ far, other, nopoint, near }, from)
    assert(best == near and math.abs(yd - 100) < 1e-6)
    local first = L.Nearest({ other, nopoint }, from, 999); assert(first == other, "nothing measurable: the one on the preferred map")
    local route = L.Route({ far, other, near }, from)
    assert(route[1] == near and route[2] == far and route[3] == other, "nearest next; unmeasurable last")
    """

QUESTIE_WORLD = WORLD + """
QDATA = {
  npcs = { [1] = { name = "Grom", spawns = { [33] = { { 50, 50 } } } },
           [2] = { name = "Naga Explorer", spawns = { [33] = { { 60, 50 }, { 90, 50 } } } },
           [3] = { name = "Wolf", spawns = { [33] = { { 55, 50 } } } } },
  items = { [10] = { name = "Akiris Reed", npcDrops = { 2 } }, [11] = { name = "Old Map", npcDrops = { 3 } } },
  quests = { [500] = { name = "Kill and Gather", Starts = { NPC = { 1 } } },
             [501] = { name = "The Old Map", Starts = { Item = { 11 } } } },
  fields = { [500] = { objectives = { { { 3 } }, {}, { { 10 } } }, finishedBy = { { 1 } } } },
}
local function single(t) return function(id, key) local e = QDATA[t][id]; return e and e[key] end end
MODULES = {
  QuestieDB = { IsDoable = function() return true end, QuestPointers = {},
    GetQuest = function(id) return QDATA.quests[id] end,
    QueryNPCSingle = single("npcs"), QueryObjectSingle = function() return nil end, QueryItemSingle = single("items"),
    QueryQuestSingle = function(id, key) local f = QDATA.fields[id]; return f and f[key] end },
  QuestXP = { GetQuestLogRewardXP = function() return 100 end },
  ZoneDB = { GetUiMapIdByAreaId = function(_, area) return area == 33 and 1434 or nil end },
  AvailableQuests = { __availableQuests = { [501] = true } },
}
QuestieLoader = { ImportModule = function(_, name) return MODULES[name] end }
Questie = { API = { RegisterOnReady = function(fn) fn() end } }
"""

@test("locations from Questie: givers, item starts, objectives, turn-ins; Show on Map for an item-started quest", saved=QUESTIE_WORLD)
def _():
    """
    NS.Questie.Init(); MOCK.RunTimers()
    local L = NS.Locations
    local all = NS.Questie.QuestLocations(500)
    local n = {}
    for _, l in ipairs(all) do n[l.kind] = (n[l.kind] or 0) + 1 end
    assert(n.giver == 1 and n.turnin == 1 and n.objective == 3, "giver, turn-in, wolf + 2 naga spawns (the reed)")
    -- an item-started quest: where its item drops (1.9.0: no location)
    local loc = NS.Questie.Location(501)
    assert(loc and loc.kind == "itemsource" and loc.label:find("starts from Old Map: Wolf", 1, true), loc and loc.label)
    NS.db.pickupZoneOnly = false
    local c
    for _, x in ipairs((NS.Questie.Ranked(10))) do if x.id == 501 then c = x end end
    assert(c and c.starter == "Starts from Old Map", tostring(c and c.starter))
    """

@test("active quests: places left exclude finished objectives; the waypoint goes to the nearest", saved=QUESTIE_WORLD)
def _():
    """
    NS.Questie.Init(); MOCK.RunTimers()
    MOCK.quests = { { questID = 500, title = "Kill and Gather", level = 40 } }
    local objs = { { text = "Wolf slain: 5/5", finished = true }, { text = "Akiris Reed: 2/10", finished = false } }
    C_QuestLog.GetQuestObjectives = function() return objs end
    local left = NS.QuestPlaces(500)
    for _, l in ipairs(left) do assert(l.name == "Akiris Reed", "the wolf is done: " .. tostring(l.name)) end
    assert(#left == 2, "both naga spawns")
    local set
    NS.SetWaypoint = function(l) set = l; return true end
    C_Map.GetBestMapForUnit = function() return 1434 end   -- you're on their map
    MOCK.px, MOCK.py = 0.85, 0.5
    NS.QuestWaypoint(500)
    assert(set and math.abs(set.x - 0.9) < 1e-9, "the nearest naga (90, 50) from (85, 50)")
    MOCK.quests[1].complete = true
    local turn, done = NS.QuestPlaces(500)
    assert(done and #turn == 1 and turn[1].kind == "turnin")
    local report = table.concat(NS.WhereReport(500), " / ")
    assert(report:find("turn-in: 1; nearest turn-in: Grom", 1, true) and report:find("to turn in: turn-in: Grom", 1, true), report)
    """


# ---------------------------------------------------------------------------------------------
# Milestone 5: progression
# ---------------------------------------------------------------------------------------------
@test("history: a session goes into the history when it ends (real login or reset), never on a /reload or zoning")
def _():
    """
    local S = NS.Session
    MOCK.xp, MOCK.level = 100, 20
    S.Reset()
    MOCK.xp = 600; MOCK.Fire("PLAYER_XP_UPDATE", "player")
    MOCK.now = MOCK.now + 1800
    MOCK.Fire("PLAYER_LOGOUT")
    MOCK.Fire("PLAYER_ENTERING_WORLD", false, true)          -- a /reload: carried on, not archived
    assert(#S.History() == 0)
    MOCK.Fire("PLAYER_ENTERING_WORLD", false, false)         -- a loading screen
    assert(#S.History() == 0)
    MOCK.Fire("PLAYER_LOGOUT")
    MOCK.Fire("PLAYER_ENTERING_WORLD", true, false)          -- the next real login
    local h = S.History()
    assert(#h == 1 and h[1].xp == 500 and h[1].dur >= 1800 and h[1].from == 20, "archived")
    assert(HereaboutsCharDB.session == nil, "and not archived again")
    MOCK.Fire("PLAYER_ENTERING_WORLD", true, false); assert(#S.History() == 1)
    -- a reset archives too; a short or empty session doesn't
    -- (the mock keeps this file's session across the "login" above; the game starts it afresh)
    S.Reset(); local n = #S.History()
    MOCK.now = MOCK.now + 30; MOCK.xp = 700; MOCK.Fire("PLAYER_XP_UPDATE", "player"); S.Reset()
    assert(#S.History() == n, "under a minute: not kept")
    MOCK.now = MOCK.now + 120; S.Reset(); assert(#S.History() == n, "nothing gained: not kept")
    MOCK.xp = 900; MOCK.Fire("PLAYER_XP_UPDATE", "player"); MOCK.now = MOCK.now + 120; S.Reset()
    assert(#S.History() == n + 1 and S.History()[1].xp == 200, "a reset keeps it")
    for i = 1, 30 do S.Archive({ at = i, elapsed = 600, gained = i }) end
    assert(#S.History() == S.HISTORY_MAX and S.History()[1].xp == 30, "newest first, capped")
    """

@test("progress: history totals, weapon skills against the level cap, skills from the game")
def _():
    """
    local P = NS.Progress
    local t = P.Totals({ { dur = 1800, xp = 6000, quests = 3, gold = 100, from = 20, to = 21 }, { dur = 1800, xp = 4000, quests = 1, gold = 50, from = 21, to = 21 } })
    assert(t.sessions == 2 and t.xp == 10000 and t.levels == 1 and math.abs(t.xph - 10000) < 1e-9 and t.quests == 4)
    assert(P.WeaponGap({ rank = 195 }, 40) == 5 and P.WeaponGap({ rank = 200 }, 40) == nil)
    C_SkillInfo = { GetSkillLineInfoByID = function(id)
      if id == 186 then return { name = "Mining", rank = 150, maxRank = 225, modifier = 0 } end
      if id == 160 then return { name = "Two-Handed Maces", rank = 209, maxRank = 220, modifier = 0 } end
      if id == 43 then return { name = "Swords", rank = 0, maxRank = 220 } end   -- not learned
      if id == 333 then error("no such line") end
      return nil
    end }
    local sk = P.Skills()
    assert(#sk.professions == 1 and sk.professions[1].name == "Mining" and #sk.weapons == 1, "only skills you have")
    MOCK.level = 44
    local all = table.concat(P.Report(), " / ")
    assert(all:find("Mining 150/225", 1, true) and all:find("Two-Handed Maces 209 (11 to go)", 1, true), all)
    assert(all:find("no past sessions yet", 1, true), all)
    """

@test("dungeons: your quests for each (by quest log heading, wings included); those first; the data unchanged")
def _():
    """
    assert(NS.DungeonQuests("Scarlet Monastery: Library", { ["Scarlet Monastery"] = 2, ["Westfall"] = 1 }) == 2)
    assert(NS.DungeonQuests("Gnomeregan", { ["Gnomeregan"] = 1, ["Gnomeregan Exiles"] = 3 }) == 1, "a whole name, not part of one")
    MOCK.level = 32
    NS.db.sortByLevel = false; NS.db.maxDungeons = 5
    local quests = { { questID = 1, title = "Q", level = 30, xp = 1, complete = false, objectives = {}, zone = "Gnomeregan" } }
    local s = NS.BuildSuggestions(quests)
    assert(s.dungeons[1].name == "Gnomeregan" and s.dungeons[1].quests == 1, "the one with your quest first: " .. s.dungeons[1].name)
    for _, d in ipairs(NS.DUNGEONS) do assert(d.quests == nil, "Dungeons.lua's data untouched") end
    """


@test("dungeons (3.0.0): one in your zone you're not level for yet shows, dimmed, after the rest; not 'none in this zone'")
def _():
    """
    NS.db.sortByLevel = false; NS.db.maxDungeons = 3; NS.db.showDungeons = true; NS.db.dungeonZoneOnly = true
    local zone = GetRealZoneText
    GetRealZoneText = function() return "Un'Goro Crater" end
    MOCK.level = 54
    local s = NS.BuildSuggestions({})
    assert(#s.dungeons == 1 and s.dungeons[1].name == "The Shaper's Terrace" and s.dungeons[1].soon == 4, tostring(s.dungeons[1] and s.dungeons[1].name))
    MOCK.level = 45   -- (more than 10 levels before it: not yet)
    s = NS.BuildSuggestions({})
    assert(#s.dungeons == 0)
    MOCK.level = 58
    s = NS.BuildSuggestions({})
    assert(s.dungeons[1].name == "The Shaper's Terrace" and s.dungeons[1].soon == nil, "in range: as before")
    -- not zone-only: the ones you're level for come first
    NS.db.dungeonZoneOnly = false; MOCK.level = 55
    s = NS.BuildSuggestions({})
    assert(s.dungeons[1].soon == nil and s.dungeons[#s.dungeons].name == "The Shaper's Terrace" or #s.dungeons == 3)
    GetRealZoneText = zone
    """


@test("data (3.1.0): dungeons from the client tables: the group finder's ranges, entrances from the tables or unverified; /hab data says which")
def _():
    """
    local C = NS.CLIENT
    assert(C and C.build == "1.60.1.71309" and C.source:find("client tables", 1, true))
    local by = {}
    for _, d in ipairs(NS.DUNGEONS) do by[d.name] = d end
    -- the group finder's ranges (seen in game too, with /hab data in test 2: Shadowfang Keep 20-30, The Shaper's Terrace 58-60)
    assert(by["Shadowfang Keep"].min == 20 and by["Shadowfang Keep"].max == 30 and by["Shadowfang Keep"].zoneSource == "client")
    local st = by["The Shaper's Terrace"]
    assert(st.min == 58 and st.max == 60 and st.zone == "Un'Goro Crater" and st.zoneSource == "client")
    assert(by["Wailing Caverns"].zone == "The Barrens" and by["Wailing Caverns"].zoneSource == "unverified")
    -- wings: Dire Maul's West and North (one range) are one entry; Stratholme's two gates are one
    assert(by["Dire Maul: West, North"] and by["Dire Maul: East"] and by["Stratholme"] and #by["Stratholme"].ids == 2)
    -- quest log headings: the instance's area name ("The Stockade"), and the base name for wings
    local function has(t, v) for _, x in ipairs(t) do if x == v then return true end end end
    assert(has(by["Stormwind Stockades"].headings, "The Stockade") and has(by["Scarlet Monastery: Library"].headings, "Scarlet Monastery"))
    assert(NS.DungeonQuests(by["Stormwind Stockades"].headings, { ["The Stockade"] = 2, ["Westfall"] = 1 }) == 2)
    -- every one: a name and a range; a zone only with where it came from
    for _, d in ipairs(NS.DUNGEONS) do
      assert(type(d.name) == "string" and d.min <= d.max, d.name)
      assert((d.zone == nil) == (d.zoneSource == nil), d.name)
    end
    -- the game's group finder: the ones it doesn't offer aren't suggested (Season of Discovery's)
    MOCK.level = 60; NS.db.dungeonZoneOnly = false; NS.db.maxDungeons = 40; NS.db.showDungeons = true
    local function names() local s = NS.BuildSuggestions({}); local o = {}; for _, d in ipairs(s.dungeons) do o[d.name] = true end; return o end
    assert(names()["Demon Fall Canyon"], "the game can't tell: shown")
    C_LFGList = { GetAvailableActivities = function() return { 1978, 816 } end }
    NS.ResetDungeonAvailable()
    local o = names()
    assert(o["The Shaper's Terrace"] and o["Stratholme"] and not o["Demon Fall Canyon"] and not o["Scholomance"])
    local text = table.concat(NS.Data.Report(), " | ")
    assert(text:find("2 offered by the game", 1, true), text)
    assert(text:find("entrances: 0 seen in game, 2 from the game's tables, 0 unverified, 0 not known", 1, true), text)
    C_LFGList = nil; NS.ResetDungeonAvailable()
    text = table.concat(NS.Data.Report(), " | ")
    assert(text:find("can't say which it offers", 1, true) and text:find("not known: Karazhan Crypts", 1, true), text)
    -- (test 2) the map pin's tooltip: which add-ons showed it
    local NL = string.char(10)
    local who = NS.Data.StackAddOns('[string "@Interface/AddOns/Hereabouts/Data.lua"]:9: in f' .. NL .. '[string "@Interface/AddOns/MapPins/Pins.lua"]:40: in g' .. NL .. 'Interface/AddOns/Blizzard_WorldMap/Pin.lua:5: in h')
    assert(#who == 2 and who[1] == "MapPins (Pins.lua)" and who[2] == "Blizzard_WorldMap (Pin.lua)", table.concat(who, ","))
    local out = {}
    GameTooltipTextLeft1 = { GetText = function() return "The Shaper's Terrace" end }
    GameTooltipTextLeft2 = { GetText = function() return "58-60" end }
    GameTooltip.NumLines = function() return 2 end
    debugstack = function() return '[string "@Interface/AddOns/MapPins/Pins.lua"]:40: in g' end
    NS.Data.WatchPin(function(s) out[#out + 1] = s end)
    GameTooltip:Show()
    assert(out[2] == "The Shaper's Terrace's tooltip: shown by MapPins (Pins.lua)" and out[3] == "  its lines: 58-60", table.concat(out, " | "))
    GameTooltip:Show()
    assert(#out == 3, "once")
    GameTooltipTextLeft1, GameTooltipTextLeft2, debugstack = nil, nil, nil
    """


@test("data (3.1.0 test 4): a dungeon's entrance zone, seen when you walk in; not after a summon; kept through a reset; first in line")
def _():
    """
    local by = {}
    for _, d in ipairs(NS.DUNGEONS) do by[d.name] = d end
    local wc = by["Wailing Caverns"]
    assert(NS.DungeonZone(wc) == "The Barrens" and select(2, NS.DungeonZone(wc)) == "unverified")
    -- outdoors in a zone, then into Wailing Caverns (Map 43)
    local maps = { [1] = { name = "Northern Barrens", mapType = 3, parentMapID = 1414 }, [1414] = { name = "Kalimdor", mapType = 2 } }
    local getBest, getInfo, inInst = C_Map.GetBestMapForUnit, C_Map.GetMapInfo, IsInInstance
    C_Map.GetBestMapForUnit = function() return 1 end
    C_Map.GetMapInfo = function(m) return maps[m] end
    IsInInstance = function() return false end
    MOCK.Fire("PLAYER_LEAVING_WORLD")
    IsInInstance = function() return true end
    GetInstanceInfo = function() return "Wailing Caverns", "party", 1, "", 5, 0, false, 43 end
    MOCK.Fire("PLAYER_ENTERING_WORLD", false, false)
    assert(HereaboutsDB.seen.entrances[43].zone == "Northern Barrens")
    assert(NS.Data.trace[#NS.Data.trace]:find("entering: from Northern Barrens, in instance true, instance info: Wailing Caverns, party, 1, , 5, 0, false, 43", 1, true), NS.Data.trace[#NS.Data.trace])
    local z, src = NS.DungeonZone(wc)
    assert(z == "Northern Barrens" and src == "seen")
    local text = table.concat(NS.Data.Report(), " | ")
    assert(text:find("1 seen in game", 1, true) and text:find("differs: Wailing Caverns: seen Northern Barrens, unverified The Barrens", 1, true), text)
    -- (test 6) as in game: no map for you by the time you leave the world; the zone kept from before
    HereaboutsDB.seen.entrances[43] = nil
    IsInInstance = function() return false end
    MOCK.Fire("ZONE_CHANGED_NEW_AREA")
    C_Map.GetBestMapForUnit = function() return nil end
    MOCK.Fire("PLAYER_LEAVING_WORLD")
    IsInInstance = function() return true end
    MOCK.Fire("PLAYER_ENTERING_WORLD", false, false)
    assert(HereaboutsDB.seen.entrances[43] and HereaboutsDB.seen.entrances[43].zone == "Northern Barrens", "kept zone")
    assert(NS.Data.trace[#NS.Data.trace - 1]:find("zone Northern Barrens (kept)", 1, true), NS.Data.trace[#NS.Data.trace - 1])
    C_Map.GetBestMapForUnit = function() return 1 end
    -- kept through "Reset to defaults"
    NS.ResetDB()
    assert(NS.DungeonZone(wc) == "Northern Barrens")
    -- a summon: not noted (you weren't at the entrance)
    HereaboutsDB.seen.entrances[43] = nil
    IsInInstance = function() return false end
    MOCK.Fire("CONFIRM_SUMMON")
    MOCK.Fire("PLAYER_LEAVING_WORLD")
    IsInInstance = function() return true end
    MOCK.Fire("PLAYER_ENTERING_WORLD", false, false)
    assert(HereaboutsDB.seen.entrances[43] == nil, "after a summon")
    -- from a continent (no zone) or from another instance: not noted either
    MOCK.now = MOCK.now + 600
    C_Map.GetBestMapForUnit = function() return 1414 end
    IsInInstance = function() return false end
    MOCK.Fire("PLAYER_ENTERING_WORLD", false, false)   -- (inside: the kept zone is let go)
    MOCK.Fire("PLAYER_LEAVING_WORLD")
    IsInInstance = function() return true end
    MOCK.Fire("PLAYER_ENTERING_WORLD", false, false)
    assert(HereaboutsDB.seen.entrances[43] == nil, "no zone")
    C_Map.GetBestMapForUnit, C_Map.GetMapInfo, IsInInstance, GetInstanceInfo = getBest, getInfo, inInst, nil
    assert(next(NS.errors) == nil, "no errors")
    """


@test("changelogs: the last tab opens one window with each addon's latest 2 versions, in our words")
def _():
    """
    local REG = _G.CalifaxOPAddons
    local mine = REG.changes["Hereabouts"]
    assert(mine and mine[1][1] == TOC_VERSION, "registered, this version first")
    -- another addon's, with 3 versions: only 2 show
    NS.Suite.Register({ key = "Other", name = "Other Addon", tagline = "", icon = 1, order = 9, window = function() end })
    NS.Suite.Changes("Other", { { "3", { "We've added C." } }, { "2", { "We've added B." } }, { "1", { "We've added A." } } })
    local w = NS.Suite.ChangelogWindow()
    local all, setText = {}, MOCK.methods.SetText
    MOCK.methods.SetText = function(f, t) all[#all + 1] = t; setText(f, t) end   -- (what it writes)
    w:Show(); w.Fill()
    MOCK.methods.SetText = setText
    local text = table.concat(all, " | ")
    assert(text:find("Hereabouts", 1, true) and text:find("Version " .. mine[1][1], 1, true) and text:find("Version " .. mine[2][1], 1, true), text)
    assert(text:find("We've added C.", 1, true) and text:find("We've added B.", 1, true) and not text:find("We've added A.", 1, true), "two versions: " .. text)
    for _, e in ipairs(REG.changes["Hereabouts"]) do for _, l in ipairs(e[2]) do assert(l:find("^We've "), l) end end
    """

@test("zone (2.2.1): in a dungeon with no map of its own the game's map is the continent: its quests aren't all 'here'")
def _():
    """
    local q = { questID = 501, title = "Whiskey Slim's Lost Grog", level = 50, zone = "Stranglethorn Vale", objectives = {} }
    -- the game answers with Eastern Kingdoms (a continent: map type 2), and every quest is on that map
    local was1, was2, was3, was4 = C_Map.GetBestMapForUnit, C_Map.GetMapInfo, IsInInstance, GetRealZoneText
    C_Map.GetBestMapForUnit = function() return 1415 end
    C_Map.GetMapInfo = function(id) if id == 1415 then return { name = "Eastern Kingdoms", mapType = 2 } end return { name = "?", mapType = 3 } end
    C_QuestLog.GetQuestsOnMap = function() return { { questID = 501 } } end
    IsInInstance = function() return true end
    GetRealZoneText = function() return "Krol'dok Stronghold" end
    local here, why = NS.QuestInZone(q)
    assert(here == false, "was 'on the game's map of this zone': " .. tostring(here) .. " " .. tostring(why))
    assert(NS.ZoneOrSmaller(1415) == nil and NS.ZoneOrSmaller(1429) == 1429)
    -- the dungeon's own quests still are (the quest log files them under its name)
    local dq = { questID = 502, title = "Into the Stronghold", level = 40, zone = "Krol'dok Stronghold", objectives = {} }
    assert(NS.QuestInZone(dq) == true)
    C_Map.GetBestMapForUnit, C_Map.GetMapInfo, IsInInstance, GetRealZoneText = was1, was2, was3, was4
    C_QuestLog.GetQuestsOnMap = nil
    """

@test("zone (2.3.2): a quest marker on a neighbour's edge of this zone's map isn't here (Krom'Grul in Rivergladess)")
def _():
    """
    local q = { questID = 4136, title = "Krom'Grul", level = 53, zone = "Rivergladess", objectives = {} }
    local was = { C_Map.GetBestMapForUnit, C_Map.GetMapInfo, C_Map.GetMapInfoAtPosition, GetRealZoneText }
    C_Map.GetBestMapForUnit = function() return 9001 end   -- Rivergladess
    local maps = { [9001] = { name = "Rivergladess", mapType = 3, parentMapID = 1415 }, [1428] = { name = "Burning Steppes", mapType = 3, parentMapID = 1415 },
      [9002] = { name = "Rivergladess Cave", mapType = 4, parentMapID = 9001 }, [1415] = { name = "Eastern Kingdoms", mapType = 2, parentMapID = 13 } }
    C_Map.GetMapInfo = function(id) return maps[id] end
    GetRealZoneText = function() return "Rivergladess" end
    -- 1: the marker's own map is the Burning Steppes
    C_QuestLog.GetQuestsOnMap = function() return { { questID = 4136, mapID = 1428, x = 0.05, y = 0.3 } } end
    local here, why = NS.QuestInZone(q)
    assert(here ~= true or not why:find("on the game's map of this zone"), "marker on another map: " .. tostring(here) .. " " .. tostring(why))
    assert(NS.MarkerLeftOut(4136):find("1428"), "/hab zone says why")
    -- 2: the marker's map reads as this one, but its position lies in the Burning Steppes
    C_QuestLog.GetQuestsOnMap = function() return { { questID = 4136, mapID = 9001, x = 0.05, y = 0.3 } } end
    C_Map.GetMapInfoAtPosition = function(m, x, y) if x < 0.1 then return { mapID = 1428, name = "Burning Steppes" } end return { mapID = 9001, name = "Rivergladess" } end
    here, why = NS.QuestInZone(q)
    assert(not (why or ""):find("on the game's map of this zone"), "position in the neighbour: " .. tostring(why))
    assert(NS.MarkerLeftOut(4136):find("Burning Steppes"))
    -- 3: a marker inside the zone (or in a cave inside it) still counts
    C_QuestLog.GetQuestsOnMap = function() return { { questID = 4136, mapID = 9002, x = 0.5, y = 0.5 } } end
    here, why = NS.QuestInZone(q)
    assert(here == true and why:find("on the game's map of this zone"), "inside: " .. tostring(why))
    C_Map.GetBestMapForUnit, C_Map.GetMapInfo, C_Map.GetMapInfoAtPosition, GetRealZoneText = was[1], was[2], was[3], was[4]
    C_QuestLog.GetQuestsOnMap = nil
    """

@test("dungeons (2.2.0, 3.1.0): Forever's own, with the group finder's ranges and their zones; in your zone when you're there")
def _():
    """
    local by = {}
    for _, d in ipairs(NS.DUNGEONS) do by[d.name] = d end
    local want = { ["Hall of Thanes"] = { "Ironforge", 13, 20 }, ["City of Dalaran"] = { "Alterac Mountains", 28, 35 },
      ["The Drowned City"] = { "Stranglethorn Vale", 35, 42 }, ["Alcaz Prison"] = { "Dustwallow Marsh", 48, 55 },
      ["Ruins of Lordaeron"] = { "Tirisfal Glades", 15, 22 }, ["Excavation Site: Wetlands"] = { "Wetlands", 26, 33 },
      ["Krol'dok Stronghold"] = { "Riverglades", 40, 47 }, ["Blackmaw Hold"] = { "Azshara", 55, 60 } }
    for n, v in pairs(want) do
      local d = by[n]
      assert(d and d.zone == v[1] and d.min == v[2] and d.max == v[3], n)
    end
    """

# ---------------------------------------------------------------------------------------------
# Milestone 6: modules, layouts, presets
# ---------------------------------------------------------------------------------------------
@test("sections: the order is always every section once (old, damaged or missing orders work); moving one")
def _():
    """
    NS.db.sectionOrder = { "dungeons", "bogus", "quests", "quests" }
    local o = NS.SectionOrder()
    assert(table.concat(o, ",") == "dungeons,quests,turnin,pickup,training", table.concat(o, ","))
    NS.db.sectionOrder = nil
    assert(table.concat(NS.SectionOrder(), ",") == "quests,turnin,pickup,training,dungeons")
    NS.MoveSection("training", -1); NS.MoveSection("dungeons", 1); NS.MoveSection("quests", -1)
    assert(table.concat(NS.db.sectionOrder, ",") == "quests,turnin,training,pickup,dungeons", table.concat(NS.db.sectionOrder, ","))
    -- the list draws in any order without errors
    NS.db.sectionOrder = { "dungeons", "training", "pickup", "turnin", "quests" }
    MOCK.quests = { { questID = 1, title = "Q", level = 20 } }
    NS.Refresh(); MOCK.RunTimers()
    assert(#NS.errors == 0, NS.errors[1] and NS.errors[1].msg)
    """

@test("presets: set what shows (from the defaults), never the look; every preset applies")
def _():
    """
    NS.db.scale = 1.3; NS.db.bgAlpha = 0.9; NS.db.pos = { "TOPLEFT", 5, -5 }
    NS.db.showTraining = false
    assert(NS.ApplyPreset("minimal"))
    assert(NS.db.showTurnIn == false and NS.db.maxQuests == 5 and NS.db.showSession == false and NS.db.showActive == true)
    assert(NS.db.scale == 1.3 and NS.db.bgAlpha == 0.9 and NS.db.pos[2] == 5, "the look and place stay")
    assert(NS.ApplyPreset("questing") and NS.db.showTraining == true and NS.db.showTurnIn == true, "back to the defaults")
    assert(NS.ApplyPreset("dungeon") and NS.SectionOrder()[1] == "dungeons" and NS.db.hideInInstance.turnin == true)
    NS.db.hideInInstance.quests = true
    assert(NS.PRESETS[3][4].hideInInstance.quests == nil, "the preset itself unchanged (a copy)")
    for _, p in ipairs(NS.PRESETS) do assert(NS.ApplyPreset(p[1]), p[1]) end
    assert(not NS.ApplyPreset("nope"))
    """

@test("layouts: saved and loaded as copies; empty slots refuse; 'Reset to defaults' keeps them")
def _():
    """
    NS.db.showDungeons = false; NS.db.maxQuests = 12; NS.db.sectionOrder = { "pickup", "quests", "turnin", "training", "dungeons" }
    NS.SaveLayout(2)
    NS.db.maxQuests = 3; NS.db.sectionOrder[1] = "quests"
    assert(NS.db.layouts[2].values.maxQuests == 12 and NS.db.layouts[2].values.sectionOrder[1] == "pickup", "a copy")
    assert(NS.LoadLayout(2) and NS.db.maxQuests == 12 and NS.db.showDungeons == false and NS.SectionOrder()[1] == "pickup")
    assert(not NS.LoadLayout(1), "empty")
    NS.ResetDB()
    assert(NS.db.maxQuests == 8 and NS.db.layouts and NS.db.layouts[2], "reset: defaults, layouts kept")
    -- the settings window (its Layout page included) builds and refreshes
    NS.OpenOptions()
    assert(XPPlannerOptionsWindow, "built")
    XPPlannerOptionsWindow._shown = true
    NS.RefreshOptions()
    """


# ---------------------------------------------------------------------------------------------
# M7: migrations, combat, large scans, the report
# ---------------------------------------------------------------------------------------------
# what 1.6.1 saved (from the v1.6.1 tag: its settings, before sectionOrder and layouts; a session
# from before startLevel and approx). Older than 1.6: no borderVersion (the defaults test above).
SAVED_161 = """
HereaboutsDB = { maxQuests = 6, showTraining = false, borderVersion = 2, borderColor = { 0.5, 0.5, 0.5 },
  pos = { "TOPLEFT", "TOPLEFT", 40, -200 }, sessionStats = { xph = true, gph = true }, ignoredQuests = { [77] = true } }
HereaboutsCharDB = { session = { elapsed = 1800, gained = 4000, quests = 3, questXP = 2500, earned = 900,
  lastXP = 100, lastMax = 1000, lastLevel = 19, lastMoney = 5000, savedAt = 1699990000 } }
"""

@test("migration: 1.6.1 settings keep the player's choices; new ones filled; its session goes into the history", saved=SAVED_161)
def _():
    """
    local db = NS.db
    assert(db.maxQuests == 6 and db.showTraining == false and db.pos[3] == 40 and db.ignoredQuests[77], "kept")
    assert(db.borderColor == nil and db.sessionStats.gph and not db.sessionStats.ttl, "the player's stats (the border colour setting is gone)")
    assert(#NS.SectionOrder() == #NS.MODULES and db.sectionOrder[1] == "quests", "new settings filled")
    -- a real login (the harness fires it): 1.6.1's session archived, never restored
    local h = NS.Session.History()
    assert(#h == 1 and h[1].xp == 4000 and h[1].quests == 3 and h[1].from == nil and h[1].to == 19, "archived: " .. #h)
    assert(HereaboutsCharDB.session == nil)
    -- a /reload with a 1.6.1-shaped session (no startLevel, no approx): carried on, exact
    HereaboutsCharDB.session = { elapsed = 60, gained = 50, lastXP = 100, lastMax = 1000, lastLevel = 20, lastMoney = 5000, savedAt = MOCK.clock }
    assert(NS.Session.Restore() == true)
    local v = NS.Session.Values()
    assert(v.xp == "50 XP" and not v.approx, tostring(v.xp))
    """

@test("combat: a full rebuild, redraws and every event in combat touch no protected frame and raise no error")
def _():
    """
    GetQuestLogSpecialItemInfo = function(i) return "item:" .. (10 + MOCK.quests[i].questID), 134400 end
    MOCK.methods.GetLeft = function(s) return s._left or 100 end   -- the list's rows on screen
    MOCK.methods.GetTop = function(s) return s._top or 500 end
    MOCK.methods.GetBottom = function(s) return (s._top or 500) - 16 end
    MOCK.quests = { { questID = 1, title = "A", level = 20 }, { questID = 2, title = "B", level = 20 } }
    -- (3.0.0: no top bar here; the mock puts every frame at the same height, so the bar would seem to
    -- cover the rows. The bar's own test covers it.)
    NS.db.siobiBar = false
    NS.Refresh("full"); MOCK.RunTimers()
    local QI = NS.QuestItems
    local b1 = QI.buttons[1]
    assert(b1 and b1._protected and b1.questID == 1 and b1._attr.item == "item:11", "set up out of combat")
    MOCK.combat = true; MOCK.Fire("PLAYER_REGEN_DISABLED")
    table.remove(MOCK.quests, 1)
    for _, e in ipairs({ "QUEST_LOG_UPDATE", "ZONE_CHANGED_NEW_AREA", "PLAYER_LEVEL_UP", "QUEST_TURNED_IN", "BAG_UPDATE_DELAYED" }) do
      MOCK.Fire(e, 1, 100, 0)
    end
    for _, k in ipairs({ "full", "log", "redraw" }) do NS.Refresh(k); MOCK.RunTimers() end
    NS.ResetDB(); NS.db.siobiBar = false; NS.ApplyPreset("dungeon"); NS.Refresh("full"); MOCK.RunTimers()
    assert(#NS.errors == 0, "no error: " .. (NS.errors[1] and NS.errors[1].msg or ""))
    assert(b1._attr.item == "item:11" and b1.questID == 1 and b1.stale, "A's button: still A's, marked")
    MOCK.combat = false; MOCK.Fire("PLAYER_REGEN_ENABLED"); MOCK.RunTimers()
    assert(b1.questID == 2 and b1._attr.item == "item:12" and not b1.stale, "B's after combat")
    """

@test("questie: a large database scan runs in slices (none over 250 quests) and is timed for /hab perf")
def _():
    """
    local ptrs = {}
    for id = 1, 9000 do ptrs[id] = true end
    local QDB = { IsDoable = function() return true end,
      GetQuest = function(id) return { name = "Quest " .. id, level = 20, zoneOrSort = 12, Starts = {} } end,
      QuestPointers = ptrs, QueryNPCSingle = function() return nil end, QueryObjectSingle = function() return nil end,
      QueryQuestSingle = function() return nil end }
    local MODULES = { QuestieDB = QDB, QuestXP = { GetQuestLogRewardXP = function() return 500 end } }
    QuestieLoader = { ImportModule = function(_, name) return MODULES[name] end }
    Questie = { API = { RegisterOnReady = function(fn) fn() end } }
    local frames = 0
    local after = C_Timer.After
    C_Timer.After = function(d, fn) frames = frames + 1; return after(d, fn) end
    assert(NS.Questie.Init())
    for _ = 1, 100 do if #MOCK.timers == 0 then break end MOCK.RunTimers() end
    local s = NS.Questie.lastScan
    assert(s and s.ids == 9000 and s.from == "Questie's database", "scanned: " .. tostring(s and s.ids))
    assert(s.slices >= 36 and s.max <= s.ms, "in slices of at most 251: " .. s.slices)
    local L = NS.PerfReport()
    assert(table.concat(L, " "):find("last Questie scan: 9000 quests", 1, true), table.concat(L, " / "))
    assert(NS.perf.build == nil, "counting afresh after /hab perf")
    """

@test("report: /hab report is one line with version, integrations, locations, buttons, session, sections, errors")
def _():
    """
    MOCK.quests = { { questID = 1, title = "A", level = 20 } }
    NS.NoteError("testing", "a | bar")
    local r = NS.Report()
    for _, want in ipairs({ "Hereabouts test", "Questie (off)", "your quests: ", "quest item buttons:", "session:",
                            "sections: ", "error (testing" }) do
      assert(r:find(want, 1, true), want .. " missing: " .. r)
    end
    assert(not r:find("\\n") and r:find("a || bar", 1, true), "one line, | doubled")
    PRINTS = {}; SlashCmdList.XPPLANNER("perf")
    assert(PRINTS[1] and PRINTS[1]:find("in the last"), tostring(PRINTS[1]))
    SlashCmdList.XPPLANNER("report")
    local w = XPPlannerReportWindow
    assert(w and w._shown and w.line._text == NS.Report() and w.url:find("template=bug_report.yml&version=test", 1, true), "the report window")
    assert(w.urlBox._text == w.url and w.stats[3]._text:find("Errors caught: |cffffffff1", 1, true), w.stats[3]._text)
    assert(w.kindBtn._text == "Feedback / feature request")
    w.kindBtn._scripts.OnClick()
    assert(w.kind == "idea" and w.urlBox._text:find("feature_request", 1, true) and w.kindBtn._text == "Report a bug instead")
    """

# what 1.12.0 saved: each session value its own setting, also in a saved layout
SAVED_STATS = """
HereaboutsDB = { sessionStats = { ttl = true, gold = true, rested = true },
  layouts = { [1] = { savedAt = 1, values = { sessionStats = { quests = true, xph = true } } } } }
"""

@test("session bars (2.0.0): XP per hour + time to level one bar, gold per hour + gained another; old choices folded in", saved=SAVED_STATS)
def _():
    """
    local st = NS.db.sessionStats
    assert(st.xph and st.gph and st.rested and st.ttl == nil and st.gold == nil, "folded into the XP and gold bars")
    local l = NS.db.layouts[1].values.sessionStats
    assert(l.xp and l.xph and l.quests == nil, "a saved layout folded too")
    assert(NS.PRESETS[5][4].sessionStats.ttl == nil and NS.DEFAULTS.sessionStats.ttl == nil)
    -- the bars: one per stat turned on, each with both its values
    local S = NS.Session
    MOCK.xp = 100; S.Reset(); MOCK.now = MOCK.now + 600; MOCK.xp = 600; MOCK.Fire("PLAYER_XP_UPDATE", "player")
    NS.db.showSession = true; NS.db.sessionStats = { xph = true, gph = true }
    S.Paint()
    local b1, b2 = S.bars[1], S.bars[2]
    assert(b1.text._text:find("XP/h", 1, true) and b1.text._text:find("Level in", 1, true) and b1.kind == "xp", tostring(b1.text._text))
    assert(b2.text._text:find("/h", 1, true) and b2.text._text:find("+", 1, true) and b2.kind == "gold", tostring(b2.text._text))
    assert(not (S.bars[3] and S.bars[3]._shown), "two bars")
    -- hover: everything on XP, or everything on gold
    local lines = {}
    GameTooltip.AddDoubleLine = function(_, a, b) lines[#lines + 1] = a .. "=" .. tostring(b) end
    GameTooltip.AddLine = function() end
    b1._scripts.OnEnter(b1)
    local t = table.concat(lines, " | ")
    for _, want in ipairs({ "XP per hour", "Time to level", "XP this session", "Quests this session", "Rested XP" }) do
      assert(t:find(want, 1, true), want .. ": " .. t)
    end
    assert(not t:find("Gold per hour", 1, true), "no gold on the XP bar")
    lines = {}; b2._scripts.OnEnter(b2); t = table.concat(lines, " | ")
    assert(t:find("Gold per hour", 1, true) and t:find("Gold gained this session", 1, true) and not t:find("XP per hour", 1, true), t)
    -- with What's Training: the gold to train what's available now
    NS.Training.Installed = function() return true end; NS.Training.Ready = function() return true end
    NS.Training.List = function() return {}, 2, 15000 end
    MOCK.money = 5000
    lines = {}; b2._scripts.OnEnter(b2); t = table.concat(lines, " | ")
    assert(t:find("Gold to train now=1g 50s (2 spells), short by 1g 0s", 1, true), t)
    """

@test("settings window (2.1.0): six pages with tabs, framed groups, and a search index that knows each setting's page")
def _():
    """
    NS.OpenOptions()
    assert(XPPlannerOptionsWindow, "built")
    local idx = NS.OptionsIndex()
    local where, per = {}, {}
    for _, e in ipairs(idx) do where[e.label] = e.page; per[e.page] = (per[e.page] or 0) + 1 end
    assert(#NS.OPTION_PAGES == 6, "six pages")
    for i = 1, 6 do assert((per[i] or 0) >= 3, NS.OPTION_PAGES[i][1] .. " has searchable settings: " .. tostring(per[i])) end
    assert(where["Replace the quest tracker"] == 1 and where["Scale"] == 1, "Tracker")
    assert(where["Hide finished objectives"] == 2 and where["Layout 3"] == 3 and where["Current-zone bonus"] == 4, "Lists, Layout, Picking")
    assert(where["Show the session bar"] == 5 and where["Reset to defaults"] == 6, "Session, Status")
    for _, e in ipairs(idx) do assert(type(e.y) == "number" and e.y <= 0 and e.frame, e.label) end
    XPPlannerOptionsWindow._shown = true
    NS.RefreshOptions()
    """

@test("Zone / All (2.1.0; 3.0.0): a box and +/- in the bronze frame; FlareUI's box with FlareUI; the classic look's settings gone")
def _():
    """
    local function zoneHeader()
      for _, h in ipairs(NS._headers) do if h._shown and h.zone.key == "activeZoneOnly" then return h end end
    end
    MOCK.quests = { { questID = 1, title = "Q", level = 20 } }
    NS.db.showActive = true
    NS.Refresh(); MOCK.RunTimers()
    local h = zoneHeader()
    assert(h and h.zone._shown and h.zoneBtn == nil and h.fold._shown and not h.plus._shown, "the bronze frame: box and bronze +/-")
    -- test 6: a button like the +/- beside it: its dark fill, the gold word, 13 high
    assert(h.zone._bg[1] == NS.UI.BUTTON_BG[1] and h.zone._bg[4] == 0.85 and h.zone.text._color[2] == 0.82, "the +/-'s look")
    h.zone._scripts.OnEnter(h.zone)
    assert(h.zone._bg[4] == 1 and h.zone.text._color[2] == 0.86, "brighter on hover")
    h.zone._scripts.OnLeave(h.zone)
    assert(h.zone._points[2] == h.fold, "the box left of the +/-")
    -- test 9: the classic look is gone: old saved settings are dropped and change nothing
    HereaboutsDB.classicLook, HereaboutsDB.showBorder, HereaboutsDB.classicHeaders = true, false, true
    NS.LoadDB()
    assert(NS.db.classicLook == nil and NS.db.showBorder == nil and NS.db.classicHeaders == nil and NS.Framed(), "dropped")
    local flare = NS.UsingFlare
    NS.UsingFlare = function() return true end
    NS.Refresh(); MOCK.RunTimers()
    local h = zoneHeader()
    assert(h and h.zone._shown, "FlareUI's box")
    NS.UsingFlare = flare
    NS.Refresh()
    """

@test("the author's addons together (2.1.0): each installed one is an icon tab; clicking another opens its settings in place")
def _():
    """
    local other = MOCK.obj(); other._shown = false
    NS.Suite.Register({ key = "Stormbar", name = "Stormbar", tagline = "t", icon = "x", order = 5, window = function() return other end })
    assert(#CalifaxOPAddons == 2, "a shared list")
    NS.Suite.Register({ key = "Stormbar", name = "Stormbar", tagline = "t", icon = "x", order = 5, window = function() return other end })
    assert(#CalifaxOPAddons == 2, "registered once")
    NS.OpenOptions()
    local w = XPPlannerOptionsWindow
    assert(w and w._shown, "settings shown")
    -- find the Stormbar tab among the window's buttons with an entry
    local tab
    for _, b in ipairs(MOCK.created) do if b.entry and b.entry.key == "Stormbar" then tab = b end end
    assert(tab, "a Stormbar tab")
    tab._scripts.OnClick(tab)
    assert(other._shown and not w._shown, "switched")
    """


# ---------------------------------------------------------------------------------------------
# Edit Mode and snapping (2.3.0)
# ---------------------------------------------------------------------------------------------
@test("snapping: under the minimap, right edges lined up; saved attached to the minimap")
def _():
    """
    local E = NS.EditMode
    local targets = { { nil, 0, 0, 1366, 768 }, { "Minimap", 1150, 560, 1350, 760 } }
    local l, t, cx, cy = E.Solve(1104, 556, 240, 300, targets, nil)
    assert(l == 1110 and t == 560, l .. " " .. t)
    assert(cx.target[1] == "Minimap" and cx.ours == "RIGHT" and cx.theirs == "RIGHT")
    assert(cy.target[1] == "Minimap" and cy.ours == "TOP" and cy.theirs == "BOTTOM")
    local p = E.Anchor(l, t, 240, 300, cx, cy)
    assert(p[1] == "TOPRIGHT" and p[2] == "BOTTOMRIGHT" and p.rel == "Minimap" and p[3] == 0 and p[4] == 0, p[1] .. " " .. p[2])
    assert(p.abs[1] == 1110 and p.abs[2] == 560, "its spot on screen kept too")
    """


@test("snapping: the screen's middle; out of reach stays put; the grid where nothing else catches")
def _():
    """
    local E = NS.EditMode
    local screen = { { nil, 0, 0, 1366, 768 } }
    local l, t, cx = E.Solve(565, 500, 240, 200, screen, nil)  -- middle 685, the screen's 683
    assert(l == 563 and cx.theirs == "CENTER" and cx.ours == "CENTER", l)
    local p = E.Anchor(l, t, 240, 200, cx, nil)
    assert(p.rel == nil and p[1] == "TOP" and p[3] == 0, "centred on the screen: " .. p[1] .. " " .. p[3])
    local l2, t2, ax, ay = E.Solve(300, 400, 240, 200, screen, nil)
    assert(l2 == 300 and t2 == 400 and ax == nil and ay == nil, "nothing near: no change")
    -- grid 40, centred on the screen (683, 384): lines at 643, 603... and 424, 464...
    local l3, t3, gx, gy = E.Solve(606, 461, 100, 50, {}, 40)
    assert(l3 == 603 and t3 == 464 and gx.grid and gy.grid, l3 .. " " .. t3)
    """


@test("Edit Mode: its box shows; dragging it snaps under the minimap and attaches; Shift places freely; closing hides it")
def _():
    """
    Minimap = MOCK.obj("Minimap"); Minimap._left, Minimap._top, Minimap._w, Minimap._h = 1150, 760, 200, 200
    local f = NS.TrackerFrame
    f._left, f._top, f._w, f._h = 1100, 556, 250, 20
    EventRegistry:TriggerEvent("EditMode.Enter")
    local box = HereaboutsEditBox
    assert(box and box._shown and NS.EditMode.active, "the box shows")
    -- press, move 6 to the right, release
    MOCK.cx, MOCK.cy = 1110, 550
    box._scripts.OnMouseDown(box, "LeftButton")
    assert(HereaboutsEditPanel and HereaboutsEditPanel._shown, "selected: its panel opens")
    MOCK.cx = 1116
    NS.EditMode._step()
    box._scripts.OnMouseUp(box)
    local p = NS.db.pos
    assert(p and p.v == 2 and p.rel == "Minimap" and p[1] == "TOPRIGHT" and p[2] == "BOTTOMRIGHT", "attached to the minimap")
    local pt = f._points
    assert(pt[1] == "TOPRIGHT" and pt[2] == Minimap and pt[3] == "BOTTOMRIGHT", "placed against it")
    -- Shift: free, on the screen
    MOCK.shift = true
    box._scripts.OnMouseDown(box, "LeftButton"); MOCK.cx = 1120; NS.EditMode._step(); box._scripts.OnMouseUp(box)
    assert(NS.db.pos.rel == nil and NS.db.pos[1] == "TOPLEFT", "placed freely")
    MOCK.shift = false
    EventRegistry:TriggerEvent("EditMode.Exit")
    assert(not box._shown and not HereaboutsEditPanel._shown and not NS.EditMode.active, "closed")
    """


@test("placing: attached to a frame that's gone falls back to its last spot; the old saved position still works")
def _():
    """
    local f = NS.TrackerFrame
    NS.db.pos = { "TOPLEFT", "BOTTOMLEFT", 0, -10, rel = "NoSuchFrame", v = 2, abs = { 200, 600 } }
    NS.PlaceFrame()
    assert(f._points[1] == "TOPLEFT" and f._points[2] == UIParent and f._points[3] == "BOTTOMLEFT" and f._points[5] == 600, "its last spot")
    NS.db.pos = { "TOPLEFT", "TOPLEFT", 40, -120 }
    NS.PlaceFrame()
    assert(f._points[1] == "TOPLEFT" and f._points[3] == "TOPLEFT" and f._points[4] == 40 and f._points[5] == -120, "as before 2.3.0")
    """


@test("defaults (2.3.0): locked in place, snapping to frames and to the grid on")
def _():
    """
    assert(NS.db.locked == true and NS.db.snapFrames == true and NS.db.snapGrid == true, "defaults")
    """


@test("Edit Mode: arrow keys nudge the selected list (Shift: 10), keeping what it's attached to; other keys pass on")
def _():
    """
    Minimap = MOCK.obj("Minimap"); Minimap._left, Minimap._top, Minimap._w, Minimap._h = 1150, 760, 200, 200
    NS.db.pos = { "TOPRIGHT", "BOTTOMRIGHT", 0, 0, rel = "Minimap", v = 2, abs = { 1100, 560 } }
    EventRegistry:TriggerEvent("EditMode.Enter")
    local box = HereaboutsEditBox
    NS.EditMode.Select(true)
    local passed
    box.SetPropagateKeyboardInput = function(_, v) passed = v end
    box._scripts.OnKeyDown(box, "LEFT")
    assert(NS.db.pos[3] == -1 and NS.db.pos[4] == 0 and NS.db.pos.rel == "Minimap" and passed == false, "1 left, still on the minimap")
    MOCK.shift = true; box._scripts.OnKeyDown(box, "UP"); MOCK.shift = false
    assert(NS.db.pos[4] == 10, "Shift: 10 up")
    box._scripts.OnKeyDown(box, "ESCAPE")
    assert(passed == true and NS.db.pos[3] == -1, "Escape goes on to the game")
    EventRegistry:TriggerEvent("EditMode.Exit")
    """


@test("snapping: never to your buffs or debuffs (they change size); /hab editmode reports what the client offers")
def _():
    """
    for _, n in ipairs(NS.EditMode.TARGETS) do assert(n ~= "BuffFrame" and n ~= "DebuffFrame", n) end
    NS.db.pos = { "TOPLEFT", "BOTTOMLEFT", 0, 0, rel = "DebuffFrame", v = 2, abs = { 10, 10 } }
    assert(NS.EditMode.Describe() == "Placed on the screen.", "an old attachment isn't shown by its raw name")
    local text = table.concat(NS.EditMode.Report(), " | ")
    assert(text:find("callbacks: listening", 1, true) and text:find("templates: selection false", 1, true), text)
    """


@test("Edit Mode: the box covers what you see (border and session bars), and that's what lines up flush with the minimap")
def _():
    """
    Minimap = MOCK.obj("Minimap"); Minimap._left, Minimap._top, Minimap._w, Minimap._h = 1150, 760, 200, 200
    local f = NS.TrackerFrame
    f._left, f._top, f._w, f._h = 1100, 556, 250, 20
    local box = NS.TrackerBox                       -- the border: 18 out on the left, 7 up, 6 right, 4 down
    box._shown = true; box._left, box._top, box._w, box._h = 1082, 563, 274, 31
    local bar = _G.XPPlannerSessionBar1 or MOCK.obj("XPPlannerSessionBar1")
    bar._shown = true; bar._left, bar._top, bar._w, bar._h = 1082, 529, 274, 22
    local l, b, r, t = NS.EditMode.Bounds()
    assert(l == 1082 and t == 563 and r == 1356 and b == 507, "seen: " .. l .. " " .. b .. " " .. r .. " " .. t)
    EventRegistry:TriggerEvent("EditMode.Enter")
    local eb = HereaboutsEditBox
    MOCK.cx, MOCK.cy = 1100, 550
    eb._scripts.OnMouseDown(eb, "LeftButton")
    NS.EditMode._step()                             -- not moved: the border's right is 6 past the minimap's, its top 3 above its bottom
    eb._scripts.OnMouseUp(eb)
    local p = NS.db.pos
    assert(p.rel == "Minimap" and p[1] == "TOPRIGHT" and p[2] == "BOTTOMRIGHT", "under the minimap, right edges lined up")
    assert(p[3] == -6 and p[4] == -7, "the frame sits inside its border, so the border is flush: " .. p[3] .. " " .. p[4])
    assert(p.abs[1] == 1094 and p.abs[2] == 553, "the frame's own spot as the fallback")
    EventRegistry:TriggerEvent("EditMode.Exit")
    bar._shown = false
    """


@test("Edit Mode: holding an arrow key keeps moving it (after a short pause) until it's let go; the panel has width and max height")
def _():
    """
    NS.db.pos = { "TOPLEFT", "BOTTOMLEFT", 100, 600, v = 2, abs = { 100, 600 } }
    EventRegistry:TriggerEvent("EditMode.Enter")
    local box = HereaboutsEditBox
    NS.EditMode.Select(true)
    box._scripts.OnKeyDown(box, "LEFT")
    assert(NS.db.pos[3] == 99, "one step at once")
    local held = NS.EditMode._held
    held._scripts.OnUpdate(held, 0.2)
    assert(NS.db.pos[3] == 99, "a short pause first")
    held._scripts.OnUpdate(held, 0.2)                       -- past the pause: a step
    for _ = 1, 3 do held._scripts.OnUpdate(held, 0.03) end  -- then about 30 a second
    assert(NS.db.pos[3] == 95, "kept going: " .. NS.db.pos[3])
    box._scripts.OnKeyUp(box, "LEFT")
    assert(not held._shown, "let go: stops")
    held._scripts.OnUpdate(held, 1)
    local p = HereaboutsEditPanel
    assert(p.width and p.height and NS.db.width == 235 and NS.db.maxHeight == 400, "width and max height in the panel")
    EventRegistry:TriggerEvent("EditMode.Exit")
    """


@test("snapping: lined up with a frame across the screen, it's placed on the screen, not attached to that frame")
def _():
    """
    local E = NS.EditMode
    local targets = { { nil, 0, 0, 1366, 768 }, { "PlayerFrame", 20, 640, 250, 720 } }
    local l, t, cx, cy = E.Solve(1100, 716, 240, 300, targets, nil)  -- its top 4 below the unit frame's top, far away
    assert(t == 720 and cy.target[1] == "PlayerFrame", "lined up with it")
    local p = E.Anchor(l, t, 240, 300, cx, cy)
    assert(p.rel == nil, "but placed on the screen")
    """

@test("sliders: steps of 1 (1% for scale), and any value can be typed in the box beside each (kept between its ends)")
def _():
    """
    EventRegistry:TriggerEvent("EditMode.Enter")
    NS.EditMode.Select(true)
    local p = HereaboutsEditPanel
    local w = p.width
    assert(w.box, "a box beside the slider")
    w.box:SetText("251")
    w.box._scripts.OnEnterPressed(w.box)
    assert(NS.db.width == 251, "typed 251: " .. tostring(NS.db.width))
    assert(w.box:GetText() == "251", "the box shows it: " .. tostring(w.box:GetText()))
    w.box:SetText("9999"); w.box._scripts.OnEnterPressed(w.box)
    assert(NS.db.width == 400, "kept to the slider's end")
    w.box:SetText("abc"); w.box._scripts.OnEnterPressed(w.box)
    assert(NS.db.width == 400, "not a number: unchanged")
    assert(w.Typed("236 px") == 236 and w.Typed("236.4") == 236, "steps of 1")
    local sc = p.scale
    assert(math.abs(sc.Typed("87%") - 0.87) < 1e-9, "scale in percent, steps of 1%")
    sc.box:SetText("87"); sc.box._scripts.OnEnterPressed(sc.box)
    assert(math.abs(NS.db.scale - 0.87) < 1e-9 and sc.box:GetText() == "87", tostring(sc.box:GetText()))
    NS.db.width, NS.db.scale = 235, 1
    EventRegistry:TriggerEvent("EditMode.Exit")
    """


@test("top bar (3.0.0): in the bronze look or under Siobi Minimap: your zone, one settings button, a +/- folding the whole list (and session bars) into the bar; off: the plain list")
def _():
    """
    MOCK.quests = { { questID = 1, title = "Q1", level = 20 }, { questID = 2, title = "Q2", level = 21 } }
    NS.db.showSession = true
    GetMinimapZoneText = function() return "Goldshire" end
    -- the bronze frame on its own (no Siobi Minimap): the bar, the zone on it
    NS.Refresh(); MOCK.RunTimers()
    local bar = NS.topBar
    assert(bar and NS.SiobiBar() and NS.framed and not NS.attached, "a bar in the bronze frame")
    assert(bar == HereaboutsBar and bar._parent == XPPlannerFrame and bar._shown, "pinned on the list")
    assert(bar.zoneText._text == "Goldshire" and bar.zoneText._points[1] == "LEFT" and bar.zoneText._points[4] == 4, "the zone, in line with the headings")
    assert(bar.fold._shown and bar.fold._points[1] == "RIGHT", "the +/- at the right end")
    local plain = NS.HeaderCount()
    -- one settings button left of the +/- (test 2: no round button per addon, the zone gets the row)
    assert(bar.gear and bar.gear._points[2] == bar.fold and bar.round == nil, "one settings button")
    assert(bar.labelW == (235 + 14 - 2) - (13 + 6) - (16 + 8), tostring(bar.labelW))
    assert(bar.gear.art ~= nil and bar.gear._backdrop == nil, "the gear alone, no box")
    bar.gear._scripts.OnClick(bar.gear)
    assert(XPPlannerOptionsWindow and XPPlannerOptionsWindow._shown, "it opens the settings (our addons as tabs)")
    XPPlannerOptionsWindow:Hide()
    -- the session rows inside the frame, a bronze line over the first
    local s1 = NS.Session.bars[1]
    assert(s1._shown and s1.rule._shown and s1._points[2] == NS.TrackerInner, "session rows inside the frame")
    -- fold: just the bar, no sections, no session rows; the +/- shows a plus
    bar.fold._scripts.OnClick(bar.fold); MOCK.RunTimers()
    assert(NS.db.collapsed == true and NS.Collapsed() and NS.HeaderCount() == 0, "folded")
    assert(NS.topBar.fold.v._shown and not NS.topBar.rule._shown, "a plus, no line under the bar")
    for _, b in ipairs(NS.Session.bars) do assert(not b._shown, "session rows folded too") end
    assert(XPPlannerFrame._shown, "the bar still shows")
    -- clicking the bar itself opens it again
    NS.topBar._scripts.OnClick(NS.topBar); MOCK.RunTimers()
    assert(NS.db.collapsed == false and NS.HeaderCount() == plain and not NS.topBar.fold.v._shown)
    -- the setting off: no bar, and a saved fold doesn't hide the list
    NS.db.collapsed = true; NS.db.siobiBar = false
    NS.Refresh(); MOCK.RunTimers()
    assert(NS.topBar == nil and NS.HeaderCount() == plain and not NS.Collapsed() and not HereaboutsBar._shown, "off: the plain list")
    NS.db.collapsed = false; NS.db.siobiBar = true
    -- attached under Siobi Minimap: the minimap's frame and the bar
    C_AddOns.IsAddOnLoaded = function(n) return n == "SiobiMinimap" end
    local sf = MOCK.obj("SiobiMinimapFrame"); sf.GetWidth = function() return 265 end
    SiobiMinimap = { API = 4, GetFrame = function() return sf end, SetJoinedBelow = function() end,
      SetZoneShown = function(on) SIOBI_ZONE = on end,
      GetBorder = function() return { kind = "unitframe", line = 3.5, inset = 3, size = 6 } end }
    NS.PlaceFrame(); NS.Refresh(); MOCK.RunTimers()
    assert(NS.attached and NS.framed and NS.topBar and NS.HeaderCount() == plain and NS.Framed(), "attached: the bar")
    assert(NS._headers[1].fold._shown, "the bronze look's +/-")
    -- test 4: the bar names the zone; Siobi Minimap (API 4) drops its own while the bar's there
    assert(NS.topBar.zoneText._text == "Goldshire", tostring(NS.topBar.zoneText._text))
    assert(SIOBI_ZONE == false and NS._siobiZoneOff(), "the minimap's zone off")
    assert(NS.topBar.zoneText._font == HereaboutsBarFont and select(2, HereaboutsBarFont:GetFont()) == select(2, HereaboutsHeaderFont:GetFont()) + 2,
      "the bar's own font, a step above the headings")
    -- the bar off: the minimap names the zone again
    NS.db.siobiBar = false; NS.Refresh(); MOCK.RunTimers()
    assert(NS.topBar == nil and SIOBI_ZONE == true and not NS._siobiZoneOff(), "the minimap's zone back")
    NS.db.siobiBar = true; NS.Refresh(); MOCK.RunTimers()
    assert(SIOBI_ZONE == false)
    SiobiMinimap = nil
    """


@test("settings gear (3.0.0 test 7): the game's interact cursor cut to its gear, a round mask over the pointer's tip; no Zone / All on Quests Nearby",
      saved="""C_Texture = { GetAtlasInfo = function(a) if a == "cursor_interact_128" then
      return { file = 4891904, leftTexCoord = 131 / 512, rightTexCoord = 259 / 512, topTexCoord = 1 / 256, bottomTexCoord = 129 / 256 } end end }""")
def _():
    """
    NS.Refresh(); MOCK.RunTimers()
    local g = NS.topBar.gear
    assert(g.art == "cursor" and g.icon._tex == 4891904, tostring(g.art))
    local c = g.icon._coords
    assert(math.abs(c[1] - (131 + 21) / 512) < 1e-9 and math.abs(c[2] - (131 + 122) / 512) < 1e-9, "x: the gear's 21..122")
    assert(math.abs(c[3] - (1 + 21) / 256) < 1e-9 and math.abs(c[4] - (1 + 122) / 256) < 1e-9, "y: the same")
    assert(g.mask and g.icon._mask == g.mask, "the round mask")
    -- Quests Nearby: the heading has no Zone / All
    for _, h in ipairs(NS._headers) do
      if h._shown and h.text._text and h.text._text:find("Quests Nearby", 1, true) then
        assert(not h.zone._shown and not h.zoneBtn._shown, "no Zone / All on Quests Nearby")
      end
    end
    """


@test("the damage meter's buttons (3.0.0 test 8): Zone / All in its session box, its minimize button for the +/-, its settings button",
      saved="""MOCK.atlases = {}
      for _, a in ipairs({ "ui-questtrackerbutton-collapse-all", "ui-questtrackerbutton-expand-all", "ui-questtrackerbutton-collapse-all-pressed",
        "ui-questtrackerbutton-red-highlight", "common-dropdown-c-button", "common-dropdown-c-button-hover-1", "common-dropdown-c-button-pressed-1",
        "common-dropdown-a-button-settings-shadowless", "common-dropdown-a-button-settings-hover-shadowless" }) do MOCK.atlases[a] = true end""")
def _():
    """
    MOCK.quests = { { questID = 1, title = "Q", level = 20 } }
    NS.db.showActive = true
    NS.Refresh(); MOCK.RunTimers()
    local bar = NS.topBar
    assert(bar.fold.kind == "atlas" and bar.fold.icon._atlas == "ui-questtrackerbutton-collapse-all", tostring(bar.fold.icon._atlas))
    assert(bar.gear.art == "settings" and bar.gear.icon._atlas == "common-dropdown-a-button-settings-shadowless")
    assert(bar.gear._points[2] == bar.fold and bar.gear._points[5] == -2.5, "test 9: level with the +/-")
    assert(bar.labelW == (235 + 14 - 2) - (17 + 6) - (22 + 8), tostring(bar.labelW))
    bar.gear._scripts.OnEnter(bar.gear)
    assert(bar.gear.icon._atlas == "common-dropdown-a-button-settings-hover-shadowless", "lit on hover")
    bar.gear._scripts.OnLeave(bar.gear)
    local h
    for _, x in ipairs(NS._headers) do if x._shown and x.zone.key == "activeZoneOnly" then h = x end end
    assert(h and h.zone._shown and h.zone.box and h.zone.box._atlas == "common-dropdown-c-button", "Zone / All in the session box")
    assert(h.zone._bg[4] == 0 and h.zone.text._color[2] == 0.82, "no drawn box; the gold word")
    h.zone._scripts.OnEnter(h.zone); assert(h.zone.box._atlas == "common-dropdown-c-button-hover-1")
    h.zone._scripts.OnMouseDown(h.zone); assert(h.zone.box._atlas == "common-dropdown-c-button-pressedhover-1" or h.zone.box._atlas == nil)
    h.zone._scripts.OnMouseUp(h.zone); h.zone._scripts.OnLeave(h.zone)
    assert(h.zone.box._atlas == "common-dropdown-c-button")
    -- the heading's +/-: the minimize button; folded: the plus; held: pressed
    assert(h.fold.kind == "atlas" and h.fold.icon._atlas == "ui-questtrackerbutton-collapse-all")
    h.fold._scripts.OnMouseDown(h.fold); assert(h.fold.icon._atlas == "ui-questtrackerbutton-collapse-all-pressed")
    h.fold._scripts.OnMouseUp(h.fold)
    h.fold._scripts.OnClick(h.fold); MOCK.RunTimers()
    assert(h.fold.icon._atlas == "ui-questtrackerbutton-expand-all", "folded: the plus")
    NS.db.collapsedSections = {}
    """


@test("bronze frame (3.0.0): the player frame's border round a dark fill; levels in the game's difficulty colour, no dashes; FlareUI and EllesmereUI keep their own",
      saved="""C_Texture = { GetAtlasInfo = function(a) if a == "UI-HUD-UnitFrame-Player-PortraitOn" then
      return { file = 123, leftTexCoord = 0, rightTexCoord = 0.25, topTexCoord = 0, bottomTexCoord = 0.25 } end end }
    GetQuestDifficultyColor = function(l) return { r = 1, g = 0.5, b = 0.25 } end""")
def _():
    """
    MOCK.quests = { { questID = 1, title = "Q1", level = 20 } }
    C_QuestLog.GetQuestObjectives = function() return { { text = "Wolf: 1/5", finished = false, type = "monster" } } end
    NS.db.showObjectives = true
    NS.PlaceFrame(); NS.Refresh(); MOCK.RunTimers()
    assert(NS.framed and NS.Framed(), "the bronze frame by default")
    -- the border: the player frame's pieces, on the box
    local B = NS._ownBorder
    assert(B and B.kind == "unitframe" and B.pieces.TL._shown and B.pieces.T._shown and B.pieces.TL._points[1] == "TOPLEFT", "the player frame's border")
    -- a quest: its level in the difficulty colour, no brackets; its objective with no dash
    local function find(pool, f) for _, o in ipairs(pool) do local t = o.text or o; if o._shown and f(t._text) then return t end end end
    local title = find(NS._titles, function(t) return type(t) == "string" and t:find("Q1") end)
    assert(title and title._text == "|cffff804020|r  Q1", tostring(title and title._text))
    assert(find(NS._lines, function(t) return t == "Wolf: 1/5" end), "no dash")
    -- without the atlas: Hereabouts' own drawn border
    local tex = C_Texture
    C_Texture = nil
    local o = NS.UI.NewBorder(MOCK.obj())
    assert(o and o.kind == "drawn", "the drawn border")
    C_Texture = tex
    -- FlareUI: its own look, never the bronze frame
    local flare = NS.UsingFlare
    NS.UsingFlare = function() return true end
    NS.PlaceFrame(); NS.Refresh(); MOCK.RunTimers()
    assert(not NS.Framed() and not NS.framed and not B.pieces.TL._shown and NS.topBar == nil, "FlareUI: its own")
    NS.UsingFlare = flare
    """


@test("quest item buttons (3.0.0): 24 across, centred across the margin; Active Quests' titles 8 to the right while one has a button")
def _():
    """
    GetQuestLogSpecialItemInfo = function(i) return "item:" .. (10 + MOCK.quests[i].questID), 134400 end
    MOCK.quests = { { questID = 1, title = "A", level = 20 }, { questID = 2, title = "B", level = 20 } }
    NS.db.siobiBar = false
    MOCK.methods.GetLeft = function(s) return s._left or 100 end
    MOCK.methods.GetTop = function(s) return s._top or 500 end
    MOCK.methods.GetBottom = function(s) return (s._top or 500) - 16 end
    NS.TrackerInner._left = 70
    NS.Refresh("full"); MOCK.RunTimers()
    local b = NS.QuestItems.buttons[1]
    assert(b and b._shown, "a button")
    local p = b._points
    assert(p[1] == "CENTER" and p[4] == 85, "centred between the edge (70) and the title (100): " .. tostring(p[1]) .. " " .. tostring(p[4]))
    local t = NS._titles[1]
    assert(t._points[4] == 8 + 10 + 16, "the title 8 to the right: " .. tostring(t._points[4]))
    -- no items: back in line
    GetQuestLogSpecialItemInfo = function() return nil end
    NS.Refresh("full"); MOCK.RunTimers()
    assert(NS._titles[1]._points[4] == 10 + 16, tostring(NS._titles[1]._points[4]))
    """


@test("with Siobi Minimap: attached flush under it at its width, sharing its bottom line (its corners squared); it moves with the minimap, not alone")
def _():
    """
    MOCK.quests = { { questID = 1, title = "Q1", level = 20 } }
    C_AddOns.IsAddOnLoaded = function(n) return n == "SiobiMinimap" end
    -- Siobi Minimap's API (its frame 265 across, its border 4.5, corners 8)
    local sf = MOCK.obj("SiobiMinimapFrame"); sf.GetWidth = function() return 265 end
    local joined
    SiobiMinimap = { API = 1, GetFrame = function() return sf end, SetJoinedBelow = function(on) joined = on end,
      Border = { file = "Interface\\AddOns\\SiobiMinimap\\Media\\Border", k = 0.25, e = 0.5 / 64, corner = 8, line = 4.5 } }
    local f = XPPlannerFrame
    rawset(f, "SetWidth", function(s, w) s._w = w end)
    NS.Refresh(); MOCK.RunTimers()
    assert(NS.attached and joined == true, "attached; the minimap's bottom corners squared")
    local p = f._points
    -- the box (21 left of / 10 above the list) on the minimap's left edge and its bottom line
    assert(p[1] == "TOPLEFT" and p[2] == sf and p[3] == "BOTTOMLEFT" and p[4] == 21 and p[5] == 4.5 - 10, tostring(p[4]) .. " " .. tostring(p[5]))
    assert(f._w == 265 - 30, "the box as wide as the minimap: " .. tostring(f._w))
    -- the session bars: rows flush under the list, inside the frame (the box's bottom wraps the last)
    NS.db.showSession = true; NS.Session.Paint()
    local b1 = NS.Session.bars[1]
    assert(b1._points[2] == NS.TrackerInner and b1._points[5] == 0, "flush under the list")
    assert(NS.TrackerBox._points[2] == NS.Session.bars[#NS.Session.bars] or NS.TrackerBox._points[2] == b1, "the frame wraps them")
    assert(NS.EditMode.Describe():find("Siobi Minimap", 1, true))
    -- attached, it moves with the minimap: a nudge or a drag in Edit Mode doesn't move it alone
    f._left, f._top = 1000, 500
    local before = NS.db.pos
    NS.EditMode.Nudge(1, 0)
    NS.EditMode.BeginDrag(); NS.EditMode.EndDrag()
    assert(NS.attached and NS.db.attachMinimap ~= false and NS.db.pos == before and XPPlannerFrame._points[2] == sf, "still attached")
    -- the setting off: placed on its own (the minimap's corners back); on again: attached
    NS.db.attachMinimap = false; NS.PlaceFrame()
    assert(not NS.attached and joined == false)
    NS.db.attachMinimap = true; NS.PlaceFrame()
    assert(NS.attached and joined == true and XPPlannerFrame._points[2] == sf)
    -- Siobi Minimap with the Game Menu's border (API 2): the same Dialog nine-slice, no top line or top
    -- studs (four in all), the sides running up; the box's top at the map's bottom edge (flush, no line)
    NineSliceUtil = { ApplyLayoutByName = function(c, name)
      c._layout = name
      for _, k in ipairs({ "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner", "TopEdge", "BottomEdge", "LeftEdge", "RightEdge" }) do c[k] = MOCK.obj() end
    end }
    SiobiMinimap.API = 2
    SiobiMinimap.GetBorder = function() return { kind = "dialog", layout = "Dialog", outset = 12, line = 8.5, inset = 7.5 } end
    rawset(XPPlannerFrame, "GetEffectiveScale", nil)
    NS.PlaceFrame()
    local n = HereaboutsAttachedBorder
    assert(n and n._layout == "Dialog" and n._shown ~= false, "the Game Menu's border")
    assert(not n.TopEdge._shown and not n.TopLeftCorner._shown and not n.TopRightCorner._shown, "no top line, no top studs")
    assert(n.BottomLeftCorner._shown ~= false, "its bottom studs kept")
    p = XPPlannerFrame._points
    assert(p[2] == sf and p[4] == 21 and p[5] == 7.5 - 10, "the box's top at the map's bottom edge: " .. tostring(p[5]))
    -- Siobi Minimap's own border on the list (API 3: the player frame's), its top open, in the minimap's units
    local made
    SiobiMinimap.API = 3
    SiobiMinimap.NewBorder = function(parent) made = { parent = parent, Layout = function(self, t, b) self.top, self.bottom = t, b end }; return made end
    SiobiMinimap.GetBorder = function() return { kind = "unitframe", line = 3.5, inset = 3, size = 6 } end
    NS.PlaceFrame()
    assert(made and made.parent == HereaboutsAttachedBorder and made.top == true and made.bottom == false, "the minimap's border, top open")
    p = XPPlannerFrame._points
    assert(p[2] == sf and p[5] == 3 - 10, "the box's top at the map's bottom edge: " .. tostring(p[5]))
    SiobiMinimap.NewBorder = nil
    -- FlareUI or EllesmereUI styling the list (they bring their own minimaps): neither the bar nor attaching
    local flare = NS.UsingFlare
    NS.UsingFlare = function() return true end
    NS.PlaceFrame(); NS.Refresh(); MOCK.RunTimers()
    assert(not NS.attached and joined == false and not NS.SiobiBar() and NS.topBar == nil, "only with our own look")
    NS.UsingFlare = flare
    -- without Siobi Minimap's API (an older version): placed as before
    SiobiMinimap = nil; NS.PlaceFrame()
    assert(not NS.attached)
    """


if __name__ == '__main__':
    print(f"\n{count - len(failures)}/{count} passed")
    sys.exit(1 if failures else 0)
