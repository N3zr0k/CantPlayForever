local ADDON_NAME, ns = ...
if not ns.Clock then return end
local Clock, T, Now = ns.Clock, ns.T, ns.Now
local Broker = ns.Broker

-- date('*t') legt bei jedem Aufruf eine Tabelle an; Uhr, Zeiger und Tooltip
-- fragen mehrfach pro Sekunde ab. Daher einmal pro Sekunde zwischenspeichern.
local localAt, localHour, localMin, localSec
local function LocalClock()
    local now = time()
    if now ~= localAt then
        local info = date('*t', now)
        localAt, localHour, localMin, localSec = now, info.hour, info.min, info.sec
    end
    return localHour, localMin, localSec
end

function Clock:GetHourMinute()
    if self.db.profile.useLocalTime then
        local hour, minute = LocalClock()
        return hour, minute
    end
    return GetGameTime()
end

-- Sekunde passend zur gewaehlten Zeitquelle (Lokal- oder Serverzeit).
function Clock:GetSecond()
    if self.db.profile.useLocalTime then
        return select(3, LocalClock())
    end
    return Now() % 60
end

local labelHour, labelMinute, label24, labelText
function Clock:FormatClock()
    local hour, minute = self:GetHourMinute()
    local use24 = self.db.profile.use24Hour
    if hour ~= labelHour or minute ~= labelMinute or use24 ~= label24 then
        local shown = hour
        if not use24 then
            local twelve = hour % 12
            shown = twelve == 0 and 12 or twelve
        end
        labelHour, labelMinute, label24 = hour, minute, use24
        labelText = string.format('%02d:%02d', shown, minute)
    end
    return labelText
end

-- Im Tooltip wird auch der laufende Sekundenzeiger angezeigt.
function Clock:FormatTooltipTime()
    local hour, minute = self:GetHourMinute()
    local second = self:GetSecond()
    if not self.db.profile.use24Hour then
        local twelve = hour % 12
        hour = twelve == 0 and 12 or twelve
    end
    return string.format('%02d:%02d:%02d', hour, minute, second)
end

-- Die Original-TGA des Nutzers bildet bei 33..128 Pixeln (mittel 64, groß 95 mit derselben Grafik) den Kreis.
-- Bei 32px bleibt der LibDBIcon-Standardbutton erhalten. Unter 64px
-- wird zur besseren Lesbarkeit nur das Blizzard-Uhrsymbol dargestellt.
local LARGE_CLOCK_TEXTURE = 'Interface\\AddOns\\CantPlayForever\\Media\\ClockLarge'

local SMALL_CLOCK_ICON = 'Interface\\Icons\\INV_Misc_PocketWatch_01'

local SMALL_DIAMETER, MEDIUM_DIAMETER, LARGE_DIAMETER = 32, 64, 95

ns.SMALL_DIAMETER = SMALL_DIAMETER

local CLOCK_TEXT_MIN = 64

function Clock:UseBlizzardLook()
    -- Alle drei Größen verwenden dieselbe Blizzard-Optik (Globus + Ring), nur skaliert.
    return ns.RingAtlasInfo() ~= nil
        and type(_G.CreateFrame('Frame').SetClipsChildren) == 'function'
end

function Clock:GetClockDiameter()
    local p = self.db and self.db.profile
    local value = p and tonumber(p.clockSize) or nil
    if value == 32 or value == 64 or value == 95 then return value end
    if value then
        if value < 48 then return 32 end
        if value < 80 then return 64 end
        return 95
    end
    return p and p.smallClock and 32 or 64
end

function Clock:IsSmallClock()
    return self:GetClockDiameter() == SMALL_DIAMETER
end

-- Klein und mittel haben voneinander unabhängige gespeicherte Minimap-Winkel
-- im LibDBIcon-Format (0° = Osten, gegen den Uhrzeigersinn).
local DEFAULT_MINIMAP_ANGLES = { [32] = 270, [64] = 90 }

function Clock:SetClockSize(size)
    if size ~= SMALL_DIAMETER and size ~= MEDIUM_DIAMETER
        and size ~= LARGE_DIAMETER then return end
    local profile = self.db.profile
    local previous = self:GetClockDiameter()
    -- Nur das kleine LibDBIcon-Symbol schreibt minimap.minimapPos; die mittlere Uhr
    -- speichert ihren Winkel direkt in minimapPositions[64].
    if previous == SMALL_DIAMETER then
        profile.minimapPositions[previous] =
            (tonumber(profile.minimap.minimapPos) or DEFAULT_MINIMAP_ANGLES[previous]) % 360
    end
    profile.clockSize = size
    if size == SMALL_DIAMETER then
        profile.minimap.minimapPos =
            profile.minimapPositions[size] or DEFAULT_MINIMAP_ANGLES[size]
    end
    self:RefreshDisplay()
    self:NotifyOptions()
end

function Clock:ResetClockPosition()
    local size = self:GetClockDiameter()
    if size == LARGE_DIAMETER then
        -- nil bedeutet oberer Bildschirmrand, horizontal zentriert.
        -- Kein absoluter Pixelwert wird persistiert: auch Auflösungswechsel
        -- erhalten so den Abstand zum Bildschirmrand.
        self.db.profile.freeClock = nil
    else
        local angle = DEFAULT_MINIMAP_ANGLES[size]
        self.db.profile.minimapPositions[size] = angle
        if size == SMALL_DIAMETER then
            self.db.profile.minimap.minimapPos = angle
        else
            -- Mittel: zurück an den Minimap-Kreis (Norden, ohne Y-Versatz).
            self.db.profile.mediumOnMinimap = true
            self.db.profile.mediumOffsetY = 0
            self.db.profile.mediumFree = nil
        end
    end
    self:UpdateClockPosition()
    self:NotifyOptions()
end

-- Derselbe Schriftpfad für Uhrzeit und Countdown; eine dunkle Kontur
-- verbessert die Lesbarkeit auf dem dunklen, strukturierten Zifferblatt.
function Clock.ResizeClockFont(text, fontObject, size, maxWidth)
    local obj = _G[fontObject]
    if obj and type(obj.GetFont) == 'function' then
        local path = obj:GetFont()
        if path then
            text:SetFont(path, size, 'OUTLINE')
            local actualWidth = text:GetStringWidth() or 0
            if maxWidth and actualWidth > maxWidth and actualWidth > 0 then
                text:SetFont(path, math.max(8, size * maxWidth / actualWidth), 'OUTLINE')
            end
            return
        end
    end
    text:SetFontObject(fontObject)
end

-- Klein ist immer analog; Mittel und Groß folgen dem Schalter Analog/Digital.
function Clock:IsAnalogClock()
    if not self.db then return false end
    if self:IsBarClock() then return false end -- Balkenform ist immer digital
    return self:GetClockDiameter() == SMALL_DIAMETER or self.db.profile.clockStyle == 'analog'
end

-- Text und Layout nur bei Aenderung setzen: Sekunden-Ticks aendern meist weder
-- Uhrzeit noch Countdown noch Groesse, ClearAllPoints/SetFont/GetStringWidth
-- wuerden sonst jede Sekunde neu laufen.
local function PlaceText(self, region, text, x, y, size, maxWidth)
    if region.cpfText == text and region.cpfX == x and region.cpfY == y
        and region.cpfSize == size and region.cpfMaxW == maxWidth then
        if not region:IsShown() then region:Show() end
        return
    end
    region.cpfText, region.cpfX, region.cpfY = text, x, y
    region.cpfSize, region.cpfMaxW = size, maxWidth
    region:SetText(text)
    region:ClearAllPoints()
    region:SetPoint('CENTER', self.iconButton, 'CENTER', x, y)
    Clock.ResizeClockFont(region, 'GameFontHighlightLarge', size, maxWidth)
    region:Show()
end

local function HideText(region)
    region.cpfText = nil -- naechstes Anzeigen layoutet neu
    region:Hide()
end

-- Erzwingt neues Layout, z. B. nach Groessen- oder Schriftwechsel.
function Clock:InvalidateClockText()
    if self.clockText then self.clockText.cpfText = nil end
    if self.clockSeconds then self.clockSeconds.cpfText = nil end
end

function Clock:UpdateClock()
    local label = self:FormatClock()
    if self.dataObject then self.dataObject.text = label end
    if self.UpdateAnalogClock then self:UpdateAnalogClock() end
    if not self.clockText then return end
    if self.barActive then self:UpdateBarClock(); return end

    local diameter = self:GetClockDiameter()
    local k = diameter / 64
    if self:IsAnalogClock() then
        HideText(self.clockText)
        -- Mittel/Groß: Timer-Zahl bleibt sichtbar, liegt aber hinter den Zeigern
        -- (Zeiger sind Linien in einem Kind-Frame über dem Button).
        local countdown = diameter >= CLOCK_TEXT_MIN and self:CountdownText() or nil
        if self.clockSeconds then
            if countdown then
                PlaceText(self, self.clockSeconds, countdown, T.CD_X * k, T.CD_Y * k,
                    T.CD_SIZE * k, T.CD_MAXW * k)
            else
                HideText(self.clockSeconds)
            end
        end
        return
    end

    local small = diameter < CLOCK_TEXT_MIN
    -- Klein: nur die Uhrzeit, ohne Countdown-Zeile.
    local countdown = (not small) and self:CountdownText() or nil
    PlaceText(self, self.clockText, label, T.TEXT_X * k,
        (countdown and T.TEXT_Y_CD or T.TEXT_Y) * k,
        (countdown and T.TEXT_SIZE_CD or T.TEXT_SIZE) * k, small and 26 or T.TEXT_MAXW * k)
    if self.clockSeconds then
        if countdown then
            PlaceText(self, self.clockSeconds, countdown, T.CD_X * k, T.CD_Y * k,
                T.CD_SIZE * k, T.CD_MAXW * k)
        else
            HideText(self.clockSeconds)
        end
    end
end

-- Nur die kleine Uhr ist ein echtes Minimap-Symbol (LibDBIcon, Kind der Minimap).
-- Mittel und Groß benutzen einen eigenen Rahmen an UIParent (Name ohne "LibDBIcon",
-- "Button" oder "Minimap"), damit Sammel-Addons für Minimap-Symbole (ButtonBag,
-- AllInOne o. ä.) die Uhr nicht einsammeln. Die mittlere Uhr kann trotzdem am
-- Minimap-Kreis einrasten (Option), wird dann aber nur dort verankert, nicht eingehängt.
local function Clamp(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end

-- Einrastpunkte: am Minimap-Kreis alle 45° (mittlere Größe, Option "am Kreis") und, bei der
-- großen Uhr, oben mittig oder unten rechts. Sonst frei; klein bleibt LibDBIcon-Symbol.
local SNAP_MARGIN = 16
local SNAP_DISTANCE = 40 -- Pixel (groß)
local SNAP_ANGLE = 6     -- Grad (mittel)
local SNAP_STEP = 45     -- Grad zwischen den Einrastpunkten am Minimap-Kreis
local CLOCK_FRAME_NAME = 'CantPlayForeverClock'
local LARGE_SCALE_MIN, LARGE_SCALE_MAX = 0.5, 2
local MEDIUM_Y_MIN, MEDIUM_Y_MAX = -60, 60

ns.LARGE_SCALE_MIN, ns.LARGE_SCALE_MAX = LARGE_SCALE_MIN, LARGE_SCALE_MAX
ns.MEDIUM_Y_MIN, ns.MEDIUM_Y_MAX = MEDIUM_Y_MIN, MEDIUM_Y_MAX

-- Skalierung der großen Uhr (1 = 100 %). Alle Teile hängen am Uhr-Rahmen,
-- deshalb wachsen Ring, Symbole, Leuchten und Schrift über SetScale gemeinsam mit.
function Clock:GetLargeScale()
    local p = self.db and self.db.profile
    return Clamp(tonumber(p and p.largeScale) or 1, LARGE_SCALE_MIN, LARGE_SCALE_MAX)
end

function Clock:SetLargeScale(value)
    self.db.profile.largeScale = Clamp(tonumber(value) or 1, LARGE_SCALE_MIN, LARGE_SCALE_MAX)
    self:UpdateClockPosition()
    if self.UpdateCoverGlow then self:UpdateCoverGlow() end
end

-- Mittlere Uhr: am Minimap-Kreis einrasten (Standard) oder frei verschiebbar.
function Clock:IsMediumOnMinimap()
    return self.db.profile.mediumOnMinimap ~= false
end

function Clock:GetMediumOffsetY()
    return Clamp(tonumber(self.db.profile.mediumOffsetY) or 0, MEDIUM_Y_MIN, MEDIUM_Y_MAX)
end

function Clock:SetMediumOffsetY(value)
    self.db.profile.mediumOffsetY = Clamp(math.floor((tonumber(value) or 0) + 0.5), MEDIUM_Y_MIN, MEDIUM_Y_MAX)
    self:UpdateClockPosition()
end

-- Winkel in den Optionen: 0° = oben (Norden), im Uhrzeigersinn. Gespeichert wird weiterhin
-- im LibDBIcon-Format (0° = Osten, gegen den Uhrzeigersinn) in minimapPositions[64].
function Clock.CompassToMinimapAngle(compass)
    return (90 - (tonumber(compass) or 0)) % 360
end

function Clock.MinimapToCompassAngle(angle)
    return (90 - (tonumber(angle) or 90)) % 360
end

function Clock:GetMediumAngle()
    return (tonumber(self.db.profile.minimapPositions[MEDIUM_DIAMETER])
        or DEFAULT_MINIMAP_ANGLES[MEDIUM_DIAMETER]) % 360
end

function Clock:GetMediumCompassAngle()
    return math.floor(Clock.MinimapToCompassAngle(self:GetMediumAngle()) + 0.5) % 360
end

function Clock:SetMediumCompassAngle(compass)
    self.db.profile.minimapPositions[MEDIUM_DIAMETER] = Clock.CompassToMinimapAngle(compass)
    self:UpdateClockPosition()
    if self.UpdateCoverGlow then self:UpdateCoverGlow() end
end

-- Rastet auf den nächsten 45°-Punkt ein, wenn der Winkel nah genug daran liegt.
function Clock.SnapMinimapAngle(angle)
    local nearest = math.floor(angle / SNAP_STEP + 0.5) * SNAP_STEP
    if math.abs(angle - nearest) <= SNAP_ANGLE then return nearest % 360 end
    return angle % 360
end

-- Mitte eines Rahmens in UIParent-Koordinaten (berücksichtigt eigene Skalierung).
local function CenterInUIParent(frame)
    local cx, cy = frame:GetCenter()
    local scale, parentScale = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if not cx or not cy or not scale or not parentScale or parentScale <= 0 then return end
    return cx * scale / parentScale, cy * scale / parentScale
end

-- Speichert eine freie Position als Anteil der Bildschirmgröße (übersteht Auflösungswechsel).
-- key: 'freeClock' (groß) oder 'mediumFree' (mittel).
function Clock:SaveFreePosition(centerX, centerY, key, radiusX, radiusY)
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if not width or not height or width <= 0 or height <= 0 then return end
    if not radiusX then radiusX, radiusY = self:LargeHalfExtent() end
    local x = Clamp(centerX, radiusX, math.max(radiusX, width - radiusX))
    local y = Clamp(centerY, radiusY, math.max(radiusY, height - radiusY))
    self.db.profile[key or 'freeClock'] = {x = x / width, y = y / height}
end

-- Gleiche Kreisberechnung wie LibDBIcon (inkl. eckiger Minimap-Formen), Ergebnis in Minimap-Einheiten.
local MINIMAP_SHAPES = {
    ['ROUND'] = {true, true, true, true},
    ['SQUARE'] = {false, false, false, false},
    ['CORNER-TOPLEFT'] = {false, false, false, true},
    ['CORNER-TOPRIGHT'] = {false, false, true, false},
    ['CORNER-BOTTOMLEFT'] = {false, true, false, false},
    ['CORNER-BOTTOMRIGHT'] = {true, false, false, false},
    ['SIDE-LEFT'] = {false, true, false, true},
    ['SIDE-RIGHT'] = {true, false, true, false},
    ['SIDE-TOP'] = {false, false, true, true},
    ['SIDE-BOTTOM'] = {true, true, false, false},
    ['TRICORNER-TOPLEFT'] = {false, true, true, true},
    ['TRICORNER-TOPRIGHT'] = {true, false, true, true},
    ['TRICORNER-BOTTOMLEFT'] = {true, true, false, true},
    ['TRICORNER-BOTTOMRIGHT'] = {true, true, true, false},
}

function Clock:MinimapRingOffset(angle)
    local rad = math.rad(angle)
    local x, y, q = math.cos(rad), math.sin(rad), 1
    if x < 0 then q = q + 1 end
    if y > 0 then q = q + 2 end
    local shape = type(_G.GetMinimapShape) == 'function' and _G.GetMinimapShape() or 'ROUND'
    local quad = MINIMAP_SHAPES[shape] or MINIMAP_SHAPES.ROUND
    local radius = (self.iconLibrary and tonumber(self.iconLibrary.radius)) or 5
    local w = Minimap:GetWidth() / 2 + radius
    local h = Minimap:GetHeight() / 2 + radius
    if quad[q] then return x * w, y * h end
    local diagW, diagH = math.sqrt(2 * w ^ 2) - 10, math.sqrt(2 * h ^ 2) - 10
    return math.max(-w, math.min(x * diagW, w)), math.max(-h, math.min(y * diagH, h))
end

local MINIMAP_ICON_NAME = 'CantPlayForever'

-- Liste der LibDBIcon-Symbole (lib.objects); Sammler wie One for All lesen sie aus.
function Clock:GetIconObjects()
    local objects = self.iconLibrary and self.iconLibrary.objects
    return type(objects) == 'table' and objects or nil
end

-- Nur bei kleiner Uhr: LibDBIcon-Symbol anlegen bzw. wieder eintragen.
-- Wer die mittlere oder große Uhr benutzt, hat damit gar kein LibDBIcon-Symbol.
function Clock:EnsureMinimapButton()
    local lib = self.iconLibrary
    local mb = self.minimapButton
    if mb then
        -- Nach Mittel/Groß ausgetragen: denselben Knopf wieder eintragen (kein zweiter Rahmen
        -- mit gleichem Namen) und an die Minimap zurückhängen.
        local objects = self:GetIconObjects()
        if objects and objects[MINIMAP_ICON_NAME] == nil then
            objects[MINIMAP_ICON_NAME] = mb
            if mb:GetParent() ~= Minimap then mb:SetParent(Minimap) end
            if self.db then lib:Refresh(MINIMAP_ICON_NAME, self.db.profile.minimap) end
        end
        return mb
    end
    if not lib:IsRegistered(MINIMAP_ICON_NAME) then
        lib:Register(MINIMAP_ICON_NAME, self.dataObject, self.db.profile.minimap)
    end
    self.minimapButton = lib:GetMinimapButton(MINIMAP_ICON_NAME)
    return self.minimapButton
end

-- Mittel/Groß: LibDBIcon-Symbol verstecken, aus lib.objects austragen und von der Minimap
-- lösen, damit Minimap-Knopf-Sammler (One for All u. a.) es nicht mehr finden.
-- Läuft auch beim Start, falls der Eintrag schon besteht (z. B. aus früherem Laden).
function Clock:DetachMinimapButton()
    local objects = self:GetIconObjects()
    local mb = self.minimapButton or (objects and objects[MINIMAP_ICON_NAME])
    if not mb then return end
    self.minimapButton = mb
    if mb:IsShown() then mb:Hide() end
    if objects and objects[MINIMAP_ICON_NAME] == mb then objects[MINIMAP_ICON_NAME] = nil end
    if mb:GetParent() == Minimap then mb:SetParent(UIParent) end
end

-- Tooltip-Anker wie bei LibDBIcon (Bildschirmdrittel), aber mit skalierter Uhr.
local function TooltipAnchors(frame)
    local x, y = CenterInUIParent(frame)
    if not x or not y then return 'CENTER' end
    local hhalf = (x > UIParent:GetWidth() * 2 / 3) and 'RIGHT' or (x < UIParent:GetWidth() / 3) and 'LEFT' or ''
    local vhalf = (y > UIParent:GetHeight() / 2) and 'TOP' or 'BOTTOM'
    return vhalf .. hhalf, frame, (vhalf == 'TOP' and 'BOTTOM' or 'TOP') .. hhalf
end

function Clock:GetHoverTooltip()
    return (self.iconLibrary and self.iconLibrary.tooltip) or _G.GameTooltip
end

-- Eigener Uhr-Rahmen für Mittel und Groß; bei Klein liegt er (ohne Maus) auf dem LibDBIcon-Symbol.
function Clock:CreateClockFrame()
    if self.clockFrame then return self.clockFrame end
    local frame = CreateFrame('Button', CLOCK_FRAME_NAME, UIParent)
    frame.dataObject = self.dataObject
    frame.isMouseDown = false
    frame:SetSize(MEDIUM_DIAMETER, MEDIUM_DIAMETER)
    frame:SetPoint('CENTER', UIParent, 'CENTER', 0, 0)
    frame:RegisterForClicks('anyUp')
    frame:RegisterForDrag('LeftButton')
    frame:SetHighlightTexture(136477) -- Interface\Minimap\UI-Minimap-ZoomButton-Highlight (wie LibDBIcon)
    frame:SetScript('OnEnter', function(btn)
        if self.isDragging then return end
        local obj = btn.dataObject
        if obj and obj.OnTooltipShow then
            local tooltip = self:GetHoverTooltip()
            tooltip:SetOwner(btn, 'ANCHOR_NONE')
            tooltip:SetPoint(TooltipAnchors(btn))
            obj.OnTooltipShow(tooltip)
            tooltip:Show()
        end
    end)
    frame:SetScript('OnLeave', function(btn)
        self:GetHoverTooltip():Hide()
        local obj = btn.dataObject
        if obj and obj.OnLeave then obj.OnLeave(btn) end
    end)
    frame:SetScript('OnClick', function(btn, mouse)
        local obj = btn.dataObject
        if obj and obj.OnClick then obj.OnClick(btn, mouse) end
    end)
    self.clockFrame = frame
    return frame
end

function Clock:PlaceMediumOnMinimap(button)
    local angle = self:GetMediumAngle()
    local x, y = self:MinimapRingOffset(angle)
    -- Minimap-Einheiten in Einheiten der Uhr umrechnen (die Minimap kann skaliert sein).
    local mapScale, ownScale = Minimap:GetEffectiveScale(), button:GetEffectiveScale()
    local k = (mapScale and ownScale and ownScale > 0) and mapScale / ownScale or 1
    button:SetPoint('CENTER', Minimap, 'CENTER', x * k, y * k + self:GetMediumOffsetY())
end

function Clock:PlaceFree(button, key, radiusX, radiusY, scale)
    local free = self.db.profile[key]
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if not width or not height or width <= 0 or height <= 0 then return false end
    if type(free) ~= 'table' then return false end
    local cx = (tonumber(free.x) or 0.5) * width
    local cy = (tonumber(free.y) or 0.5) * height
    self:SaveFreePosition(cx, cy, key, radiusX, radiusY)
    free = self.db.profile[key]
    button:SetPoint('CENTER', UIParent, 'BOTTOMLEFT', free.x * width / scale, free.y * height / scale)
    return true
end

function Clock:UpdateClockPosition()
    local button = self.iconButton
    if not (button and self.db and Minimap) then return end
    local profile = self.db.profile
    local size = self:GetClockDiameter()
    button:ClearAllPoints()
    if size == SMALL_DIAMETER then
        -- Klein: der Uhr-Rahmen liegt ohne eigene Maus auf dem LibDBIcon-Symbol.
        local mb = self:EnsureMinimapButton()
        button:SetScale(1)
        button:SetParent(mb)
        button:SetAllPoints(mb)
        button:EnableMouse(false)
        local angle = (tonumber(profile.minimapPositions[size])
            or DEFAULT_MINIMAP_ANGLES[size]) % 360
        profile.minimap.minimapPos = angle
        self.iconLibrary:SetButtonToPosition(mb, angle)
        return
    end
    -- Uhr-Rahmen zuerst lösen, dann das Symbol austragen.
    button:SetParent(UIParent)
    button:EnableMouse(true)
    self:DetachMinimapButton()
    if size == LARGE_DIAMETER then
        local scale = self:GetLargeScale()
        button:SetScale(scale)
        local free = profile.freeClock
        if type(free) == 'table' and free.snap == 'bottomright' then
            button:SetPoint('BOTTOMRIGHT', UIParent, 'BOTTOMRIGHT', -SNAP_MARGIN / scale, SNAP_MARGIN / scale)
        elseif type(free) ~= 'table' then
            -- Frei verschiebbare große Uhr: Standard oben mittig, mit 16px Rand.
            if self:IsBarClock() then
                button:SetPoint('TOP', UIParent, 'TOP', 0, -SNAP_MARGIN / scale)
            else
                button:SetPoint('TOP', UIParent, 'TOP', 0, -(LARGE_DIAMETER / 2 + SNAP_MARGIN / scale))
            end
        else
            self:PlaceFree(button, 'freeClock', nil, nil, scale)
        end
    else
        button:SetScale(1)
        if self:IsMediumOnMinimap() or not self:PlaceFree(button, 'mediumFree',
            MEDIUM_DIAMETER / 2, MEDIUM_DIAMETER / 2, 1) then
            self:PlaceMediumOnMinimap(button)
        end
    end
end

-- Wechsel der Option "am Minimap-Kreis": beim Lösen bleibt die Uhr, wo sie gerade ist.
function Clock:SetMediumOnMinimap(enabled)
    local profile = self.db.profile
    if not enabled and self.iconButton and self:GetClockDiameter() == MEDIUM_DIAMETER then
        local x, y = CenterInUIParent(self.iconButton)
        if x and y then self:SaveFreePosition(x, y, 'mediumFree', MEDIUM_DIAMETER / 2, MEDIUM_DIAMETER / 2) end
    end
    profile.mediumOnMinimap = enabled and true or false
    self:UpdateClockPosition()
    if self.UpdateCoverGlow then self:UpdateCoverGlow() end
    self:NotifyOptions()
end

function Clock:MoveClockToCursor()
    local px, py = GetCursorPosition()
    local size = self:GetClockDiameter()
    local onRing = size == SMALL_DIAMETER or (size == MEDIUM_DIAMETER and self:IsMediumOnMinimap())
    if not onRing then
        local scale = UIParent:GetEffectiveScale()
        if not px or not py or not scale or scale <= 0 then return end
        local x = px / scale - (self.dragOffsetX or 0)
        local y = py / scale - (self.dragOffsetY or 0)
        if size == MEDIUM_DIAMETER then
            self:SaveFreePosition(x, y, 'mediumFree', MEDIUM_DIAMETER / 2, MEDIUM_DIAMETER / 2)
            self:UpdateClockPosition()
            return
        end
        local width, height = UIParent:GetWidth(), UIParent:GetHeight()
        local radiusX, radiusY = self:LargeHalfExtent()
        local function Near(tx, ty)
            return (x - tx) ^ 2 + (y - ty) ^ 2 <= SNAP_DISTANCE ^ 2
        end
        if width and height and Near(width / 2, height - radiusY - SNAP_MARGIN) then
            self.db.profile.freeClock = nil
        elseif width and height and Near(width - radiusX - SNAP_MARGIN, radiusY + SNAP_MARGIN) then
            self.db.profile.freeClock = {snap = 'bottomright', x = 1, y = 0}
        else
            self:SaveFreePosition(x, y)
        end
    else
        local mx, my = Minimap:GetCenter()
        local scale = Minimap:GetEffectiveScale()
        if not mx or not my or not px or not py or not scale or scale <= 0 then return end
        px, py = px / scale, py / scale
        local angle = math.deg(math.atan2(py - my, px - mx)) % 360
        if size == MEDIUM_DIAMETER then angle = Clock.SnapMinimapAngle(angle) end
        self.db.profile.minimapPositions[size] = angle
        if size == SMALL_DIAMETER then self.db.profile.minimap.minimapPos = angle end
    end
    self:UpdateClockPosition()
end

function Clock:SetupClockDragging(target)
    local button = target or self.iconButton
    if not button then return end
    if not target and self.minimapButton then self:SetupClockDragging(self.minimapButton) end
    button:SetScript('OnDragStart', function(btn)
        btn.isMouseDown = true
        btn:LockHighlight()
        self.isDragging = true
        local tooltip = self:GetHoverTooltip()
        if tooltip then tooltip:Hide() end
        if GameTooltip then GameTooltip:Hide() end
        self.dragOffsetX, self.dragOffsetY = nil, nil
        local size = self:GetClockDiameter()
        if size == LARGE_DIAMETER or (size == MEDIUM_DIAMETER and not self:IsMediumOnMinimap()) then
            local px, py = GetCursorPosition()
            local scale = UIParent:GetEffectiveScale()
            local cx, cy = CenterInUIParent(btn)
            if px and py and cx and cy and scale and scale > 0 then
                self.dragOffsetX = px / scale - cx
                self.dragOffsetY = py / scale - cy
            end
        end
        btn:SetScript('OnUpdate', function() self:MoveClockToCursor() end)
    end)
    button:SetScript('OnDragStop', function(btn)
        btn:SetScript('OnUpdate', nil)
        btn.isMouseDown = false
        btn:UnlockHighlight()
        self.isDragging = false
        self.dragOffsetX, self.dragOffsetY = nil, nil
        self:UpdateClockPosition()
        -- Kollision sofort nach Loslassen neu pruefen; keine Tick-Abhaengigkeit.
        if self.UpdateCoverGlow then self:UpdateCoverGlow() end
        -- Winkel-Schieberegler in den Optionen nachziehen.
        if self.GetClockDiameter and self:GetClockDiameter() == MEDIUM_DIAMETER then self:NotifyOptions() end
    end)
    if not self.clockPositionEvents then
        local f = CreateFrame('Frame')
        f:RegisterEvent('PLAYER_LOGIN')
        f:RegisterEvent('PLAYER_ENTERING_WORLD')
        f:SetScript('OnEvent', function()
            self:UpdateClockPosition()
            if _G.C_Timer and type(C_Timer.After) == 'function' then
                C_Timer.After(0, function() self:UpdateClockPosition() end)
            end
        end)
        self.clockPositionEvents = f
    end
end

function Clock:ApplyClockArt()
    local button = self.iconButton
    if not button then return end
    local name = 'CantPlayForever'
    local diameter = self:GetClockDiameter()
    -- Die Uhr soll über den übrigen Minimap-Symbolen liegen (z. B. Fraktions-/Schlachtfeldsymbol).
    local function Raise(frame, level)
        if type(frame.SetFixedFrameStrata) == 'function' then frame:SetFixedFrameStrata(false) end
        if type(frame.SetFixedFrameLevel) == 'function' then frame:SetFixedFrameLevel(false) end
        frame:SetFrameStrata('MEDIUM')
        frame:SetFrameLevel(level)
        if type(frame.SetFixedFrameStrata) == 'function' then frame:SetFixedFrameStrata(true) end
        if type(frame.SetFixedFrameLevel) == 'function' then frame:SetFixedFrameLevel(true) end
    end
    local small = diameter == SMALL_DIAMETER
    local mb = small and self:EnsureMinimapButton() or self.minimapButton
    if mb then Raise(mb, 200) end
    -- Klein: Uhr-Rahmen liegt über dem LibDBIcon-Symbol (Zeiger über dessen Scheibe).
    Raise(button, small and 201 or 200)

    if not self.clockFace then
        self.clockFace = button:CreateTexture(nil, 'BACKGROUND')
        self.clockFace:SetPoint('CENTER', button, 'CENTER', 0, 0)
    end
    if not self.smallIcon then
        self.smallIcon = button:CreateTexture(nil, 'ARTWORK')
        self.smallIcon:SetPoint('CENTER', button, 'CENTER', 0, -0.5)
        self.smallIcon:SetTexture(SMALL_CLOCK_ICON)
    end
    if not self.clockText then
        self.clockText = button:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightLarge')
        self.clockText:SetJustifyH('CENTER')
        self.clockText:SetTextColor(1, 1, 1, 1)
        self.clockText:SetShadowColor(0, 0, 0, 1)
        self.clockText:SetShadowOffset(1, -1)
    end
    if not self.clockSeconds then
        self.clockSeconds = button:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightLarge')
        self.clockSeconds:SetJustifyH('CENTER')
        self.clockSeconds:SetTextColor(0.39, 0.79, 1.0, 1)
        self.clockSeconds:SetShadowColor(0, 0, 0, 1)
        self.clockSeconds:SetShadowOffset(1, -1)
    end

    if not self:IsBarClock() then self:HideBarArt() end

    if diameter == SMALL_DIAMETER then
        -- Klein: Standard-Minimap-Symbol der Bibliothek (Rahmen, dunkle Scheibe, Standardgröße);
        -- die Analoguhr (AnalogClock.lua) sitzt auf der Scheibe.
        local lib = self.iconLibrary
        lib:ResetButtonSize(name)
        lib:ResetButtonBorder(name)
        lib:ResetButtonBackground(name)
        if mb.background then mb.background:SetVertexColor(0, 0, 0, 1) end -- einfarbig schwarz, ohne Bildstruktur
        if mb.icon then mb.icon:Hide() end
        local highlight = mb.GetHighlightTexture and mb:GetHighlightTexture()
        if highlight then highlight:SetAlpha(1) end
        self:ApplyGlobeMask(false)
        if self.clockRing then self.clockRing:Hide() end
        self.clockFace:Hide()
        self.smallIcon:Hide()
    elseif self:IsBarClock() then
        if button.icon then button.icon:Hide() end
        if button.border then button.border:Hide() end
        if button.background then button.background:Hide() end
        self:ApplyBarArt()
    else
        button:SetSize(diameter, diameter)
        if button.icon then button.icon:Hide() end
        if button.border then button.border:Hide() end
        if button.background then button.background:Hide() end
        -- Die Balkenform blendet die runde Mouseover-Textur aus; hier wieder zeigen.
        local highlight = button.GetHighlightTexture and button:GetHighlightTexture()
        if highlight then highlight:SetAlpha(1) end
        if self:UseBlizzardLook() then
            self.clockFace:SetTexture(ns.GLOBE_TEXTURE)
            self:ApplyGlobeMask(true, diameter)
            self:ApplyRing(diameter)
        else
            self.clockFace:SetTexture(LARGE_CLOCK_TEXTURE)
            self:ApplyGlobeMask(false)
            if self.clockRing then self.clockRing:Hide() end
        end
        self.clockFace:SetSize(diameter, diameter)
        self.clockFace:Show()
        self.smallIcon:Hide()
    end
    self:UpdateClockPosition()
    self:UpdateClock()
    self:UpdateCoverGlow()
    self:UpdateBadges()
end

function Clock:RefreshDisplay()
    if not self.db then return end
    local hidden = self.db.profile.minimap.hide
    local small = self:GetClockDiameter() == SMALL_DIAMETER
    if small then self:EnsureMinimapButton() end
    if self.iconLibrary:IsRegistered('CantPlayForever') then
        self.iconLibrary:Refresh('CantPlayForever', self.db.profile.minimap)
        if hidden or not small then
            self.iconLibrary:Hide('CantPlayForever')
        else
            self.iconLibrary:Show('CantPlayForever')
        end
    end
    self:InvalidateClockText()
    self:ApplyClockArt()
    -- Klein: der Rahmen hängt am Symbol und folgt dessen Sichtbarkeit.
    if small then self.iconButton:Show() else self.iconButton:SetShown(not hidden) end
    self:SetupClockDragging()
    if self.ApplyBlizzardClock then self:ApplyBlizzardClock() end -- Blizzard-Uhr folgt dem Zustand unserer Uhr
    if self.RefreshGlow then self:RefreshGlow() end
    self:UpdateClock()
end

Clock:RegisterModule({
    id = 'clock',
    locked = true,
    logo = 'Interface\\AddOns\\CantPlayForever\\Media\\Logos\\uhr_logo',
    OnInitialize = function(self)
        self.dataObject = Broker:NewDataObject('CantPlayForever', {
            type = 'launcher',
            icon = 'Interface\\Icons\\INV_Misc_PocketWatch_01',
            text = self:FormatClock(),
            OnClick = function(_, button)
                self:Debug('Click %s ctrl=%s shift=%s alt=%s', tostring(button),
                    tostring(IsControlKeyDown and IsControlKeyDown()), tostring(IsShiftKeyDown and IsShiftKeyDown()),
                    tostring(IsAltKeyDown and IsAltKeyDown()))
                if button == 'RightButton' then
                    if IsAltKeyDown and IsAltKeyDown() then
                        self:ToggleBlizzardClockMenu()
                    elseif IsControlKeyDown and IsControlKeyDown() then
                        self:ToggleStopwatch()
                    else
                        self:OpenSettings('general')
                    end
                elseif button == 'LeftButton' then
                    -- Strg + Linksklick schaltet die vorausgewählten Wecker.
                    -- Shift dient ausschließlich der /played-Abfrage beim Mouseover.
                    if IsControlKeyDown and IsControlKeyDown() then
                        self:ToggleSelectedAlarms()
                    else
                        self:ToggleSelectedTimer()
                    end
                end
            end,
            OnTooltipShow = function(tooltip)
                -- Normales Mouseover fragt nichts ab. Bei bereits gedrücktem Shift
                -- wird /played über RequestPlayedOnHover -> RequestPlayedOnShift geholt.
                if self.RequestPlayedOnHover then self:RequestPlayedOnHover() end
                self:BuildHoverTooltip(tooltip)
            end,
            OnLeave = function()
                if self.EndPlayedHover then self:EndPlayedHover() end
                if self.hoverTooltip and self.hoverTooltip.cpfPlaytimeInfoIcon then
                    self.hoverTooltip.cpfPlaytimeInfoIcon:Hide()
                end
                self.hoverTooltip = nil
                self.hoverClockLine = nil
                self.hoverTimerLine = nil
            end,
        })
        -- Eigener Uhr-Rahmen; das LibDBIcon-Symbol entsteht nur bei kleiner Uhr.
        self.iconButton = self:CreateClockFrame()
        if self:GetClockDiameter() == SMALL_DIAMETER then
            self:EnsureMinimapButton()
        else
            self:DetachMinimapButton() -- Start mit Mittel/Groß: evtl. vorhandenen Eintrag entfernen
        end
        self:SetupClockDragging()
        self:ApplyClockArt()
    end,
    OnEnable = function(self)
        self:AutoSelectLook()
        self:RefreshDisplay()
        self:ApplyBlizzardClock()
    end,
    OnTick = function(self)
        self:UpdateClock()
        self:UpdateCoverGlow()
        self:UpdateBadges()
        self:UpdateHoverTooltip()
    end,
    OnChanged = function(self)
        self:UpdateClock()
        self:UpdateBadges()
        self:UpdateHoverTooltip()
    end,
    OnRefresh = function(self) self:RefreshDisplay() end,
    GetOptions = function() return ns.ClockOptions() end,
})
