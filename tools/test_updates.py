"""Simulated-client checks for the new-version notice: several clients talking to each other."""

import sys
from pathlib import Path

from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parent.parent
FILES = ["Core/Init.lua", "Core/Updates.lua"]

HARNESS = r"""
PB = { L = {} }
PocketBankDB = { chars = {}, settings = {} }
NOW, CLOCK = 1000, 1800000000
COMBAT, INSTANCE, GUILD, GROUP, RAID = false, false, true, 0, false
SENT, TIMERS, TICKERS, FRAMES, CHANGES = {}, {}, {}, {}, 0
RESULT = 0
SlashCmdList = {}
Enum = { SendAddonMessageResult = { Success = 0, InvalidChatType = 4 } }
function print() end
function time() return CLOCK end
function GetTime() return NOW end
function InCombatLockdown() return COMBAT end
function IsInInstance() return INSTANCE end
function IsInGuild() return GUILD end
function IsInGroup() return GROUP > 0 end
function IsInRaid() return RAID end
function GetNumGroupMembers() return GROUP end
C_AddOns = { GetAddOnMetadata = function(_, field) return field == "Version" and VERSION or nil end }
C_ChatInfo = {
    RegisterAddonMessagePrefix = function(prefix) PREFIX = prefix return 0 end,
    SendAddonMessage = function(prefix, text, channel)
        SENT[#SENT + 1] = { prefix = prefix, text = text, channel = channel }
        return RESULT
    end,
}
C_Timer = {
    After = function(delay, fn) TIMERS[#TIMERS + 1] = { at = NOW + delay, fn = fn } end,
    NewTicker = function(every, fn) TICKERS[#TICKERS + 1] = { every = every, at = NOW + every, fn = fn } end,
}
function CreateFrame()
    local frame = { events = {} }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:SetScript(_, fn) self.fn = fn end
    FRAMES[#FRAMES + 1] = frame
    return frame
end
function Fire(event, ...)
    for _, frame in ipairs(FRAMES) do
        if frame.events[event] then frame.fn(frame, event, ...) end
    end
end
function Advance(seconds)
    NOW, CLOCK = NOW + seconds, CLOCK + seconds
    local due = TIMERS
    TIMERS = {}
    for _, timer in ipairs(due) do
        if timer.at <= NOW then timer.fn() else TIMERS[#TIMERS + 1] = timer end
    end
    for _, ticker in ipairs(TICKERS) do
        while ticker.at <= NOW do ticker.at = ticker.at + ticker.every ticker.fn() end
    end
end
"""

failures = []


def check(condition, message):
    print(("PASS " if condition else "FAIL ") + message)
    if not condition:
        failures.append(message)


class Client:
    def __init__(self, version, addon="PocketBank", setup=""):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute(HARNESS)
        self.lua.globals().VERSION = version
        self.lua.execute(setup)
        for name in FILES:
            chunk = self.lua.eval("loadstring")((ROOT / name).read_text(encoding="utf-8"), name)
            chunk(addon, self.lua.globals().PB)
        self.lua.execute('PB.RegisterCallback("UPDATE_CHANGED", function() CHANGES = CHANGES + 1 end)')
        self.lua.execute('Fire("PLAYER_LOGIN")')

    def get(self, expression):
        return self.lua.eval(expression)

    def run(self, code):
        self.lua.execute(code)

    def take(self):
        sent = [(m.prefix, m.text, m.channel) for m in self.lua.globals().SENT.values()]
        self.run("SENT = {}")
        return sent

    def hear(self, message):
        self.lua.globals().Fire("CHAT_MSG_ADDON", *message, "Someone")

    def available(self):
        return self.get("PB.Updates.Available()")


def test_two_players():
    old, new = Client("v0.9.0"), Client("v0.10.0")
    for client in (old, new):
        check(client.take() == [], "nothing is sent while the game is still loading")
        client.run("Advance(46)")
    news = new.take()
    check({channel for _, _, channel in news} == {"GUILD", "YELL"}, "guild and nearby players are told")
    check(news[0][1] == "PocketBank 0.10.0", "only the addon name and its version travel")
    for message in news:
        old.hear(message)
    check(old.available() == "0.10.0", "the older copy learns about 0.10.0 (10 is newer than 9)")
    old.run("CHANGES = 0")
    old.hear(news[0])
    check(old.get("CHANGES") == 0, "hearing it again changes nothing")
    for message in old.take():
        new.hear(message)
    check(new.available() is None, "the newer copy has nothing to announce to its player")


def test_reply():
    new = Client("v0.10.0")
    new.run("Advance(46)")
    new.take()
    new.run("Advance(30)")
    new.hear(("CampfireVer", "PocketBank 0.9.0", "GUILD"))
    new.hear(("CampfireVer", "PocketBank 0.9.0", "GUILD"))
    check(new.take() == [], "the answer waits a few seconds")
    new.run("Advance(13)")
    check(new.take() == [("CampfireVer", "PocketBank 0.10.0", "GUILD")], "one answer, on the same channel")
    new.run("Advance(30)")
    new.hear(("CampfireVer", "PocketBank 0.9.0", "GUILD"))
    new.run("Advance(1)")
    new.hear(("CampfireVer", "PocketBank 0.10.0", "GUILD"))
    new.run("Advance(12)")
    check(new.take() == [], "silent when somebody else has already answered")
    new.hear(("CampfireVer", "PocketBank 0.9.0", "WHISPER"))
    new.run("Advance(13)")
    check(new.take() == [], "whispers are never answered")


def test_quiet():
    busy = Client("v0.9.0", setup="COMBAT = true")
    busy.run("Advance(46)")
    check(busy.take() == [], "silent in combat")
    busy.run("COMBAT = false; INSTANCE = true; Advance(600)")
    check(busy.take() == [], "silent inside instances")
    busy.run("INSTANCE = false; GUILD = false; Advance(600)")
    check(busy.take() == [("CampfireVer", "PocketBank 0.9.0", "YELL")], "no guild message without a guild")
    busy.run("RESULT = 4; Advance(600)")
    busy.take()
    busy.run("RESULT = 0; Advance(600)")
    check(busy.take() == [], "a channel the game refuses is not tried again")

    off = Client("v0.9.0", setup="PocketBankDB.settings.updates = false")
    off.run("Advance(700)")
    off.hear(("CampfireVer", "PocketBank 0.10.0", "GUILD"))
    check(off.take() == [] and off.available() is None, "turned off: neither sends nor shows anything")
    off.run("PB.Updates.SetEnabled(true)")
    check(off.get("PB.Updates.IsEnabled()") is True, "it can be turned on again")

    dev = Client("dev", addon="PocketBankDev")
    dev.run("Advance(700)")
    dev.hear(("CampfireVer", "PocketBank 0.10.0", "GUILD"))
    check(dev.take() == [] and dev.available() is None, "development copies take no part")


def test_group():
    client = Client("v0.9.0", setup="GUILD = false")
    client.run("Advance(46)")
    client.take()
    client.run('GROUP = 2; Fire("GROUP_ROSTER_UPDATE"); Advance(13)')
    check(client.take() == [("CampfireVer", "PocketBank 0.9.0", "PARTY")], "a new party member is told")
    client.run('Fire("GROUP_ROSTER_UPDATE"); Advance(13)')
    check(client.take() == [], "other party changes send nothing")
    client.run('GROUP, RAID = 6, true; Fire("GROUP_ROSTER_UPDATE"); Advance(13)')
    check(client.take() == [("CampfireVer", "PocketBank 0.9.0", "RAID")], "raids use the raid channel")


def test_bad_messages():
    client = Client("v0.9.0")
    for text in ("", "PocketBank", "PocketBank x.y.z", "PocketBank 9999.0.0", "PocketBank 0.10.0 extra",
                 "FishForever 0.14.0", "PocketBank 55.0.0", "PocketBank 0.9.0", "PocketBank 0.8.0"):
        client.hear(("CampfireVer", text, "YELL"))
    client.hear(("Other", "PocketBank 0.10.0", "YELL"))
    check(client.available() is None, "malformed, foreign, impossible and older messages are ignored")
    client.hear(("CampfireVer", "PocketBank 0.11.0", "YELL"))
    client.hear(("CampfireVer", "PocketBank 0.10.0", "YELL"))
    check(client.available() == "0.11.0", "the highest version heard stays")
    client.run("CLOCK = CLOCK + 15 * 24 * 3600")
    check(client.available() is None, "a version nobody mentions for two weeks is forgotten")


def test_saved():
    saved = 'PocketBankDB.settings.newVersion = { version = "0.10.0", at = CLOCK - 60 }'
    check(Client("v0.9.0", setup=saved).available() == "0.10.0", "the notice survives a new session")
    updated = Client("v0.10.0", setup=saved)
    check(updated.available() is None, "it goes away after updating")
    check(updated.get("PocketBankDB.settings.newVersion") is None, "and leaves nothing saved")


def main():
    test_two_players()
    test_reply()
    test_quiet()
    test_group()
    test_bad_messages()
    test_saved()
    if failures:
        print(f"\n{len(failures)} check(s) failed")
        return 1
    print("\nall checks passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
