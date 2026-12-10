-- Test der Option "Serverzeit" je Alarm (Alarms.lua): Uhr zeigt Ortszeit, Alarm klingelt nach Serverzeit.
date = os.date; time = os.time
local Clock = {}
local localHour, serverHour = 21, 20 -- Ortszeit = Serverzeit + 1 Stunde
local ns = {Clock = Clock, Now = function() return 1800000000 end,
    L = setmetatable({}, {__index = function(_, key) return key end})}
Clock.db = {profile = {useLocalTime = true, alarms = {}}}
function Clock:GetHourMinute() return localHour, 0 end
function Clock:GetToday() return 5, 2026, 12, 10 end
function GetGameTime() return serverHour, 0 end
C_DateAndTime = {GetCurrentCalendarTime = function() return {year = 2026, month = 12, monthDay = 10, hour = serverHour, minute = 0} end}
function Clock:LocalOffset() return 3600 end
local rung = {}
function Clock:Alert(message) rung[#rung + 1] = message end
for _, name in ipairs({'NotifyOptions', 'Print', 'OAPCounter', 'OAPLog', 'Debug', 'RegisterModule'}) do Clock[name] = function() end end
function Clock:IsModuleEnabled() return true end
assert(loadfile('CantPlayForever/Modules/Alarms/Alarms.lua'))('CantPlayForever', ns)

local daily = {true, true, true, true, true, true, true}
local server = {id = 1, name = 'Server', hour = 20, minute = 0, days = daily, everyMonth = true, everyYear = true,
    repeating = true, armed = true, serverTime = true}
local plain = {id = 2, name = 'Lokal', hour = 20, minute = 0, days = daily, everyMonth = true, everyYear = true,
    repeating = true, armed = true}
Clock.db.profile.alarms = {plain, server}

assert(Clock:AlarmOnServerTime(server) and not Clock:AlarmOnServerTime(plain), 'Option nur am Serverzeit-Alarm')
Clock:CheckAlarms()
assert(#rung == 1 and rung[1] == 'Server', 'nur der Serverzeit-Alarm klingelt um 20:00 Server: ' .. tostring(rung[1]))
assert(Clock:AlarmMinutesUntil(plain) == 23 * 60, 'Ortszeit-Alarm: 20:00 Ortszeit erst morgen')
assert(Clock:AlarmOffset(server) == 0 and Clock:AlarmOffset(plain) == 3600, 'Kalenderversatz je Alarm')

-- Uhr auf Serverzeit: der Haken aendert nichts
Clock.db.profile.useLocalTime = false
assert(not Clock:AlarmOnServerTime(server), 'bei Serverzeit-Anzeige ohne Wirkung')
Clock.db.profile.useLocalTime = true

-- Serverzeit-Alarm 20:30: in 30 Minuten (Serverzeit 20:00)
server.hour, server.minute = 20, 30
assert(Clock:AlarmMinutesUntil(server) == 30, 'Minuten bis zum Serverzeit-Alarm')
print('alarm servertime ok')
