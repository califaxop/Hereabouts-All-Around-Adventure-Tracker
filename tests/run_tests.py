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


def test(name, saved=None, pre=""):
    def wrap(fn):
        global count
        count += 1
        try:
            L = load(saved)
            L.execute(pre + fn.__doc__)
            print('ok   ', name)
        except Exception as e:  # noqa
            failures.append(name); print('FAIL ', name, '\n     ', str(e).replace('\n', '\n      '))
        return fn
    return wrap


@test("loads: every file runs against the mock, settings are set up")
def _():
    """
    assert(NS.db and NS.db.maxHeight == 400, "settings loaded")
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
    db.maxHeight = 300
    NS.ResetDB()
    db = NS.db
    assert(db.hideInInstance.quests == nil and db.hideInCombat.pickup == nil, "hide settings back to none")
    assert(db.sessionStats.xph == true and db.sessionStats.gph == true and db.sessionStats.xp == nil)
    assert(db.maxHeight == 400)
    assert(db.pos and db.pos[2] == 10 and db.ignoredQuests[123], "position and ignored quests kept")
    -- a nested default added later is copied too
    D.futureThing = { a = { b = 1 } }
    NS.ResetDB()
    NS.db.futureThing.a.b = 2
    assert(D.futureThing.a.b == 1, "nested deep copy")
    """

SAVED_OLD_SETTINGS = '''
HereaboutsDB = { maxHeight = 300, maxQuests = 5, sessionStats = { xph = true }, borderVersion = 2, borderColor = { 1, 0, 0 },
  layouts = { { savedAt = 1, values = { maxQuests = 12, maxDungeons = 4, showDungeons = false } } } }
'''

@test("defaults: saved settings stay as they are (a missing stat stays off); missing ones are filled", saved=SAVED_OLD_SETTINGS)
def _():
    """
    local db = NS.db
    assert(db.maxHeight == 300 and db.sessionStats.xph == true and db.sessionStats.ttl == nil, "the player's own table untouched")
    assert(db.maxQuests == nil and db.layouts[1].values.maxQuests == nil and db.layouts[1].values.maxDungeons == nil
      and db.layouts[1].values.showDungeons == false, "3.3.0: the how-many settings gone, here and in saved layouts")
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
    NS.db.sortByLevel = false
    local quests = { { questID = 1, title = "Q", level = 30, xp = 1, complete = false, objectives = {}, zone = "Gnomeregan" } }
    local s = NS.BuildSuggestions(quests)
    assert(s.dungeons[1].name == "Gnomeregan" and s.dungeons[1].quests == 1, "the one with your quest first: " .. s.dungeons[1].name)
    for _, d in ipairs(NS.DUNGEONS) do assert(d.quests == nil, "Dungeons.lua's data untouched") end
    """


@test("dungeons (3.0.1): every one in your zone whatever your level, coloured by fit (red above you, grey past it); All: the best fits")
def _():
    """
    NS.db.sortByLevel = false; NS.db.showDungeons = true; NS.db.dungeonZoneOnly = true
    local zone = GetRealZoneText
    GetRealZoneText = function() return "Tirisfal Glades" end
    -- level 5 in Tirisfal: Ruins of Lordaeron and all four Scarlet Monastery wings, all above you, nearest first
    MOCK.level = 5
    local s = NS.BuildSuggestions({})
    assert(#s.dungeons == 5, "all of the zone's: " .. #s.dungeons)
    assert(s.dungeons[1].name == "Ruins of Lordaeron" and s.dungeons[1].fit == "high" and s.dungeons[1].toGo == 10)
    for i = 2, 5 do assert(s.dungeons[i].min >= s.dungeons[i - 1].min, "nearest first") end
    -- level 33: Library in range first; Armory and Cathedral above; Graveyard and Ruins past you
    MOCK.level = 33
    s = NS.BuildSuggestions({})
    local fit = {}
    for i, d in ipairs(s.dungeons) do fit[d.name] = d.fit; fit[i] = d.name end
    assert(fit["Scarlet Monastery: Library"] == nil and fit["Scarlet Monastery: Graveyard"] == nil, "in range: 29-39, 26-36")
    assert(fit["Scarlet Monastery: Armory"] == nil and fit["Scarlet Monastery: Cathedral"] == "high")
    assert(fit["Ruins of Lordaeron"] == "low" and fit[5] == "Ruins of Lordaeron", "the ones you're past last")
    -- drawn: red above you, grey past it, the usual colour when you're level for it
    NS.db.hidden = false; NS.db.collapsedSections = {}
    NS.Refresh("full"); MOCK.RunTimers()
    local col = {}
    for _, t in ipairs(NS._titles) do
      local txt = t.text and t.text._text
      if t:IsShown() and txt and t.baseColor then col[txt] = t.baseColor end
    end
    local impossible = QuestDifficultyColors and QuestDifficultyColors.impossible
    local red = col["Scarlet Monastery: Cathedral (Dungeon)"]
    assert(red and red[1] > 0.9 and red[2] < 0.2, "red above you")
    local gray = col["Ruins of Lordaeron (Dungeon)"]
    assert(gray and gray[1] == gray[2] and gray[2] == gray[3] and gray[1] < 0.7, "grey past it")
    local lib = col["Scarlet Monastery: Library (Dungeon)"]
    assert(lib and lib ~= red and lib ~= gray and not (lib[1] > 0.9 and lib[2] < 0.2), "in range: the usual colour")
    -- Un'Goro at 54: The Shaper's Terrace, 4 to go (not "none in this zone")
    GetRealZoneText = function() return "Un'Goro Crater" end
    MOCK.level = 54
    s = NS.BuildSuggestions({})
    assert(#s.dungeons == 1 and s.dungeons[1].name == "The Shaper's Terrace" and s.dungeons[1].toGo == 4)
    -- All (3.3.0): every one you're level for, first, and the zone's (no "how many")
    NS.db.dungeonZoneOnly = false; MOCK.level = 30
    s = NS.BuildSuggestions({})
    local nfit = 0
    for _, dg in ipairs(NS.DUNGEONS) do if dg.min <= 30 and dg.max >= 30 then nfit = nfit + 1 end end
    assert(#s.dungeons == nfit + 1 and nfit > 3, "all " .. nfit .. " you're level for and The Shaper's Terrace: " .. #s.dungeons)
    for i = 1, nfit do assert(s.dungeons[i].fit == nil, s.dungeons[i].name .. " fits") end
    assert(s.dungeons[nfit + 1].name == "The Shaper's Terrace" and s.dungeons[nfit + 1].inZone)
    GetRealZoneText = zone
    """


@test("instances (3.3.0): dungeons and raids, \"(Dungeon)\" / \"(Raid)\"; raids at level 60; All: in your zone, your level or your quests")
def _():
    """
    NS.db.sortByLevel = false; NS.db.showDungeons = true; NS.db.dungeonZoneOnly = true
    local zone = GetRealZoneText
    -- Dustwallow at 50: Alcaz Prison (48-55) and Onyxia's Lair (raid, level 60: 10 to go)
    GetRealZoneText = function() return "Dustwallow Marsh" end
    MOCK.level = 50
    local s = NS.BuildSuggestions({})
    local by = {}
    for _, d in ipairs(s.dungeons) do by[d.name] = d end
    assert(#s.dungeons == 2, "the zone's two: " .. #s.dungeons)
    assert(by["Alcaz Prison"].kind == "dungeon" and by["Alcaz Prison"].fit == nil)
    local ony = by["Onyxia's Lair"]
    assert(ony and ony.kind == "raid" and ony.min == 60 and ony.max == 60 and ony.fit == "high" and ony.toGo == 10)
    assert(s.dungeons[1].name == "Alcaz Prison", "the one you're level for first")
    -- raids not open on Forever yet aren't listed (Molten Core in Burning Steppes)
    GetRealZoneText = function() return "Burning Steppes" end
    s = NS.BuildSuggestions({})
    for _, d in ipairs(s.dungeons) do assert(d.name ~= "Molten Core" and d.name ~= "Blackwing Lair", d.name) end
    -- Mount Hyjal: both of Forever's new raids
    GetRealZoneText = function() return "Mount Hyjal" end
    MOCK.level = 60
    s = NS.BuildSuggestions({})
    by = {}
    for _, d in ipairs(s.dungeons) do by[d.name] = d end
    assert(by["The Barrow Deeps"] and by["Hyjal Summit"] and by["Hyjal Summit"].fit == nil, "at 60 a raid fits")
    -- (3.3.4) The Barrow Deeps: Mount Hyjal and Winterspring, not Azshara (its way in there is a
    -- portal inside Blackmaw Hold); in Winterspring the row names Winterspring
    GetRealZoneText = function() return "Azshara" end
    s = NS.BuildSuggestions({})
    by = {}
    for _, d in ipairs(s.dungeons) do by[d.name] = d end
    assert(by["Blackmaw Hold"] and not by["The Barrow Deeps"], "Azshara: Blackmaw Hold only")
    GetRealZoneText = function() return "Winterspring" end
    s = NS.BuildSuggestions({})
    by = {}
    for _, d in ipairs(s.dungeons) do by[d.name] = d end
    assert(by["The Barrow Deeps"] and by["The Barrow Deeps"].zone == "Winterspring" and not by["Hyjal Summit"], "Winterspring: The Barrow Deeps")
    GetRealZoneText = function() return "Mount Hyjal" end
    s = NS.BuildSuggestions({})
    for _, d in ipairs(s.dungeons) do if d.name == "The Barrow Deeps" then assert(d.zone == "Mount Hyjal") end end
    -- All at 60, in Westfall, with a quest for Gnomeregan: Westfall's (The Deadmines, past you), every
    -- one you're level for (raids among them), Gnomeregan for your quest; nothing else you're past
    GetRealZoneText = function() return "Westfall" end
    NS.db.dungeonZoneOnly = false
    s = NS.BuildSuggestions({ { title = "Q", zone = "Gnomeregan", level = 30, xp = 0 } })
    by = {}
    for _, d in ipairs(s.dungeons) do by[d.name] = d end
    assert(by["The Deadmines"] and by["The Deadmines"].fit == "low", "your zone's, whatever your level")
    assert(by["Gnomeregan"] and by["Gnomeregan"].quests == 1, "the one with your quest")
    assert(by["Onyxia's Lair"] and by["The Barrow Deeps"] and by["Stratholme"], "the ones you're level for")
    assert(not by["Wailing Caverns"] and not by["Shadowfang Keep"], "not one you're past, elsewhere, without quests")
    for _, d in ipairs(s.dungeons) do
      assert(d.inZone or d.fit == nil or d.quests > 0, d.name .. " shouldn't be listed")
    end
    -- The Barrow Deeps' quests may be filed under "Barrow Deeps"
    s = NS.BuildSuggestions({ { title = "Q", zone = "Barrow Deeps", level = 60, xp = 0 } })
    for _, d in ipairs(s.dungeons) do if d.name == "The Barrow Deeps" then assert(d.quests == 1) end end
    -- drawn: "(Dungeon)" / "(Raid)" after the name; a raid's level line "Level 60"; the section "Instances"
    GetRealZoneText = function() return "Dustwallow Marsh" end
    NS.db.dungeonZoneOnly = true; MOCK.level = 50
    NS.db.hidden = false; NS.db.collapsedSections = {}
    NS.Refresh("full"); MOCK.RunTimers()
    local seen = {}
    for _, t in ipairs(NS._titles) do
      local txt = t.text and t.text._text
      if t:IsShown() and txt then seen[txt] = true end
    end
    assert(seen["Onyxia's Lair (Raid)"] and seen["Alcaz Prison (Dungeon)"], "labelled")
    local inst, dung = false, false
    for _, h in ipairs(NS._headers) do
      local txt = h:IsShown() and h.text and h.text._text
      if txt and txt:find("Instances", 1, true) then inst = true end
      if txt and txt:find("Dungeons", 1, true) then dung = true end
    end
    assert(inst and not dung, "the section is Instances")
    local lv = false
    for _, l in ipairs(NS._lines) do
      if l:IsShown() and l._text == "Level 60 (10 levels to go)" then lv = true end
    end
    assert(lv, "a raid's level line")
    GetRealZoneText = zone
    """


@test("instances (3.3.1): Ruins of Lordaeron in Undercity; Blackrock's from Searing Gorge or Burning Steppes")
def _():
    """
    NS.db.sortByLevel = false; NS.db.showDungeons = true; NS.db.dungeonZoneOnly = true
    local zone = GetRealZoneText
    local function names(where, level)
      GetRealZoneText = function() return where end
      MOCK.level = level
      local by = {}
      for _, d in ipairs(NS.BuildSuggestions({}).dungeons) do by[d.name] = d end
      return by
    end
    local by = names("Undercity", 54)
    assert(by["Ruins of Lordaeron"] and by["Ruins of Lordaeron"].inZone and by["Ruins of Lordaeron"].fit == "low", "Undercity at 54")
    by = names("Tirisfal Glades", 18)
    assert(by["Ruins of Lordaeron"] and by["Ruins of Lordaeron"].fit == nil, "Tirisfal Glades too")
    for _, where in ipairs({ "Searing Gorge", "Burning Steppes" }) do
      by = names(where, 58)
      assert(by["Blackrock Depths"] and by["Lower Blackrock Spire"] and by["Upper Blackrock Spire"], where)
    end
    GetRealZoneText = zone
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
    assert(here ~= true or not why:find("on Blizzard's map of this zone"), "marker on another map: " .. tostring(here) .. " " .. tostring(why))
    assert(NS.MarkerLeftOut(4136):find("1428"), "/hab zone says why")
    -- 2: the marker's map reads as this one, but its position lies in the Burning Steppes
    C_QuestLog.GetQuestsOnMap = function() return { { questID = 4136, mapID = 9001, x = 0.05, y = 0.3 } } end
    C_Map.GetMapInfoAtPosition = function(m, x, y) if x < 0.1 then return { mapID = 1428, name = "Burning Steppes" } end return { mapID = 9001, name = "Rivergladess" } end
    here, why = NS.QuestInZone(q)
    assert(not (why or ""):find("on Blizzard's map of this zone"), "position in the neighbour: " .. tostring(why))
    assert(NS.MarkerLeftOut(4136):find("Burning Steppes"))
    -- 3: a marker inside the zone (or in a cave inside it) still counts
    C_QuestLog.GetQuestsOnMap = function() return { { questID = 4136, mapID = 9002, x = 0.5, y = 0.5 } } end
    here, why = NS.QuestInZone(q)
    assert(here == true and why:find("on Blizzard's map of this zone"), "inside: " .. tostring(why))
    C_Map.GetBestMapForUnit, C_Map.GetMapInfo, C_Map.GetMapInfoAtPosition, GetRealZoneText = was[1], was[2], was[3], was[4]
    C_QuestLog.GetQuestsOnMap = nil
    """

@test("dungeons (2.2.0): Forever's own, with the zones and ranges the game shows; in your zone when you're there")
def _():
    """
    local by = {}
    for _, d in ipairs(NS.DUNGEONS) do by[d.name] = d end
    local seen = { ["Hall of Thanes"] = { "Ironforge", 13, 20 }, ["City of Dalaran"] = { "Alterac Mountains", 28, 35 },
      ["The Drowned City"] = { "Stranglethorn Vale", 35, 42 }, ["Alcaz Prison"] = { "Dustwallow Marsh", 48, 55 } }
    for n, v in pairs(seen) do
      local d = by[n]
      assert(d and d.forever and d.zone == v[1] and d.min == v[2] and d.max == v[3], n)
    end
    -- (3.0.2) the game's group finder (GroupFinderActivity) for the rest
    local gf = { ["Ruins of Lordaeron"] = { 15, 22 }, ["Excavation Site: Wetlands"] = { 26, 33 }, ["Krol'dok Stronghold"] = { 40, 47 },
      ["Blackmaw Hold"] = { 55, 60 }, ["The Shaper's Terrace"] = { 58, 60 } }
    for n, v in pairs(gf) do assert(by[n] and by[n].forever and by[n].min == v[1] and by[n].max == v[2], n) end
    for _, d in ipairs(NS.DUNGEONS) do assert(d.zone, d.name .. ": a zone") end
    """

# ---------------------------------------------------------------------------------------------
# Milestone 6: modules, layouts, presets
# ---------------------------------------------------------------------------------------------
@test("sections: the order is always every section once (old, damaged or missing orders work); moving one")
def _():
    """
    NS.db.sectionOrder = { "dungeons", "bogus", "quests", "quests" }
    local o = NS.SectionOrder()
    assert(table.concat(o, ",") == "dungeons,quests,turnin,pickup,training,progress", table.concat(o, ","))
    NS.db.sectionOrder = nil
    assert(table.concat(NS.SectionOrder(), ",") == "quests,turnin,pickup,training,dungeons,progress")
    NS.MoveSection("training", -1); NS.MoveSection("dungeons", 1); NS.MoveSection("quests", -1)
    assert(table.concat(NS.db.sectionOrder, ",") == "quests,turnin,training,pickup,progress,dungeons", table.concat(NS.db.sectionOrder, ","))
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
    assert(NS.db.showTurnIn == false and NS.db.maxQuests == nil and NS.db.showSession == false and NS.db.showActive == true)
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
    NS.db.showDungeons = false; NS.db.activeZoneOnly = true; NS.db.sectionOrder = { "pickup", "quests", "turnin", "training", "dungeons" }
    NS.SaveLayout(2)
    NS.db.activeZoneOnly = false; NS.db.sectionOrder[1] = "quests"
    assert(NS.db.layouts[2].values.activeZoneOnly == true and NS.db.layouts[2].values.sectionOrder[1] == "pickup", "a copy")
    assert(NS.LoadLayout(2) and NS.db.activeZoneOnly == true and NS.db.showDungeons == false and NS.SectionOrder()[1] == "pickup")
    assert(not NS.LoadLayout(1), "empty")
    NS.ResetDB()
    assert(NS.db.activeZoneOnly == false and NS.db.layouts and NS.db.layouts[2], "reset: defaults, layouts kept")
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
    assert(db.maxQuests == nil and db.showTraining == false and db.pos[3] == 40 and db.ignoredQuests[77], "kept")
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
    assert(s1._shown and not s1.rule._shown and s1._points[2] == NS.TrackerInner, "session rows inside the frame, no line over them")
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


@test("3.3.2: under Siobi Minimap with FlareUI or EllesmereUI installed: attached while Siobi Minimap's map is in use (IsActive), not while it stands aside")
def _():
    """
    C_AddOns.IsAddOnLoaded = function(n) return n == "SiobiMinimap" end
    local sf = MOCK.obj("SiobiMinimapFrame"); sf.GetWidth = function() return 265 end
    local active = true
    SiobiMinimap = { API = 5, GetFrame = function() return sf end, SetJoinedBelow = function() end,
      SetZoneShown = function() end, GetLook = function() return "frame" end, IsActive = function() return active end,
      GetBorder = function() return { kind = "unitframe", line = 4.5, inset = 3.5, size = 6 } end }
    local flare = NS.UsingFlare
    NS.UsingFlare = function() return true end
    assert(not NS.OwnLook())
    assert(NS.AttachTarget() == sf, "FlareUI installed, Siobi Minimap in use: attached")
    active = false
    assert(NS.AttachTarget() == nil, "standing aside for FlareUI's minimap: not attached")
    -- an older Siobi Minimap (no IsActive): as before, not with FlareUI
    active = true; SiobiMinimap.IsActive = nil
    assert(NS.AttachTarget() == nil)
    NS.UsingFlare = function() return false end
    assert(NS.AttachTarget() == sf)
    NS.UsingFlare = flare
    SiobiMinimap = nil
    """


@test("3.3.2 (test 2): with FlareUI, attached under Siobi Minimap as one frame (its border, its background), FlareUI's colours kept")
def _():
    """
    MOCK.methods.SetScale = function(s, v) s._scale = v end
    NS.TrackerBox.SetBackdrop = function(s, b) s._backdrop = b end
    MOCK.quests = { { questID = 1, title = "Q1", level = 20 } }
    C_AddOns.IsAddOnLoaded = function(n) return n == "SiobiMinimap" end
    local sf = MOCK.obj("SiobiMinimapFrame"); sf.GetWidth = function() return 265 end
    local made
    SiobiMinimap = { API = 6, GetFrame = function() return sf end, SetJoinedBelow = function(on) JOINED = on end,
      SetZoneShown = function() end, GetLook = function() return "frame" end, IsActive = function() return true end,
      GetStyle = function() return "flare" end,
      GetBorder = function() return { kind = "bronze", line = 8, inset = 3, size = 6, bg = { file = "BG-FILE" } } end,
      NewBorder = function(parent) made = { parent = parent, kind = "bronze", Layout = function(self, t, b) self.top, self.bottom = t, b end }; return made end }
    NS.UsingFlare = function() return true end
    NS.FlareBorder = function() return "FLARE-EDGE" end
    NS.PlaceFrame(); NS.Refresh(); MOCK.RunTimers()
    assert(NS.attached and NS.framed, "attached, in one frame")
    assert(made and made.top == true and made.bottom == false, "Siobi Minimap's border (FlareUI's look), its top open")
    local bd = NS.TrackerBox._backdrop
    assert(bd and bd.bgFile == "BG-FILE" and bd.edgeFile == nil, "the look's background, no FlareUI box of our own: " .. tostring(bd and bd.edgeFile))
    local th = NS.Theme()
    assert(th.flare and th.framed and th.title[1] == 1 and th.title[2] == 0.82, "FlareUI's gold titles")
    -- standing aside (FlareUI's minimap on): FlareUI's own box again
    SiobiMinimap.IsActive = function() return false end
    NS.PlaceFrame(); NS.Refresh(); MOCK.RunTimers()
    assert(not NS.attached and not NS.framed and NS.TrackerBox._backdrop.edgeFile == "FLARE-EDGE", "FlareUI's box")
    SiobiMinimap = nil
    """


@test("3.3.2 (test 2): EllesmereUI's looks: EllesmereUI Style flat, WoW Forever our bronze, Blizzard Style its slim line, Classic WoW UI the tooltip's; attached, Siobi Minimap's look wins")
def _():
    """
    MOCK.methods.SetScale = function(s, v) s._scale = v end
    NS.TrackerBox.SetBackdrop = function(s, b) s._backdrop = b end
    MOCK.quests = { { questID = 1, title = "Q1", level = 20 } }
    NS.euiSkin = { GetAccentColor = function() return 0.1, 0.8, 0.6 end, GetPanelColor = function() return 0.07, 0.07, 0.08 end,
      GetFont = function() return "Fonts\\ARIALN.TTF", 12, "" end }
    local look = "eui"
    local ring
    EllesmereUI = { IS_FOREVER = true, RenderedLook = function() return look end, ForeverBorderOK = function() return true end,
      ForeverBorder = function(frame) ring = { frame = frame, shown = true }; return ring end,
      ForeverBorderSeat = function(r, rel) r.seat = rel end, ForeverBorderShown = function(r, on) r.shown = on end }
    local function go() NS.PlaceFrame(); NS.ApplyBackdrop(); NS.Refresh(); MOCK.RunTimers() end
    go()
    assert(NS.EUILook() == "eui" and NS.EUIFlat() and NS.Theme().eui, "EllesmereUI Style")
    assert(NS.Theme().title[1] == 0.95 and NS.TrackerBox._backdrop.edgeSize == 1, "white titles, the flat box")
    look = "forever"; go()
    assert(NS.EUILook() == "forever" and NS.OwnLook() and NS.Framed() and NS.framed and not NS.Theme().eui, "WoW Forever: our own bronze frame")
    look = "blizzard"; go()
    assert(NS.EUILook() == "blizzard" and not NS.Framed() and not NS.framed, "Blizzard Style: standing on its own")
    assert(ring and ring.shown and ring.seat == NS.TrackerBox, "EllesmereUI's slim line round the list")
    local t = NS.Theme().title
    assert(t[1] == 0.75 and t[2] == 0.61, "Blizzard's gold titles")
    look = "classic"; go()
    assert(not ring.shown, "the slim line gone")
    assert(NS.TrackerBox._backdrop.edgeFile == NS.BLIZZ_EDGE, "the tooltip's border")
    -- mixed modules: the profile's whole-UI look
    look = false
    EllesmereUI.GetActiveProfileData = function() return { windowSkinLook = "blizzard" } end
    assert(NS.EUILook() == "blizzard")
    EllesmereUI.GetActiveProfileData = nil
    assert(NS.EUILook() == "eui", "nothing said: EllesmereUI's own")
    -- attached under Siobi Minimap: its look decides (the two match)
    C_AddOns.IsAddOnLoaded = function(n) return n == "SiobiMinimap" end
    local sf = MOCK.obj("SiobiMinimapFrame"); sf.GetWidth = function() return 265 end
    SiobiMinimap = { API = 6, GetFrame = function() return sf end, SetJoinedBelow = function() end, SetZoneShown = function() end,
      GetLook = function() return "frame" end, IsActive = function() return true end, GetStyle = function() return "classic" end,
      GetBorder = function() return { kind = "classic", line = 5, inset = 3, size = 6, bg = { file = "TIP", color = { 0.09, 0.09, 0.19 } } } end,
      NewBorder = function() return { Layout = function() end } end }
    look = "eui"; go()
    assert(NS.EUILook() == "classic" and NS.attached and NS.framed, "Siobi Minimap's look")
    assert(NS.TrackerBox._backdrop.bgFile == "TIP", "its background")
    SiobiMinimap.GetStyle = function() return "siobi" end
    assert(NS.EUILook() == "forever", "Siobi Minimap in its own bronze: ours")
    SiobiMinimap = nil; EllesmereUI = nil; NS.euiSkin = nil
    """


@test("3.2.0 (test 2): under Siobi Minimap's frame look (API 5) no bar of ours: the sections right under the map, the gear and the fold on its top border; folded, just the map window")
def _():
    """
    MOCK.methods.SetHeight = function(s, h) s._h = h end
    MOCK.methods.GetHeight = function(s) return s._h or 20 end
    MOCK.methods.SetScale = function(s, v) s._scale = v end
    MOCK.methods.EnableMouse = function(s, v) s._mouse = v end
    MOCK.methods.SetSize = function(s, w, h) s._w, s._h = w, h end
    MOCK.methods.GetWidth = function(s) return s._w or 250 end
    MOCK.quests = { { questID = 1, title = "Q1", level = 20 } }
    GetMinimapZoneText = function() return "Razor Hill" end
    C_AddOns.IsAddOnLoaded = function(n) return n == "SiobiMinimap" end
    local sf = MOCK.obj("SiobiMinimapFrame"); sf.GetWidth = function() return 265 end
    local look = "frame"
    SiobiMinimap = { API = 5, GetFrame = function() return sf end, SetJoinedBelow = function(on) JOINED = on end,
      SetZoneShown = function(on) SIOBI_ZONE = on end, GetLook = function() return look end,
      GetBorder = function() return { kind = "unitframe", line = 3.5, inset = 3, size = 6 } end }
    local box = NS.TrackerBox
    box.SetPoint = function(s, pt, ...) s._at = s._at or {}; s._at[pt] = { pt, ... }; s._points = { pt, ... } end
    NS.PlaceFrame(); NS.Refresh(); MOCK.RunTimers()
    NS.topBar.fold._w = 13; NS.Refresh(); MOCK.RunTimers()   -- (its size, as the game gives it)
    local F, bar = XPPlannerFrame, NS.topBar
    assert(NS.attached and NS._plate() and JOINED == true)
    -- the frame's top 6 under the map's bottom edge (the minimap's inset 3 over its frame's bottom);
    -- the box's top on that edge: no band between the divider and the first section
    local p = F._points
    assert(p[2] == sf and p[3] == "BOTTOMLEFT" and p[5] == 3 - 6, "frame: " .. tostring(p[5]))
    local bt = box._at.TOPLEFT
    assert(bt[2] == NS.TrackerInner and bt[5] == 3 - (10 - 6), "box top: " .. tostring(bt[5]))
    -- no bar row: the list starts at the frame's top; the bar itself 1 tall, no zone, no line, no clicks
    assert(bar._h == 1 and not bar.zoneText._shown and not bar.rule._shown and bar._mouse == false, "no row")
    -- the gear and the fold, small, on the minimap's top border's right
    local fp = bar.fold._points
    assert(fp[1] == "CENTER" and fp[2] == sf and fp[3] == "TOPRIGHT" and bar.fold._scale == 0.85)
    assert(math.abs(fp[5] + 1.75) < 1e-9, "on the border's middle: " .. fp[5])
    assert(math.abs(fp[4] + (5 + 13 / 2)) < 1e-9, "at the right, 5 in from the corner: " .. fp[4])
    local gp = bar.gear._points
    assert(gp[1] == "RIGHT" and gp[2] == bar.fold and gp[3] == "LEFT" and bar.gear._scale == 0.85)
    -- no SetNameplate any more (Siobi Minimap's title names the zone)
    assert(NS.SiobiNameplate == nil)
    local lines = {}
    GameTooltip.AddLine = function(_, t) lines[#lines + 1] = t end
    bar.fold.OnHover(bar.fold, true)
    assert(#lines == 1 and lines[1]:find("under the minimap"), tostring(lines[1]))
    -- folded (snapped: animations off): no box, the minimap's own frame closed again
    NS.db.animations = false
    bar.fold._scripts.OnClick(bar.fold); MOCK.RunTimers()
    local _, _, shut = NS._plate()
    assert(NS.db.collapsed and shut and not box._shown and JOINED == false and F._h == 1, "just the map window")
    assert(bar.fold._shown and bar.fold._points[2] == sf, "the fold still on the border")
    bar.fold._scripts.OnClick(bar.fold); MOCK.RunTimers()
    _, _, shut = NS._plate()
    assert(not NS.db.collapsed and not shut and box._shown and JOINED == true, "open: joined again")
    NS.db.animations = true
    -- detached: the bar as before
    NS.db.attachMinimap = false; NS.PlaceFrame(); NS.Refresh(); MOCK.RunTimers()
    assert(not NS.attached and not NS._plate() and NS.topBar._h == 25 and NS.topBar.fold._points[2] == NS.topBar and NS.topBar.fold._scale == 1)
    -- the header look: today's bar under it
    NS.db.attachMinimap = true; look = "header"; NS.PlaceFrame(); NS.Refresh(); MOCK.RunTimers()
    assert(NS.attached and not NS._plate() and NS.topBar._h == 25 and NS.topBar.zoneText._font == HereaboutsBarFont)
    assert(XPPlannerFrame._points[5] == 3 - 10)
    SiobiMinimap = nil
    """


@test("3.2.0 (test 4): on Siobi Minimap's slots: the fold in its bottom row, the gear inside its top-right corner, each scaled to its slot; given back when they go")
def _():
    """
    MOCK.methods.SetHeight = function(s, h) s._h = h end
    MOCK.methods.GetHeight = function(s) return s._h or 20 end
    MOCK.methods.SetScale = function(s, v) s._scale = v end
    MOCK.methods.SetSize = function(s, w, h) s._w, s._h = w, h end
    MOCK.methods.GetWidth = function(s) return s._w or 250 end
    MOCK.methods.GetEffectiveScale = function(s) return s._eff or (s._scale or 1) end
    MOCK.quests = { { questID = 1, title = "Q1", level = 20 } }
    C_AddOns.IsAddOnLoaded = function(n) return n == "SiobiMinimap" end
    local sf = MOCK.obj("SiobiMinimapFrame"); sf.GetWidth = function() return 265 end
    local slot = MOCK.obj("SiobiMinimapFoldSlot"); slot._w, slot._h, slot._eff = 18, 18, 0.9
    slot.siobiBezel = true; slot.GetFrameStrata = function() return "MEDIUM" end; slot.GetFrameLevel = function() return 11 end
    local gslot = MOCK.obj("SiobiMinimapGearSlot"); gslot._w, gslot._h, gslot._eff = 18, 18, 0.9
    SLOT, GSLOT = nil, nil
    SiobiMinimap = { API = 5, GetFrame = function() return sf end, SetJoinedBelow = function() end,
      SetZoneShown = function() end, GetLook = function() return "frame" end,
      SetFoldSlot = function(on) SLOT = on; return on and slot or nil end,
      SetGearSlot = function(on) GSLOT = on; return on and gslot or nil end,
      GetBorder = function() return { kind = "unitframe", line = 3.5, inset = 3, size = 6 } end }
    STRATA, LEVEL = {}, {}
    MOCK.methods.SetFrameStrata = function(s, v) STRATA[s] = v end
    MOCK.methods.GetFrameStrata = function(s) return STRATA[s] or "LOW" end
    MOCK.methods.SetFrameLevel = function(s, v) LEVEL[s] = v end
    NS.PlaceFrame(); NS.Refresh(); MOCK.RunTimers()
    NS.topBar.gear._h = 22; NS.topBar.fold._h = 18; NS.Refresh(); MOCK.RunTimers()
    local bar = NS.topBar
    assert(SLOT == true and GSLOT == true, "asked for both slots")
    local fp, gp = bar.fold._points, bar.gear._points
    assert(fp[1] == "CENTER" and fp[2] == slot and fp[4] == 0 and fp[5] == 0, "the fold on its slot")
    assert(math.abs(bar.fold._scale - (18 * 0.9) / 18) < 1e-9, "the slot's height on screen: " .. tostring(bar.fold._scale))
    assert(bar.fold.bare and bar.fold.gh and bar.fold.gh._shown ~= false and STRATA[bar.fold] == "MEDIUM" and LEVEL[bar.fold] == 13, "bare: " .. tostring(bar.fold.bare) .. tostring(bar.fold.gh) .. tostring(STRATA[bar.fold]) .. tostring(LEVEL[bar.fold]) .. tostring(bar.fold.kind))
    assert(gp[1] == "CENTER" and gp[2] == gslot and gp[4] == 0 and gp[5] == 0, "the gear on its slot, inside the corner")
    assert(math.abs(bar.gear._scale - (18 * 0.9) / 22) < 1e-9, "scaled to it: " .. tostring(bar.gear._scale))
    -- folded: both still there (the fold is how the list opens again)
    NS.db.animations = false
    bar.fold._scripts.OnClick(bar.fold); MOCK.RunTimers()
    assert(NS.db.collapsed and SLOT == true and NS.topBar.fold._points[2] == slot and NS.topBar.gear._points[2] == gslot)
    local fb = NS.topBar.fold
    assert(fb.logo._shown and fb.logo._tex:find("Hereabouts.media.Logo$") and not fb.gh._shown and not fb.gv._shown, "folded: the logo, no plus")
    bar.fold._scripts.OnClick(bar.fold); MOCK.RunTimers()
    assert(not fb.logo._shown and fb.gh._shown, "open: the minus")
    -- the bar off, or detached: the slots given back
    NS.db.siobiBar = false; NS.Refresh(); MOCK.RunTimers()
    assert(SLOT == false and GSLOT == false, "bar off: given back")
    NS.db.siobiBar = true; NS.Refresh(); MOCK.RunTimers()
    assert(SLOT == true and GSLOT == true)
    NS.db.attachMinimap = false; NS.PlaceFrame(); NS.Refresh(); MOCK.RunTimers()
    assert(SLOT == false and GSLOT == false and NS.topBar.fold._points[2] == NS.topBar and NS.topBar.fold._scale == 1 and NS.topBar.gear._scale == 1, "detached: on the bar again")
    assert(not NS.topBar.fold.bare and STRATA[NS.topBar.fold] ~= "MEDIUM", "its own look again")
    -- an older Siobi Minimap (only the fold slot): the gear on its top border's right
    NS.db.attachMinimap = true; SiobiMinimap.SetGearSlot = nil
    NS.PlaceFrame(); NS.Refresh(); MOCK.RunTimers()
    gp = NS.topBar.gear._points
    assert(gp[1] == "CENTER" and gp[2] == sf and gp[3] == "TOPRIGHT" and NS.topBar.gear._scale == 0.85)
    SiobiMinimap = nil
    """


@test("3.2.0: folding the list attached under the minimap eases its height (0.2 s, ease-out, clipped), turns round mid-way, follows a redraw; elsewhere it snaps")
def _():
    """
    MOCK.methods.SetHeight = function(s, h) s._h = h end
    MOCK.methods.GetHeight = function(s) return s._h or 20 end
    MOCK.quests = { { questID = 1, title = "Q1", level = 20 }, { questID = 2, title = "Q2", level = 21 } }
    NS.db.showSession = true
    C_AddOns.IsAddOnLoaded = function(n) return n == "SiobiMinimap" end
    local sf = MOCK.obj("SiobiMinimapFrame"); sf.GetWidth = function() return 265 end
    SiobiMinimap = { API = 5, GetFrame = function() return sf end, SetJoinedBelow = function() end,
      SetZoneShown = function() end, GetLook = function() return "frame" end,
      GetBorder = function() return { kind = "unitframe", line = 3.5, inset = 3, size = 6 } end }
    local clip = NS.TrackerClip
    clip.SetClipsChildren = function(s, on) s._clips = on end
    NS.PlaceFrame(); NS.Refresh(); MOCK.RunTimers()
    local F = XPPlannerFrame
    local function H() local _, lift = NS._plate(); return F._h - lift end   -- (below 1: the box's bottom lifted)
    local openH, hs = H(), NS.Session.InsideHeight()
    assert(hs > 0 and hs % 22 == 0 and NS.Session.bars[1]._points[2] == NS.TrackerInner, "session rows inside the frame: " .. tostring(hs))
    local openVis, closed = openH + hs + 4, 3 - 6 - 4 - 3   -- (closed: the box only its bottom edge, on the minimap's)
    local function step(t) MOCK.now = MOCK.now + t; if F._scripts.OnUpdate then F._scripts.OnUpdate(F, t) end end
    -- fold: starts from the open list and its row, the box ending with the frame, clipped
    NS.topBar.fold._scripts.OnClick(NS.topBar.fold)
    assert(H() == openVis and F._scripts.OnUpdate and clip._clips, "from where it is: " .. tostring(H()) .. " " .. openVis)
    assert(NS.db.collapsed == false and NS.HeaderCount() > 0, "folded only at the end")
    assert(NS.Session.bars[1]._points[2] ~= NS.TrackerInner, "the session row hangs where the open list ends")
    assert(NS.QuestItems.veiled, "quest item buttons see-through")
    step(0.05)
    local e = 1 - (1 - 0.25) ^ 3
    assert(math.abs(H() - (openVis + (closed - openVis) * e)) < 1e-6, "ease-out: " .. H())
    step(0.16)
    assert(select(3, NS._plate()) and H() == 1 and NS.db.collapsed == true and not F._scripts.OnUpdate and clip._clips == false, "folded: " .. tostring(H()) .. tostring(NS.db.collapsed) .. tostring(F._scripts.OnUpdate) .. tostring(clip._clips))
    assert(NS.HeaderCount() == 0 and not NS.QuestItems.veiled, "drawn folded once: rows let go")
    for _, b in ipairs(NS.Session.bars) do assert(not b._shown) end
    -- open: laid out open at once, the frame from the folded row down
    NS.topBar.fold._scripts.OnClick(NS.topBar.fold)
    assert(NS.db.collapsed == false and NS.HeaderCount() > 0 and H() == closed, "open at once, from the minimap's bottom edge")
    step(0.1)
    local mid = H()
    assert(mid > closed and mid < openVis)
    -- a quest update mid-way: a taller list; the height doesn't jump, it eases on toward the new end
    MOCK.quests[3] = { questID = 3, title = "Q3", level = 22 }
    NS.Refresh(); MOCK.RunTimers()
    assert(H() == mid, "no jump on a redraw")
    step(0.3)
    assert(H() > openH and not F._scripts.OnUpdate and NS.Session.bars[1]._points[2] == NS.TrackerInner, "open, the rows back under the list")
    openH = H(); openVis = openH + hs + 4
    -- turned round mid-way: back from where it is, not from the end
    NS.topBar.fold._scripts.OnClick(NS.topBar.fold)
    step(0.08)
    local at = H()
    NS.topBar.fold._scripts.OnClick(NS.topBar.fold)
    step(0.0001)
    assert(H() > at and H() < at + 1 and NS.db.collapsed == false, "turned round where it was (now growing): " .. H() .. " " .. at)
    step(0.3)
    assert(H() == openH and not F._scripts.OnUpdate and NS.db.collapsed == false, "open again")
    -- a section's +/- snaps
    NS._headers[1]._scripts.OnClick(NS._headers[1]); MOCK.RunTimers()
    assert(not F._scripts.OnUpdate)
    NS._headers[1]._scripts.OnClick(NS._headers[1]); MOCK.RunTimers()
    -- soft animations off: it snaps
    NS.db.animations = false
    NS.topBar.fold._scripts.OnClick(NS.topBar.fold); MOCK.RunTimers()
    assert(NS.db.collapsed == true and not F._scripts.OnUpdate and H() == 1)
    NS.topBar.fold._scripts.OnClick(NS.topBar.fold); MOCK.RunTimers()
    NS.db.animations = true
    -- the list on its own (not attached): it snaps
    NS.db.attachMinimap = false; NS.PlaceFrame(); NS.Refresh(); MOCK.RunTimers()
    NS.topBar.fold._scripts.OnClick(NS.topBar.fold)
    assert(not F._scripts.OnUpdate and NS.db.collapsed == true, "on its own: folded as before")
    MOCK.RunTimers()
    assert(NS.HeaderCount() == 0)
    SiobiMinimap = nil
    """


@test("3.2.0 (test 2): a section's +/- attached eases its rows shut or open (a clip, the same 0.2 s ease-out), what follows riding up with the frame's bottom; turns round, follows a redraw; elsewhere it snaps")
def _():
    """
    MOCK.methods.SetHeight = function(s, h) s._h = h end
    MOCK.methods.GetHeight = function(s) return s._h or 20 end
    MOCK.methods.SetClipsChildren = function(s, on) s._clips = on end
    MOCK.methods.SetParent = function(s, p) s._parent = p end
    MOCK.methods.GetParent = function(s) return s._parent end
    MOCK.quests = { { questID = 1, title = "Q1", level = 20 }, { questID = 2, title = "Q2", level = 21 } }
    NS.db.showSession = true
    C_AddOns.IsAddOnLoaded = function(n) return n == "SiobiMinimap" end
    local sf = MOCK.obj("SiobiMinimapFrame"); sf.GetWidth = function() return 265 end
    SiobiMinimap = { API = 5, GetFrame = function() return sf end, SetJoinedBelow = function() end,
      SetZoneShown = function() end, GetLook = function() return "frame" end,
      GetBorder = function() return { kind = "unitframe", line = 3.5, inset = 3, size = 6 } end }
    NS.PlaceFrame(); NS.Refresh(); MOCK.RunTimers()
    local F = XPPlannerFrame
    local openH = F._h
    local _, clipF, rider, driver = NS._sec()
    local function step(t) MOCK.now = MOCK.now + t; if driver._scripts.OnUpdate then driver._scripts.OnUpdate(driver, t) end end
    local h1 = NS._headers[1]
    assert(h1.text._text:find("Active Quests"))
    -- fold it: laid out open, the clip its rows' height, nothing moved yet
    h1._scripts.OnClick(h1)
    local s = NS._sec()
    assert(s and s.key == "quests" and s.closing and s.open > 0 and clipF._clips, "moving")
    local open = s.open
    assert(F._h == openH and clipF._h == open and clipF._shown, "from where it is")
    assert(NS.db.collapsedSections.quests == false and NS._headers[1].toggle._text == "+", "laid out open, its sign where it's going")
    assert(NS.QuestItems.veiled, "item buttons hidden while it moves")
    assert(driver._scripts.OnUpdate and not F._scripts.OnUpdate, "its own driver, not the whole list's")
    step(0.05)
    local e = 1 - (1 - 0.25) ^ 3
    local cur = open * (1 - e)
    assert(math.abs(clipF._h - cur) < 1e-6, "the clip eases: " .. clipF._h)
    assert(math.abs(rider._points[5] - (open - cur)) < 1e-6, "what follows rides up with it")
    assert(math.abs(F._h - (openH - (open - cur))) < 1e-6, "the frame's bottom follows: " .. F._h)
    -- turned round mid-way: from where it is
    h1 = NS._headers[1]; h1._scripts.OnClick(h1)
    local at = clipF._h
    assert(not NS._sec().closing and NS._headers[1].toggle._text == "-")
    step(0.0001)
    assert(clipF._h > at and clipF._h < at + 1, "turned round where it was")
    step(0.3)
    assert(NS._sec() == nil and F._h == openH and NS.db.collapsedSections.quests == false and not NS.QuestItems.veiled, "open again")
    assert(not driver._scripts.OnUpdate)
    -- shut all the way: the rows gone, the frame shorter by them
    NS._headers[1]._scripts.OnClick(NS._headers[1]); step(0.3)
    assert(NS._sec() == nil and NS.db.collapsedSections.quests == true and math.abs(F._h - (openH - open)) < 1e-6, "shut: " .. F._h)
    local shutH = F._h
    -- open: from shut; a quest update mid-way changes where it's going, never a jump
    NS._headers[1]._scripts.OnClick(NS._headers[1])
    assert(F._h == shutH and NS._sec().cur == 0)
    step(0.1)
    local mid = F._h
    MOCK.quests[3] = { questID = 3, title = "Q3", level = 22 }
    NS.Refresh(); MOCK.RunTimers()
    assert(math.abs(F._h - mid) < 1e-6, "no jump on a redraw: " .. F._h .. " " .. mid)
    assert(NS._sec().open > open and NS._sec().to == NS._sec().open, "toward the new height")
    step(0.3)
    assert(NS._sec() == nil and F._h > openH, "open, taller")
    openH = F._h
    -- another section's click mid-way finishes this one first; the whole list's fold too
    NS._headers[1]._scripts.OnClick(NS._headers[1]); step(0.05)
    NS.topBar.fold._scripts.OnClick(NS.topBar.fold)
    assert(NS._sec() == nil and NS.db.collapsedSections.quests == true and F._scripts.OnUpdate, "finished, then the list folds")
    MOCK.now = MOCK.now + 1; F._scripts.OnUpdate(F, 1)
    NS.topBar.fold._scripts.OnClick(NS.topBar.fold); MOCK.now = MOCK.now + 1; F._scripts.OnUpdate(F, 1)
    NS.db.collapsedSections.quests = false; NS.Refresh(); MOCK.RunTimers()
    -- animations off, or on its own: it snaps
    NS.db.animations = false
    NS._headers[1]._scripts.OnClick(NS._headers[1]); MOCK.RunTimers()
    assert(NS._sec() == nil and NS.db.collapsedSections.quests == true)
    NS._headers[1]._scripts.OnClick(NS._headers[1]); MOCK.RunTimers()
    NS.db.animations = true
    NS.db.attachMinimap = false; NS.PlaceFrame(); NS.Refresh(); MOCK.RunTimers()
    NS._headers[1]._scripts.OnClick(NS._headers[1])
    assert(NS._sec() == nil and not driver._scripts.OnUpdate, "on its own: as before")
    MOCK.RunTimers()
    assert(NS.db.collapsedSections.quests == true)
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


PROG_WORLD = """
-- Questie with a few of the progression quests (Horde Onyxia, the Alliance Skeleton Key start)
PQ = {
  [4903] = { name = "Warlord's Command", startedBy = { { 9077 } }, finishedBy = { { 9077 } }, requiredLevel = 55, objectivesText = { "Slay Highlord Omokk." } },
  [4941] = { name = "Eitrigg's Wisdom", startedBy = { { 9077 } }, finishedBy = { { 3144 } }, requiredLevel = 55, preQuestSingle = { 4903 } },
  [4974] = { name = "For The Horde!", startedBy = { { 4949 } }, finishedBy = { { 4949 } }, requiredLevel = 55, preQuestSingle = { 4941 } },
  [6566] = { name = "What the Wind Carries", startedBy = { { 4949 } }, finishedBy = { { 4949 } }, requiredLevel = 55, preQuestSingle = { 4974 } },
  [6582] = { name = "The Test of Skulls, Scryer", startedBy = { { 10321 } }, finishedBy = { { 10321 } }, requiredLevel = 60 },
  [6583] = { name = "The Test of Skulls, Somnus", startedBy = { { 10321 } }, finishedBy = { { 10321 } }, requiredLevel = 60 },
  [6584] = { name = "The Test of Skulls, Chronalis", startedBy = { { 10321 } }, finishedBy = { { 10321 } }, requiredLevel = 60 },
  [5066] = { name = "A Call to Arms: The Plaguelands!", startedBy = { { 2198 } }, finishedBy = { { 10838 } }, requiredLevel = 50 },
  [5092] = { name = "Clear the Way", startedBy = { { 10838 } }, finishedBy = { { 10838 } }, requiredLevel = 50, preQuestSingle = { 5066, 5090, 5091 } },
  [7848] = { name = "Attunement to the Core (old)", startedBy = { { 14387 } }, finishedBy = { { 14387 } }, requiredLevel = 55 },
}
PN = { [9077] = { name = "Warlord Goretooth", zoneID = 46, spawns = { [46] = { { 65.4, 24.1 } } } }, [3144] = { name = "Eitrigg", zoneID = 1637 },
  [4949] = { name = "Thrall", zoneID = 1637 }, [10321] = { name = "Emberstrife", zoneID = 999, spawns = { [999] = { { -1, -1 } } } },
  [2198] = { name = "Crier Goodman", zoneID = 1519 }, [10838] = { name = "Commander Ashlam Valorfist", zoneID = 28 } }
ZONES = { [999] = "Dragonspire", [46] = "Burning Steppes", [1637] = "Orgrimmar", [15] = "Dustwallow Marsh", [1519] = "Stormwind City", [28] = "Western Plaguelands" }
MODULES = {
  QuestieDB = { IsDoable = function() return false end, QuestPointers = {},
    GetQuest = function(id) return PQ[id] and { name = PQ[id].name, Starts = {} } end,
    QueryNPCSingle = function(id, k) return PN[id] and PN[id][k] end, QueryObjectSingle = function() return nil end,
    QueryItemSingle = function() return nil end,
    QueryQuestSingle = function(id, k) return PQ[id] and PQ[id][k] end },
  QuestXP = { GetQuestLogRewardXP = function() return 0 end },
  TrackerUtils = { GetZoneNameByID = function(_, id) return ZONES[id] end },
  ZoneDB = { GetUiMapIdByAreaId = function(_, a) return ({ [46] = 1428, [15] = 1445 })[a] end,
    GetDungeonLocation = function(_, a) if a == 999 then return { { 15, 50, 60 } } end end },
}
QuestieLoader = { ImportModule = function(_, name) return MODULES[name] end }
Questie = { API = { RegisterOnReady = function(fn) fn() end } }
FACTION = "Horde"
UnitFactionGroup = function() return FACTION end
DONE = {}
C_QuestLog_done = function(id) return DONE[id] == true end
ITEMS = {}
"""
PROG_SETUP = """
NS.Questie.Init(); MOCK.RunTimers()
C_QuestLog.IsQuestFlaggedCompleted = C_QuestLog_done
C_Item.GetItemCount = function(id) return ITEMS[id] or 0 end
MOCK.level = 60
local PR = NS.Progression
local function T(key) return (PR.Track(key)) end
"""

@test("progression data: every quest of every track is defined once, every defined quest is used, track keys unique, items named")
def _():
    """
    local used, keys = {}, {}
    for _, inst in ipairs(NS.PROGRESSION) do
      for _, t in ipairs(inst.tracks) do
        assert(not keys[t.key], "track key twice: " .. t.key); keys[t.key] = true
        assert(NS.PROG_KINDS[t.kind], t.key .. ": kind " .. tostring(t.kind))
        if t.item then assert(NS.PROG_ITEMS[t.item], t.key .. ": item not named") end
        for _, step in ipairs(t.steps) do
          for _, id in ipairs((NS.Progression.StepQuests(step))) do
            assert(NS.PROG_QUESTS[id], t.key .. ": quest " .. id .. " not in PROG_QUESTS")
            used[id] = true
          end
        end
      end
    end
    for id in pairs(NS.PROG_QUESTS) do assert(used[id], "quest " .. id .. " defined but in no track") end
    """

@test("progression: not started, needs a level, ready to continue, in progress (its objective), a branch, completed", saved=PROG_WORLD, pre=PROG_SETUP)
def _():
    """
    local t = T("onyxia-horde")
    local r = PR.Evaluate(t)
    assert(r.status == "notstarted" and r.next == 1 and r.done == 0 and r.total == 12, r.status)
    local line = PR.NextLine(t, r)
    assert(line == "Next: Warlord's Command from Warlord Goretooth (Burning Steppes)", line)
    MOCK.level = 50
    r = PR.Evaluate(t)
    assert(r.status == "prereq" and r.level == 55, r.status)
    assert(PR.NextLine(t, r) == "Needs level 55: Warlord's Command", PR.NextLine(t, r))
    MOCK.level = 60
    DONE[4903] = true; DONE[4941] = true
    r = PR.Evaluate(t)
    assert(r.status == "ready" and r.next == 3 and r.done == 2, r.status)
    assert(PR.NextLine(t, r) == "Next: For The Horde! from Thrall (Orgrimmar)", PR.NextLine(t, r))
    -- in the log, with an objective left; then ready to turn in
    MOCK.quests = { { questID = 4974, title = "For The Horde!", level = 60, complete = false } }
    C_QuestLog.GetQuestObjectives = function() return { { text = "Rend Blackhand's head: 0/1", finished = false } } end
    r = PR.Evaluate(t)
    assert(r.status == "active", r.status)
    assert(PR.NextLine(t, r) == "For The Horde!: Rend Blackhand's head: 0/1", PR.NextLine(t, r))
    MOCK.quests[1].complete = true
    r = PR.Evaluate(t)
    assert(PR.NextLine(t, r) == "Turn in For The Horde!: Thrall (Orgrimmar)", PR.NextLine(t, r))
    MOCK.quests = {}
    -- (test 2) in the log means in the log's entries: GetLogIndexForQuestID answering for a quest
    -- that isn't there doesn't count
    local real = C_QuestLog.GetLogIndexForQuestID
    C_QuestLog.GetLogIndexForQuestID = function() return 1 end
    MOCK.now = MOCK.now + 1
    assert(PR.QuestState(4974) == "none" and PR.Evaluate(t).status == "ready")
    C_QuestLog.GetLogIndexForQuestID = real
    -- the three Tests of Skulls: all needed, in any order
    for _, id in ipairs({ 4974, 6566, 6567, 6568, 6569, 6570, 6582 }) do DONE[id] = true end
    r = PR.Evaluate(t)
    assert(r.next == 9 and r.steps[9].state == "partial" and r.status == "ready", tostring(r.next) .. " " .. r.status)
    assert(PR.NextLine(t, r):find("Somnus (+1 more) from Emberstrife", 1, true), PR.NextLine(t, r))
    for _, id in ipairs({ 6583, 6584, 6585, 6601 }) do DONE[id] = true end
    r = PR.Evaluate(t)
    assert(r.status == "ready" and r.next == 12 and r.done == 11, r.status)
    DONE[6602] = true
    r = PR.Evaluate(t)
    assert(r.status == "done" and r.complete and r.next == nil and r.done == 12, r.status)
    """

@test("progression: alternatives (one of three), a prerequisite missing, a key in your bags, the other faction's tracks hidden", saved=PROG_WORLD, pre=PROG_SETUP)
def _():
    """
    FACTION = "Alliance"
    local t = T("scholomance-key-alliance")
    assert(PR.Mine(t) and not PR.Mine(T("scholomance-key-horde")))
    local r = PR.Evaluate(t)
    assert(r.status == "notstarted" and r.next == 1, r.status)
    assert(PR.NextLine(t, r):find("A Call to Arms: The Plaguelands! (or another) from Crier Goodman", 1, true), PR.NextLine(t, r))
    DONE[5090] = true -- (the Ironforge one)
    r = PR.Evaluate(t)
    assert(r.steps[1].state == "done" and r.next == 2 and r.status == "ready", r.status)
    -- a quest you skipped ahead of: the next step is after the furthest one done
    DONE[5090] = nil; DONE[5097] = true
    r = PR.Evaluate(t)
    assert(r.next == 4, tostring(r.next))
    -- Clear the Way needs one of the three: none done, so it's blocked
    DONE[5097] = nil
    local ok, missing = PR.PrereqsDone(5092)
    assert(ok == false and #missing == 3)
    -- the key itself in your bags: done, whatever the quests say
    ITEMS[13704] = 1
    r = PR.Evaluate(t)
    assert(r.status == "done" and r.hasItem == true, r.status)
    assert(PR.NextLine(t, r) == "Skeleton Key in your bags")
    """

@test("progression: unknown when the game can't tell (never done or not done); marks by hand; By hand counts only marks", saved=PROG_WORLD, pre=PROG_SETUP)
def _():
    """
    local t = T("moltencore-attunement")
    C_QuestLog.IsQuestFlaggedCompleted = nil
    local r = PR.Evaluate(t)
    assert(r.status == "unknown" and not r.complete, r.status)
    assert(PR.QuestState(7848) == "unknown")
    PR.SetMarked(7848, true)
    r = PR.Evaluate(t)
    assert(r.status == "done", r.status)
    PR.SetMarked(7848, false)
    -- By hand: the game says done, but only your marks count
    C_QuestLog.IsQuestFlaggedCompleted = C_QuestLog_done
    DONE[7848] = true
    PR.SetManual("moltencore-attunement", true)
    r = PR.Evaluate(t)
    assert(r.status == "manual" and r.done == 0, r.status)
    assert(PR.NextLine(t, r) == "0/1 steps marked done", PR.NextLine(t, r))
    PR.SetMarked(7848, true)
    assert(PR.Evaluate(t).status == "done")
    -- per character
    assert(HereaboutsCharDB.progression.manual["moltencore-attunement"] and HereaboutsCharDB.progression.marks[7848])
    """

@test("progression: checked against Questie (a renamed quest is flagged); the tracker's section; the window; kept by Reset", saved=PROG_WORLD, pre=PROG_SETUP)
def _():
    """
    local flags = PR.Verify()
    assert(flags[7848] and flags[7848]:find("Attunement to the Core (old)", 1, true), "Questie's name differs")
    assert(flags[4903] == nil, "the same name: no flag")
    assert(flags[7761] == "Questie doesn't know this quest")
    -- nothing followed: no section
    NS.db.hidden = false; NS.db.collapsedSections = {}
    NS.Refresh("full"); MOCK.RunTimers()
    local function shown(txt)
      for _, x in ipairs(NS._titles) do if x:IsShown() and x.text and x.text._text == txt then return true end end
      for _, x in ipairs(NS._headers) do if x:IsShown() and x.text and x.text._text and x.text._text:find(txt, 1, true) then return true end end
    end
    assert(not shown("Progression"))
    PR.SetEnabled("onyxia-horde", true); PR.SetEnabled("moltencore-attunement", true)
    NS.Refresh("full"); MOCK.RunTimers()
    assert(shown("Progression") and shown("Onyxia's Lair: Drakefire Amulet") and shown("Molten Core: Attunement to the Core"))
    -- completed: off the tracker
    DONE[7848] = true
    NS.Refresh("full"); MOCK.RunTimers()
    assert(not shown("Molten Core: Attunement to the Core") and shown("Onyxia's Lair: Drakefire Amulet"))
    -- the window: built and filled without errors, every instance open
    for _, inst in ipairs(NS.PROGRESSION) do PR.Saved().open[inst.key] = true end
    NS.OpenProgression("onyxia")
    assert(#NS.errors == 0, NS.errors[1] and NS.errors[1].msg)
    -- Reset keeps what you follow
    NS.ResetDB()
    assert(PR.IsEnabled("onyxia-horde"))
    SlashCmdList.XPPLANNER("progression")
    PRINTS = {}
    SlashCmdList.XPPLANNER("progression probe")
    local all = table.concat(PRINTS, " | ")
    assert(all:find("progression probe: level 60, Horde", 1, true) and all:find("7848 Attunement to the Core (old): flagged true, log index nil, in log no", 1, true), all)
    assert(#NS.errors == 0, NS.errors[1] and NS.errors[1].msg)
    """


@test("dungeon chains (3.2.1): quests Questie files under a dungeon's own area count (The Stone Circle in Sunken Temple); the Scepter of the Shifting Sands chain doesn't", saved=PROG_WORLD, pre=PROG_SETUP)
def _():
    """
    local function has(track, id)
      for _, s in ipairs(track.steps) do
        if s == id or (type(s) == "table" and s.quest == id) then return true end
        if type(s) == "table" and s.all then for _, x in ipairs(s.all) do if x == id then return true end end end
      end
      return false
    end
    for _, k in ipairs({ "dq-sunkentemple-3446-a", "dq-sunkentemple-3446-h" }) do
      local t = T(k)
      assert(t and has(t, 3444) and has(t, 3446), k)
    end
    assert(T("dq-sunkentemple-1445-h") and T("dq-sunkentemple-1475-a"))
    for _, inst in ipairs(NS.PROGRESSION) do
      for _, t in ipairs(inst.tracks or {}) do
        assert(not has(t, 8733) and not has(t, 8743), t.key)
      end
    end
    """


@test("dungeon chains (3.2.1): WoW: Forever's own dungeons from NeedRoll's lists; a ticked \"Other quests\" split by faction stays ticked", saved=PROG_WORLD + """
HereaboutsDB = { progression = { enabled = { ["dq-zulfarrak-other"] = true, ["dq-stratholme-other"] = false } } }
HereaboutsCharDB = { progression = { manual = { ["dq-zulfarrak-other"] = true } } }
""", pre=PROG_SETUP)
def _():
    """
    local keys = {}
    for _, inst in ipairs(NS.PROGRESSION) do keys[inst.key] = inst end
    for _, k in ipairs({ "hallofthanes", "ruinsoflordaeron", "excavationsite", "cityofdalaran", "drownedcity",
        "kroldokstronghold", "alcazprison", "blackmawhold", "shapersterrace" }) do
      assert(keys[k] and #keys[k].tracks > 0, k)
    end
    -- Alcaz Prison's Kor'kron chain, from NeedRoll (Questie's DB doesn't have it)
    local found
    for _, t in ipairs(keys.alcazprison.tracks) do
      for _, s in ipairs(t.steps) do if s == 95283 or s == 95483 then found = t end end
    end
    assert(found and found.faction == "Horde", "The Missing Kor'kron")
    assert(NS.PROG_QUESTS[95483] == "Thrall Needs to Know")
    -- the old shared keys moved to the faction tracks
    assert(PR.IsEnabled("dq-zulfarrak-other-a") and PR.IsEnabled("dq-zulfarrak-other-h"))
    assert(PR.Saved().enabled["dq-zulfarrak-other"] == nil)
    assert(PR.Saved().enabled["dq-stratholme-other-h"] == false)
    assert(PR.IsManual("dq-zulfarrak-other-a") and PR.IsManual("dq-zulfarrak-other-h"))
    """


@test("raids (3.2.1): Naxxramas' attunement is any one of the three Dread Citadel quests", saved=PROG_WORLD, pre=PROG_SETUP)
def _():
    """
    local t, inst = PR.Track("naxxramas-attunement")
    assert(t and inst.kind == "raid" and inst.area == 3456)
    assert(PR.Evaluate(t).status ~= "done")
    DONE[9122] = true
    local r = PR.Evaluate(t)
    assert(r.status == "done", r.status)
    NS.OpenProgression("naxxramas")
    assert(#NS.errors == 0, NS.errors[1] and NS.errors[1].msg)
    """


@test("dungeon chains (3.1.0 test 3): class quests only for that class; quests on their own count in any order; chains through two dungeons listed under both", saved=PROG_WORLD, pre=PROG_SETUP)
def _():
    """
    -- the paladin's Test of Righteousness: not for a warrior (the mock's class)
    local tor = T("dq-deadmines-1806-a")
    assert(tor and tor.classes == 2)
    FACTION = "Alliance"
    assert(not PR.Mine(tor), "a warrior doesn't see a paladin chain")
    UnitClass = function() return "Paladin", "PALADIN" end
    assert(PR.Mine(tor))
    UnitClass = function() return "Warrior", "WARRIOR" end
    -- Wailing Caverns' other quests (Alliance): each optional, any order
    local other = T("dq-wailingcaverns-other-a")
    assert(other and other.loose)
    local r = PR.Evaluate(other)
    assert(r.status == "notstarted" and r.total == #other.steps and r.next == 1, r.status)
    local second = other.steps[2].quest
    MOCK.quests = { { questID = second, title = "x", level = 20, complete = false } }
    r = PR.Evaluate(other)
    assert(r.status == "active" and r.next == 2, r.status .. " " .. tostring(r.next))
    MOCK.quests = {}
    DONE[second] = true
    r = PR.Evaluate(other)
    assert(r.status == "ready" and r.done == 1 and r.next == 1, r.status)
    for _, s in ipairs(other.steps) do DONE[s.quest] = true end
    r = PR.Evaluate(other)
    assert(r.status == "done" and r.complete)
    -- a chain with an optional side quest: done without it (the Defias Brotherhood, Red Silk Bandanas)
    local defias = T("dq-deadmines-166-a")
    for _, s in ipairs(defias.steps) do if type(s) == "number" then DONE[s] = true end end
    r = PR.Evaluate(defias)
    assert(r.status == "done" and r.done == r.total, r.status)
    -- PROG_ALSO points at real tracks, for other dungeons
    for inst, keys in pairs(NS.PROG_ALSO) do
      for _, k in ipairs(keys) do
        local t, home = PR.Track(k)
        assert(t and home.key ~= inst, k)
      end
    end
    """


@test("progression (3.1.0 test 4): a click on a quest sets a waypoint: its giver, a giver inside a dungeon at the entrance, nothing for one done", saved=PROG_WORLD, pre=PROG_SETUP)
def _():
    """
    local set
    UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { m = m, x = x, y = y } end }
    C_Map.SetUserWaypoint = function(p) set = p end
    assert(PR.ShowOnMap(4903) == true and set and set.m == 1428 and math.abs(set.x - 0.654) < 1e-9 and math.abs(set.y - 0.241) < 1e-9,
      "Warlord Goretooth's spot")
    assert(PRINTS[#PRINTS]:find("pick up Warlord's Command", 1, true), PRINTS[#PRINTS])
    set = nil
    assert(PR.ShowOnMap(6582) == true and set and set.m == 1445 and set.x == 0.5 and set.y == 0.6, "the dungeon's entrance")
    assert(PRINTS[#PRINTS]:find("Emberstrife, inside Dragonspire", 1, true), PRINTS[#PRINTS])
    set = nil
    DONE[4903] = true
    assert(PR.ShowOnMap(4903) == false and set == nil)
    assert(PRINTS[#PRINTS]:find("already done", 1, true))
    """


@test("progression (3.1.0 test 5): taking a quest of a chain follows the chain (not one you unticked, not Other quests, not with the setting off)", saved=PROG_WORLD, pre=PROG_SETUP)
def _():
    """
    assert(NS.db.progressionAutoFollow == true)
    -- Warlord's Command: the Horde Drakefire Amulet
    MOCK.quests = { { questID = 4903, title = "Warlord's Command", level = 60 } }
    MOCK.Fire("QUEST_ACCEPTED", 4903)
    assert(PR.IsEnabled("onyxia-horde"), "followed")
    assert(PRINTS[#PRINTS]:find("following Onyxia's Lair: Drakefire Amulet", 1, true), PRINTS[#PRINTS])
    -- unticked: stays unticked
    PR.SetEnabled("onyxia-horde", false)
    MOCK.Fire("QUEST_ACCEPTED", 4941)
    assert(not PR.IsEnabled("onyxia-horde") and PR.Saved().enabled["onyxia-horde"] == false)
    -- a quest of an Other quests list: not followed
    FACTION = "Alliance"
    local other = T("dq-wailingcaverns-other-a")
    MOCK.Fire("QUEST_ACCEPTED", other.steps[1].quest)
    assert(not PR.IsEnabled(other.key))
    -- setting off
    NS.db.progressionAutoFollow = false
    MOCK.Fire("QUEST_ACCEPTED", 65)
    assert(not PR.IsEnabled("dq-deadmines-166-a"))
    -- at login: the quests already in your log
    NS.db.progressionAutoFollow = true
    MOCK.quests = { { questID = 132, title = "The Defias Brotherhood", level = 18 } }
    assert(PR.FollowLog() == 1 and PR.IsEnabled("dq-deadmines-166-a"))
    """


@test("progression (3.1.0 test 6): under each followed track, its quest: in your log (focusable, no objectives), or where to pick it up", saved=PROG_WORLD, pre=PROG_SETUP)
def _():
    """
    NS.db.hidden = false; NS.db.collapsedSections = {}
    PR.SetEnabled("onyxia-horde", true)
    DONE[4903] = true; DONE[4941] = true
    MOCK.quests = { { questID = 4974, title = "For The Horde!", level = 60, complete = false } }
    C_QuestLog.GetQuestObjectives = function() return { { text = "Rend Blackhand's head: 0/1", finished = false } } end
    C_SuperTrack = { GetSuperTrackedQuestID = function() return 4974 end }
    NS.Refresh("full"); MOCK.RunTimers()
    local quest
    for _, x in ipairs(NS._titles) do if x:IsShown() and x.text._text and x.text._text:find("For The Horde!", 1, true) then quest = x end end
    local n = 0
    for _, l in ipairs(NS._lines) do if l:IsShown() and l._text and l._text:find("Rend Blackhand's head: 0/1", 1, true) then n = n + 1 end end
    assert(quest and n == 1, "the quest under the track, its objective only in Active Quests (test 7): " .. n)
    assert(quest.baseColor and quest.baseColor[1] == NS._focusColor[1], "focused: the focus colour")
    -- not in your log yet: where to pick it up; a click puts a waypoint there
    MOCK.quests = {}
    DONE[4974] = true
    NS.Refresh("full"); MOCK.RunTimers()
    local pick
    for _, l in ipairs(NS._lines) do if l:IsShown() and l._text and l._text:find("Pick up: Thrall (Orgrimmar)", 1, true) then pick = l end end
    assert(pick, "where to pick up What the Wind Carries")
    """


@test("3.2.0: a tip, once per account, to pair it with Siobi Minimap (not when it's loaded)")
def _():
    """
    local function count() local n = 0; for _, l in ipairs(PRINTS) do if l:find("use Hereabouts with Siobi Minimap", 1, true) then n = n + 1 end end; return n end
    assert(count() == 1 and NS.db.pairTipShown == true, "shown after login")
    MOCK.Fire("PLAYER_LOGIN"); MOCK.RunTimers()
    assert(count() == 1, "never again")
    """


@test("3.2.0: no pairing tip with Siobi Minimap loaded")
def _():
    """
    NS.db.pairTipShown = nil; PRINTS = {}
    C_AddOns.IsAddOnLoaded = function(n) return n == "SiobiMinimap" end
    MOCK.Fire("PLAYER_LOGIN"); MOCK.RunTimers()
    for _, l in ipairs(PRINTS) do assert(not l:find("use Hereabouts with Siobi Minimap", 1, true), "no tip") end
    assert(NS.db.pairTipShown == nil)
    C_AddOns.IsAddOnLoaded = function() return false end
    MOCK.Fire("PLAYER_LOGIN"); MOCK.RunTimers()
    assert(NS.db.pairTipShown == true, "(the same login, without it: the tip)")
    """


@test("animations (3.3.6): a redraw mid-flash with that objective's line gone leaves no gold bar behind (seen at login)")
def _():
    """
    NS.db.animations = true; NS.db.activeZoneOnly = false
    local order = NS.SectionOrder
    NS.SectionOrder = function() return { "quests" } end   -- (only the quests: no other section reuses the lines)
    local glows = {}
    local sg = MOCK.methods.SetGradient
    MOCK.methods.SetGradient = function(t, _, c)
      if c and c.r == 1 and c.g == 0.85 and c.b == 0.3 then glows[t] = true end
    end
    local function Q(id, text) return { questID = id, title = "Q" .. id, level = 60, xp = 1, complete = false,
      objectives = { { text = text, finished = false } }, zone = nil } end
    -- two quests above the one that progresses: its line comes after theirs
    local function All(t) return { Q(1, "A: 1/5"), Q(2, "B: 1/5"), Q(7, t) } end
    NS.Render(NS.BuildSuggestions(All("Souls Freed: 0/15")))
    NS.Render(NS.BuildSuggestions(All("Souls Freed: 9/15")))   -- (the count arrives: it flashes)
    MOCK.now = MOCK.now + 0.1
    NS.Render(NS.BuildSuggestions(All("Souls Freed: 9/15")))   -- (a redraw during it: still lit)
    local lit = 0
    for t in pairs(glows) do if t:IsShown() then lit = lit + 1 end end
    assert(lit == 1, "the flash glows: " .. lit)
    MOCK.now = MOCK.now + 0.2
    -- mid-flash, redrawn with fewer lines (that quest gone: turned in, or its section shorter)
    NS.Render(NS.BuildSuggestions({ Q(1, "A: 1/5") }))
    for t in pairs(glows) do assert(not t:IsShown(), "a glow left on with its line gone") end
    MOCK.methods.SetGradient = sg; NS.SectionOrder = order
    """

if __name__ == '__main__':
    print(f"\n{count - len(failures)}/{count} passed")
    sys.exit(1 if failures else 0)
