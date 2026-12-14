-- Laufzeittest: eigener Uhr-Rahmen (Mittel/Groß ohne LibDBIcon), Einrasten am Minimap-Kreis,
-- Grad-/Y-Regler der mittleren Uhr und Skalierung der großen Uhr (Clock.lua mit Frame-Attrappen).
local function NewFrame(name, parent)
    local frame = {name = name, parent = parent, shown = true, width = 0, height = 0, points = {},
        scale = 1, mouse = true, scripts = {}}
    local methods = {
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        SetShown = function(self, v) self.shown = v and true or false end,
        IsShown = function(self) return self.shown end,
        SetSize = function(self, w, h) self.width, self.height = w, h end,
        GetWidth = function(self) return self.width end,
        GetHeight = function(self) return self.height end,
        SetPoint = function(self, ...) self.points[#self.points + 1] = {...} end,
        SetAllPoints = function(self, other) self.points[#self.points + 1] = {'ALL', other} end,
        ClearAllPoints = function(self) self.points = {} end,
        SetParent = function(self, p) self.parent = p end,
        GetParent = function(self) return self.parent end,
        SetScale = function(self, s) self.scale = s end,
        GetEffectiveScale = function(self) return self.scale end,
        EnableMouse = function(self, v) self.mouse = v end,
        GetName = function(self) return self.name end,
        GetCenter = function(self) return self.cx, self.cy end,
        SetScript = function(self, k, f) self.scripts[k] = f end,
        GetFrameLevel = function() return 200 end,
        CreateTexture = function() return NewFrame('tex') end,
        CreateFontString = function() return NewFrame('fs') end,
    }
    return setmetatable(frame, {__index = function(_, key) return methods[key] or function() end end})
end

UIParent = NewFrame('UIParent'); UIParent.width, UIParent.height = 1920, 1080
Minimap = NewFrame('Minimap'); Minimap.width, Minimap.height = 140, 140; Minimap.cx, Minimap.cy = 1800, 960
CreateFrame = function(_, name, parent) return NewFrame(name, parent) end
local cursorX, cursorY = 0, 0
GetCursorPosition = function() return cursorX, cursorY end
math.atan2 = math.atan2 or math.atan

local registered = {}
local registerCount = 0
local lib = {radius = 5, tooltip = NewFrame('LibDBIconTooltip'), objects = registered}
function lib:IsRegistered(name) return registered[name] ~= nil end
function lib:Register(name)
    assert(not registered[name], 'doppelt registriert')
    registerCount = registerCount + 1
    registered[name] = NewFrame('LibDBIcon10_' .. name, Minimap)
end
function lib:Refresh(name, db)
    local b = registered[name]
    if b then b.shown = not db.hide end
end
function lib:GetMinimapButton(name) return registered[name] end
function lib:SetButtonToPosition(button, angle) button.angle = angle end

local modules = {}
local profile = {minimap = {hide = false, minimapPos = 90}, minimapPositions = {[32] = 270, [64] = 90},
    clockSize = 64, alarms = {}}
local Clock = {db = {profile = profile}, iconLibrary = lib,
    RegisterModule = function(_, spec) modules[#modules + 1] = spec end,
    NotifyOptions = function() end,
    IsBarClock = function() return false end,
}
function Clock:LargeHalfExtent() local s = self:GetLargeScale() return 95 / 2 * s, 95 / 2 * s end
local ns = {Clock = Clock, T = {}, Now = function() return 0 end,
    Broker = {NewDataObject = function(_, _, obj) return obj end}}
assert(loadfile('CantPlayForever/Modules/Clock/Clock.lua'))('CantPlayForever', ns)

local function near(a, b) return math.abs(a - b) < 0.01 end

-- Winkel: 0° oben im Uhrzeigersinn <-> LibDBIcon (0° Osten, gegen den Uhrzeigersinn)
assert(Clock.CompassToMinimapAngle(0) == 90, 'oben')
assert(Clock.CompassToMinimapAngle(90) == 0, 'rechts')
assert(Clock.CompassToMinimapAngle(180) == 270, 'unten')
assert(Clock.MinimapToCompassAngle(180) == 270, 'links')
assert(Clock.SnapMinimapAngle(93) == 90 and Clock.SnapMinimapAngle(138) == 135, 'rastet alle 45 Grad ein')
assert(Clock.SnapMinimapAngle(110) == 110, 'zwischen den Rastpunkten frei')

-- Mittlere Uhr: eigener Rahmen, kein LibDBIcon-Symbol, nicht Kind der Minimap
Clock.iconButton = Clock:CreateClockFrame()
local button = Clock.iconButton
assert(button.name == 'CantPlayForeverClock', 'Name ohne Minimap-/LibDBIcon-Muster')
Clock:UpdateClockPosition()
assert(not lib:IsRegistered('CantPlayForever'), 'mittel registriert kein LibDBIcon-Symbol')
assert(button.parent == UIParent, 'mittel hängt an UIParent')
local p = button.points[1]
assert(p[1] == 'CENTER' and p[2] == Minimap and near(p[4], 0) and near(p[5], 75), 'am Kreis oben (Norden)')

-- Grad-Regler und Y-Versatz
Clock:SetMediumCompassAngle(90)
p = button.points[1]
assert(near(p[4], 75) and near(p[5], 0), 'Grad-Regler 90 = rechts')
Clock:SetMediumOffsetY(12)
p = button.points[1]
assert(near(p[4], 75) and near(p[5], 12), 'Y-Versatz addiert')
Clock:SetMediumOffsetY(500)
assert(Clock:GetMediumOffsetY() == ns.MEDIUM_Y_MAX, 'Y-Versatz begrenzt')
assert(Clock:GetMediumCompassAngle() == 90, 'Grad-Regler liest zurück')

-- Ziehen am Kreis rastet ein (Cursor knapp neben Süden)
cursorX, cursorY = 1800 + 5, 960 - 100
Clock:MoveClockToCursor()
assert(Clock:GetMediumCompassAngle() == 180, 'Ziehen rastet unten ein: ' .. Clock:GetMediumCompassAngle())

-- Frei verschiebbar: Option aus, Position bleibt, Ziehen speichert Anteil
button.cx, button.cy = 960, 540
Clock:SetMediumOnMinimap(false)
assert(profile.mediumOnMinimap == false and profile.mediumFree, 'freie Position gespeichert')
p = button.points[1]
assert(p[2] == UIParent and near(p[4], 960) and near(p[5], 540), 'frei: bleibt an der Stelle')
cursorX, cursorY = 300, 200
Clock.dragOffsetX, Clock.dragOffsetY = 0, 0
Clock:MoveClockToCursor()
p = button.points[1]
assert(near(p[4], 300) and near(p[5], 200), 'frei gezogen')
assert(not lib:IsRegistered('CantPlayForever'), 'auch frei kein LibDBIcon-Symbol')

-- Große Uhr: Skalierung, Positionsversatz in Einheiten der skalierten Uhr
profile.clockSize = 95
Clock:SetLargeScale(1.5)
assert(button.scale == 1.5, 'große Uhr skaliert')
p = button.points[1]
assert(p[1] == 'TOP' and near(p[5], -(95 / 2 + 16 / 1.5)), 'Standardplatz oben, Rand bleibt 16 px')
profile.freeClock = {x = 0.5, y = 0.5}
Clock:UpdateClockPosition()
p = button.points[1]
assert(near(p[4], 960 / 1.5) and near(p[5], 540 / 1.5), 'freie Position durch Skalierung geteilt')
Clock:SetLargeScale(9)
assert(Clock:GetLargeScale() == ns.LARGE_SCALE_MAX, 'Skalierung begrenzt')

-- Klein: erst jetzt LibDBIcon-Symbol, Uhr-Rahmen liegt ohne Maus darauf
profile.clockSize = 32
Clock:UpdateClockPosition()
assert(lib:IsRegistered('CantPlayForever'), 'klein registriert LibDBIcon-Symbol')
assert(button.parent == Clock.minimapButton and button.mouse == false and button.scale == 1, 'klein: Rahmen auf dem Symbol')
assert(Clock.minimapButton.angle == 270, 'klein: eigener Winkel')
profile.clockSize = 64
profile.mediumOnMinimap = true
Clock:UpdateClockPosition()
assert(not Clock.minimapButton.shown, 'zurück auf mittel: Symbol versteckt')
assert(button.parent == UIParent and button.mouse == true, 'mittel wieder eigener Rahmen')

-- One for All & Co.: bei Mittel/Groß nicht mehr in lib.objects und nicht mehr Kind der Minimap
local mb = Clock.minimapButton
assert(registered.CantPlayForever == nil and not lib:IsRegistered('CantPlayForever'), 'mittel: aus lib.objects ausgetragen')
assert(mb.parent == UIParent, 'mittel: Symbol hängt nicht mehr an der Minimap')
profile.clockSize = 95
Clock:UpdateClockPosition()
assert(registered.CantPlayForever == nil, 'groß: bleibt ausgetragen')

-- Zurück auf klein: derselbe Knopf wird wieder eingetragen und gezeigt, kein zweites Register
profile.clockSize = 32
Clock:UpdateClockPosition()
assert(registered.CantPlayForever == mb and Clock.minimapButton == mb, 'klein: derselbe Knopf wieder eingetragen')
assert(registerCount == 1, 'kein zweites Register')
assert(mb.parent == Minimap and mb.shown, 'klein: wieder an der Minimap und sichtbar')
assert(button.parent == mb and button.mouse == false, 'klein: Uhr-Rahmen wieder auf dem Symbol')
profile.minimap.hide = true
profile.clockSize = 64
Clock:UpdateClockPosition()
profile.clockSize = 32
Clock:UpdateClockPosition()
assert(not mb.shown, 'klein, aber ausgeblendet: bleibt versteckt')
profile.minimap.hide = false

-- Start mit Mittel: ein schon vorhandener Eintrag wird entfernt
local foreign = NewFrame('LibDBIcon10_CantPlayForever', Minimap)
registered.CantPlayForever = foreign
Clock.minimapButton = nil
profile.clockSize = 64
for _, spec in ipairs(modules) do
    if spec.id == 'clock' and spec.OnInitialize then
        Clock.ApplyClockArt = function() end
        Clock.SetupClockDragging = function() end
        Clock.FormatClock = function() return '' end
        spec.OnInitialize(Clock)
    end
end
assert(registered.CantPlayForever == nil, 'Start mittel: Eintrag entfernt')
assert(not foreign.shown and foreign.parent == UIParent, 'Start mittel: Symbol versteckt und gelöst')
print('ClockPosition OK')
