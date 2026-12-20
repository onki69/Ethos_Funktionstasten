--[[
  FTaste – Touch-Funktionstasten für FrSky Ethos (X20S, Ethos 26.x)
  -------------------------------------------------------------------
  Widget mit bis zu 8 Touch-Tasten pro Seite. Jede Taste steuert eine
  Lua-Quelle "FTaste1" … "FTaste16", die im Ethos-Mischer einem
  RC-Kanal zugewiesen wird.

  Funktionsarten je Taste:
    Ein/Aus    : -100 % / +100 %             (Tippen schaltet um)
    3-Stufen   : -100 % / 0 % / +100 %        (Tippen schaltet weiter)
    Taster     : +100 % solange gedrückt, sonst -100 %

  Jeder Zustand hat eigenen Text, eigenes Bild und eigene Farbe.
  Text-Zeilenumbruch: "|" im Text, z. B. "Diff|Sperre".
]]

---------------------------------------------------------------------
-- Einstellungen (bei Bedarf anpassen)
---------------------------------------------------------------------
local NUM_OUT  = 16                       -- Anzahl Lua-Quellen (Ausgänge)
local FULL     = 1024                     -- Wert für 100 % (Ethos: ±1024)
local IMG_DIR  = "/scripts/FTaste/bilder" -- Ordner für Tastenbilder (PNG/BMP)
local MAX_BTN  = 8                        -- max. Tasten pro Seite/Widget
local GAP      = 6                        -- Abstand zwischen Tasten (Pixel)
local BAK_DIR  = "/scripts/FTaste/backup" -- Ordner für Sicherungen
local BAK_EXT  = ".txt"
local DATA_DIR = "/scripts/FTaste/daten"  -- automatische Speicherung je Widget

---------------------------------------------------------------------
-- Konstanten
---------------------------------------------------------------------
local MODE_ONOFF, MODE_3POS, MODE_MOMENT = 1, 2, 3
local STORAGE_VER = 2   -- 2: eindeutige Speicherschlüssel je Taste/Zustand

local MODE_CHOICES = {
  { "Ein/Aus (-100/+100)", MODE_ONOFF },
  { "3-Stufen (-100/0/+100)", MODE_3POS },
  { "Taster (gedrückt = +100)", MODE_MOMENT },
}

-- Farben im Ethos-Look (Name, R, G, B, Textfarbe dunkel?)
local COLORS = {
  { "Grau",   58,  60,  66, false },
  { "Grün",   36, 150,  70, false },
  { "Gelb",  225, 190,  20, true  },
  { "Orange",235, 120,  20, false },
  { "Rot",   200,  45,  45, false },
  { "Blau",   30, 110, 200, false },
  { "Türkis",  0, 150, 160, false },
  { "Violett",130, 70, 180, false },
}
local COLOR_CHOICES = {}
for i, c in ipairs(COLORS) do COLOR_CHOICES[#COLOR_CHOICES + 1] = { c[1], i } end

local function OUT_NAME(i) return "FTaste" .. i end

local OUT_CHOICES = {}
for i = 1, NUM_OUT do OUT_CHOICES[#OUT_CHOICES + 1] = { OUT_NAME(i), i } end

local COLS_CHOICES = { { "Automatisch", 0 } }
for i = 1, MAX_BTN do COLS_CHOICES[#COLS_CHOICES + 1] = { tostring(i), i } end

local START_CHOICES = {
  { "Zustand 1", 1 }, { "Zustand 2", 2 }, { "Zustand 3 (nur 3-Stufen)", 3 },
}

local STATE_LABEL = {
  "Z1 (-100%)",
  "Z2 (+100% | 3-St.: 0%)",
  "Z3 (3-St.: +100%)",
}

---------------------------------------------------------------------
-- Gemeinsame Ausgangswerte (von allen Widgets genutzt, von den
-- Lua-Quellen gelesen)
---------------------------------------------------------------------
local outputs = {}
for i = 1, NUM_OUT do outputs[i] = -FULL end

local bmpCache = {}

---------------------------------------------------------------------
-- Hilfsfunktionen
---------------------------------------------------------------------
local function numStates(b)
  if b.mode == MODE_3POS then return 3 end
  return 2
end

local function stateValue(b, s)
  if b.mode == MODE_3POS then
    if s == 1 then return -FULL elseif s == 2 then return 0 else return FULL end
  end
  if s == 2 then return FULL end
  return -FULL
end

local function setState(b, s)
  local n = numStates(b)
  if s < 1 or s > n then s = 1 end
  b.state = s
  if b.out >= 1 and b.out <= NUM_OUT then
    outputs[b.out] = stateValue(b, s)
  end
end

local function defaultButton(i)
  return {
    pos   = i,
    name  = "Taste " .. i,
    mode  = MODE_ONOFF,
    out   = i,
    start = 1,
    state = 1,
    st = {
      { text = "AUS", img = "", color = 1 },
      { text = "EIN", img = "", color = 2 },
      { text = "",    img = "", color = 4 },
    },
  }
end

local function applyAll(widget)
  for i = 1, widget.count do
    local b = widget.btn[i]
    if b.mode == MODE_MOMENT then setState(b, 1) else setState(b, b.start) end
  end
  widget.dirty = true
end

local function activeOrder(widget)
  local list = {}
  for i = 1, widget.count do list[#list + 1] = { i = i, b = widget.btn[i] } end
  table.sort(list, function(a, c)
    if a.b.pos ~= c.b.pos then return a.b.pos < c.b.pos end
    return a.i < c.i
  end)
  local res = {}
  for k, e in ipairs(list) do res[k] = e.b end
  return res
end

local function imgPath(name)
  if name == nil or name == "" then return nil end
  if string.sub(name, 1, 1) == "/" then return name end
  return IMG_DIR .. "/" .. name
end

local function getBitmap(name)
  local path = imgPath(name)
  if not path then return nil end
  local cached = bmpCache[path]
  if cached ~= nil then return cached or nil end
  local bmp
  local candidates = { path }
  if not string.find(name, "%.%w+$") then
    candidates = { path .. ".png", path .. ".bmp", path }
  end
  for _, p in ipairs(candidates) do
    local ok, res = pcall(lcd.loadBitmap, p)
    if ok and res then bmp = res break end
  end
  bmpCache[path] = bmp or false
  return bmp
end

local function splitLines(text)
  local lines = {}
  for part in string.gmatch(text .. "|", "([^|]*)|") do
    lines[#lines + 1] = part
  end
  return lines
end

-- Fonts von groß nach klein (nur die, die die Firmware kennt)
local FONTS = {}
for _, f in ipairs({ FONT_XXL, FONT_XL, FONT_L, FONT_STD, FONT_S, FONT_XS }) do
  if f ~= nil then FONTS[#FONTS + 1] = f end
end

local function fitFont(lines, maxW, maxH)
  for _, f in ipairs(FONTS) do
    lcd.font(f)
    local totalH, widest = 0, 0
    for _, l in ipairs(lines) do
      local tw, th = lcd.getTextSize(l ~= "" and l or " ")
      if tw > widest then widest = tw end
      totalH = totalH + th
    end
    if widest <= maxW and totalH <= maxH then return f, totalH end
  end
  local f = FONTS[#FONTS]
  lcd.font(f)
  local _, th = lcd.getTextSize("Ag")
  return f, th * #lines
end

local function drawLines(lines, cx, y)
  for _, l in ipairs(lines) do
    local _, th = lcd.getTextSize(l ~= "" and l or " ")
    lcd.drawText(cx, y, l, CENTERED)
    y = y + th
  end
end

local function rgb(c, factor)
  factor = factor or 1
  local function clamp(v) v = math.floor(v * factor) if v > 255 then v = 255 end return v end
  return lcd.RGB(clamp(c[2]), clamp(c[3]), clamp(c[4]))
end

local function haptic(widget)
  if widget.haptic == 1 and system.playHaptic then
    pcall(system.playHaptic, 30, 0)
  end
end

---------------------------------------------------------------------
-- Zeichnen
---------------------------------------------------------------------
local function drawButton(widget, b, x, y, w, h, pressed)
  local st = b.st[b.state] or b.st[1]
  local col = COLORS[st.color] or COLORS[1]
  local textColor = col[5] and lcd.RGB(20, 20, 20) or lcd.RGB(255, 255, 255)

  -- Rahmen + Fläche
  lcd.color(rgb(col, pressed and 1.6 or 1.35))
  lcd.drawFilledRectangle(x, y, w, h)
  lcd.color(rgb(col, pressed and 1.25 or 1.0))
  lcd.drawFilledRectangle(x + 2, y + 2, w - 4, h - 4)

  local pad = 6
  local top = y + pad
  local bottom = y + h - pad
  local cx = x + math.floor(w / 2)

  -- Statuspunkte unten (zeigen Anzahl Zustände und aktuellen Zustand)
  local n = numStates(b)
  local dot = math.max(6, math.floor(math.min(w, h) / 22))
  local dotsW = n * dot + (n - 1) * dot
  local dx = cx - math.floor(dotsW / 2)
  local dy = bottom - dot
  for s = 1, n do
    if s == b.state then lcd.color(textColor) else lcd.color(rgb(col, 0.6)) end
    lcd.drawFilledRectangle(dx + (s - 1) * 2 * dot, dy, dot, dot)
  end
  bottom = dy - 4

  lcd.color(textColor)

  -- Name klein oben (nur wenn der Zustand selbst Text oder Bild hat)
  local hasStateText = st.text ~= nil and st.text ~= ""
  local bmp = getBitmap(st.img)
  if b.name ~= "" and (hasStateText or bmp) and h > 90 then
    lcd.font(FONT_S or FONTS[#FONTS])
    local _, th = lcd.getTextSize(b.name)
    lcd.drawText(cx, top, b.name, CENTERED)
    top = top + th + 2
  end

  local mainText = hasStateText and st.text or b.name
  local lines = splitLines(mainText or "")

  if bmp then
    -- Platz für Text unter dem Bild reservieren
    local textH = 0
    if hasStateText then
      lcd.font(FONT_S or FONTS[#FONTS])
      local _, th = lcd.getTextSize("Ag")
      textH = th * #lines + 2
    end
    local areaW = w - 2 * pad
    local areaH = bottom - top - textH
    if areaH > 8 then
      local bw, bh = bmp:width(), bmp:height()
      local scale = math.min(areaW / bw, areaH / bh)
      local dw, dh = math.floor(bw * scale), math.floor(bh * scale)
      lcd.drawBitmap(cx - math.floor(dw / 2), top + math.floor((areaH - dh) / 2), bmp, dw, dh)
    end
    if hasStateText then
      lcd.color(textColor)
      lcd.font(FONT_S or FONTS[#FONTS])
      drawLines(lines, cx, bottom - textH + 2)
    end
  else
    local _, totalH = fitFont(lines, w - 2 * pad, bottom - top)
    drawLines(lines, cx, top + math.floor((bottom - top - totalH) / 2))
  end
end

local function computeGrid(widget, n, w, h)
  local cols = widget.cols
  if cols == nil or cols < 1 then
    if w >= h then
      local rows = (n <= 4) and 1 or 2
      cols = math.ceil(n / rows)
    else
      cols = (n <= 3) and 1 or 2
    end
  end
  if cols > n then cols = n end
  return cols, math.ceil(n / cols)
end

local function paint(widget)
  local w, h = lcd.getWindowSize()
  lcd.color(lcd.RGB(28, 28, 32))
  lcd.drawFilledRectangle(0, 0, w, h)

  local order = activeOrder(widget)
  local n = #order
  widget.rects = {}
  if n == 0 then return end

  local cols, rows = computeGrid(widget, n, w, h)
  local cw = math.floor((w - GAP * (cols + 1)) / cols)
  local ch = math.floor((h - GAP * (rows + 1)) / rows)

  for k, b in ipairs(order) do
    local c = (k - 1) % cols
    local r = math.floor((k - 1) / cols)
    -- letzte Reihe zentrieren, falls nicht voll
    local inRow = cols
    if r == rows - 1 then inRow = n - (rows - 1) * cols end
    local offset = math.floor((cols - inRow) * (cw + GAP) / 2)
    local x = GAP + offset + c * (cw + GAP)
    local y = GAP + r * (ch + GAP)
    widget.rects[k] = { x = x, y = y, w = cw, h = ch, b = b }
    drawButton(widget, b, x, y, cw, ch, widget.pressed == b)
  end
end

---------------------------------------------------------------------
-- Touch
---------------------------------------------------------------------
local function hitTest(widget, x, y)
  if x == nil or y == nil then return nil end
  for _, r in ipairs(widget.rects or {}) do
    if x >= r.x and x < r.x + r.w and y >= r.y and y < r.y + r.h then
      return r.b
    end
  end
  return nil
end

local function event(widget, category, value, x, y)
  if category ~= EVT_TOUCH then return false end

  if value == TOUCH_START then
    local b = hitTest(widget, x, y)
    widget.pressed = b
    if b and b.mode == MODE_MOMENT then
      setState(b, 2)
      haptic(widget)
    end
    lcd.invalidate()
    return b ~= nil

  elseif value == TOUCH_END then
    local b = widget.pressed
    widget.pressed = nil
    if b then
      if b.mode == MODE_MOMENT then
        setState(b, 1)
      elseif hitTest(widget, x, y) == b then
        local nextState = b.state + 1
        if nextState > numStates(b) then nextState = 1 end
        setState(b, nextState)
        haptic(widget)
      end
      lcd.invalidate()
      return true
    end
  end
  return false
end

---------------------------------------------------------------------
-- Widget-Lebenszyklus
---------------------------------------------------------------------
-- Kennung je Widget: Modellname + laufende Nummer der Widget-Instanz.
-- Ethos legt die Widgets eines Modells beim Laden immer in derselben
-- Reihenfolge an, daher bleibt die Nummer nach einem Neustart gleich.
local instModel, instCounter = nil, 0

local function currentModelName()
  local n = "modell"
  if model and model.name then
    local ok, v = pcall(model.name)
    if ok and type(v) == "string" and v ~= "" then n = v end
  end
  n = string.gsub(n, "[^%w%-_]", "_")
  return string.sub(n, 1, 20)
end

local function newInstanceId()
  local m = currentModelName()
  if m ~= instModel then instModel, instCounter = m, 0 end
  instCounter = instCounter + 1
  return m .. "_" .. instCounter
end

local function create()
  local widget = { count = 4, cols = 0, haptic = 1, btn = {}, rects = {}, dirty = true }
  widget.fid = newInstanceId()
  for i = 1, MAX_BTN do widget.btn[i] = defaultButton(i) end
  -- Ausgänge werden erst nach dem Laden der Einstellungen gesetzt (read),
  -- damit ein neu angelegtes Widget keine fremden Ausgänge überschreibt.
  widget.loaded = false
  return widget
end

local loadIfNeeded  -- wird weiter unten definiert

local function wakeup(widget)
  if not widget.loaded and loadIfNeeded then loadIfNeeded(widget) end
  if widget.dirty then
    widget.dirty = false
    lcd.invalidate()
  end
end

---------------------------------------------------------------------
-- Sichern / Wiederherstellen (Textdatei auf SD-Karte)
---------------------------------------------------------------------
local BAK_HEADER = "FTaste-Backup 1"

local function sanitizeName(s)
  s = tostring(s or "")
  s = string.gsub(s, "[^%w%-_]", "_")
  if s == "" then s = "standard" end
  return string.sub(s, 1, 24)
end

local function oneLine(s)
  return (string.gsub(tostring(s or ""), "[\r\n]", " "))
end

local function serialize(widget)
  local t = { BAK_HEADER }
  local function add(k, v) t[#t + 1] = k .. "=" .. oneLine(v) end
  add("count", widget.count)
  add("cols", widget.cols)
  add("haptic", widget.haptic)
  for i = 1, MAX_BTN do
    local b = widget.btn[i]
    t[#t + 1] = "[" .. i .. "]"
    add("name", b.name)
    add("pos", b.pos)
    add("mode", b.mode)
    add("out", b.out)
    add("start", b.start)
    for s = 1, 3 do
      add("z" .. s .. ".text", b.st[s].text)
      add("z" .. s .. ".img", b.st[s].img)
      add("z" .. s .. ".color", b.st[s].color)
    end
  end
  return table.concat(t, "\n") .. "\n"
end

-- Übernimmt Werte "in place", damit offene Konfigurationsfelder gültig bleiben
local function deserialize(widget, text)
  if type(text) ~= "string" or not string.find(text, BAK_HEADER, 1, true) then
    local preview = string.gsub(string.sub(tostring(text or ""), 1, 20), "[^%g ]", "?")
    return false, "Keine gültige FTaste-Sicherung\n(gelesen: " .. #tostring(text or "")
      .. " Zeichen, Anfang: \"" .. preview .. "\")"
  end
  local function num(v, d, lo, hi)
    v = tonumber(v)
    if v == nil or v < lo or v > hi then return d end
    return math.floor(v)
  end
  local cur = nil
  for line in string.gmatch(text, "[^\r\n]+") do
    local idx = string.match(line, "^%[(%d+)%]$")
    if idx then
      idx = tonumber(idx)
      cur = (idx >= 1 and idx <= MAX_BTN) and widget.btn[idx] or nil
    else
      local k, v = string.match(line, "^([%w%.]+)=(.*)$")
      if k then
        if cur == nil then
          if k == "count" then widget.count = num(v, widget.count, 1, MAX_BTN)
          elseif k == "cols" then widget.cols = num(v, widget.cols, 0, MAX_BTN)
          elseif k == "haptic" then widget.haptic = num(v, widget.haptic, 0, 1) end
        else
          local s, f = string.match(k, "^z(%d)%.(%a+)$")
          if s then
            local st = cur.st[tonumber(s)]
            if st then
              if f == "text" then st.text = v
              elseif f == "img" then st.img = v
              elseif f == "color" then st.color = num(v, st.color, 1, #COLORS) end
            end
          elseif k == "name" then cur.name = v
          elseif k == "pos" then cur.pos = num(v, cur.pos, 1, MAX_BTN)
          elseif k == "mode" then cur.mode = num(v, cur.mode, 1, 3)
          elseif k == "out" then cur.out = num(v, cur.out, 1, NUM_OUT)
          elseif k == "start" then cur.start = num(v, cur.start, 1, 3) end
        end
      end
    end
  end
  applyAll(widget)
  return true
end

-- Ethos unterstützt nicht alle Lesemodi von Standard-Lua. Daher werden
-- mehrere Varianten probiert; jede öffnet die Datei neu. Akzeptiert wird
-- nur ein Ergebnis, das die Kennung der Sicherung enthält.
local function readWith(path, strategy)
  local f = io.open(path, "r")
  if not f then return nil end
  local parts = {}
  local okAll = pcall(function()
    if strategy == "a" or strategy == "*a" then
      parts[1] = f:read(strategy)
    elseif strategy == "lines" or strategy == "*l" then
      local fmt = (strategy == "lines") and "l" or "*l"
      for _ = 1, 2000 do
        local l = f:read(fmt)
        if type(l) ~= "string" then break end
        parts[#parts + 1] = l .. "\n"
      end
    else -- Blockweise
      for _ = 1, 400 do
        local c = f:read(256)
        if type(c) ~= "string" or c == "" then break end
        parts[#parts + 1] = c
      end
    end
  end)
  pcall(f.close, f)
  if not okAll then return nil end
  for k = #parts, 1, -1 do if type(parts[k]) ~= "string" then table.remove(parts, k) end end
  return table.concat(parts)
end

local function readBackupFile(path)
  local best = ""
  for _, strategy in ipairs({ "chunks", "lines", "a", "*a", "*l" }) do
    local data = readWith(path, strategy)
    if type(data) == "string" then
      if string.find(data, BAK_HEADER, 1, true) then return data end
      if #data > #best then best = data end
    end
  end
  return best
end

local function backupPath(name)
  return BAK_DIR .. "/" .. sanitizeName(name) .. BAK_EXT
end

local function saveBackup(widget, name)
  if os and os.mkdir then pcall(os.mkdir, BAK_DIR) end
  local path = backupPath(name)
  local f = io.open(path, "w")
  if not f then return false, "Kann " .. path .. " nicht schreiben.\nOrdner backup vorhanden?" end
  f:write(serialize(widget))
  f:close()
  return true, path
end

local function loadBackup(widget, name)
  local path = backupPath(name)
  local f = io.open(path, "r")
  if not f then return false, "Datei nicht gefunden:\n" .. path end
  pcall(f.close, f)
  local data = readBackupFile(path)
  if not string.find(data or "", BAK_HEADER, 1, true) then return deserialize(widget, data) end
  -- bisherige Ausgänge dieses Widgets freigeben, bevor die Sicherung greift
  for i = 1, widget.count do
    local o = widget.btn[i].out
    if o >= 1 and o <= NUM_OUT then outputs[o] = -FULL end
  end
  local ok, err = deserialize(widget, data)
  if not ok then return false, err end
  return true, path
end

-- Automatische Speicherung in eigener Datei (unabhängig vom Ethos-Speicher)
local function dataPath(widget)
  return DATA_DIR .. "/" .. widget.fid .. BAK_EXT
end

local function saveData(widget)
  if not widget.fid then return false end
  if os and os.mkdir then pcall(os.mkdir, DATA_DIR) end
  local f = io.open(dataPath(widget), "w")
  if not f then return false end
  local ok = pcall(f.write, f, serialize(widget))
  pcall(f.close, f)
  return ok
end

local function loadData(widget)
  if not widget.fid then return false end
  local path = dataPath(widget)
  local f = io.open(path, "r")
  if not f then return false end
  pcall(f.close, f)
  return (deserialize(widget, readBackupFile(path)))
end

local function listBackups()
  local list = {}
  if system.listFiles then
    local ok, files = pcall(system.listFiles, BAK_DIR)
    if ok and type(files) == "table" then
      for _, fn in ipairs(files) do
        if string.sub(fn, -#BAK_EXT) == BAK_EXT then
          list[#list + 1] = string.sub(fn, 1, #fn - #BAK_EXT)
        end
      end
    end
  end
  table.sort(list)
  return list
end

local function message(title, text)
  if form.openDialog then
    local ok = pcall(form.openDialog, {
      title = title,
      message = text,
      buttons = { { label = "OK", action = function() return true end } },
      options = TEXT_LEFT,
    })
    if ok then return end
  end
  print(title .. ": " .. text)
end

---------------------------------------------------------------------
-- Konfiguration
---------------------------------------------------------------------
local function addImageField(line, getter, setter)
  if form.addFileField then
    local ok = pcall(form.addFileField, line, nil, IMG_DIR, "image", getter, setter)
    if ok then return end
  end
  if form.addBitmapField then
    local ok = pcall(form.addBitmapField, line, nil, IMG_DIR, getter, setter)
    if ok then return end
  end
  form.addTextField(line, nil, getter, setter)
end

local function configure(widget)
  local function changed() widget.dirty = true; saveData(widget) end

  local line = form.addLine("Anzahl Tasten (max. " .. MAX_BTN .. ")")
  form.addNumberField(line, nil, 1, MAX_BTN,
    function() return widget.count end,
    function(v) widget.count = v; applyAll(widget); changed() end)

  line = form.addLine("Spalten")
  form.addChoiceField(line, nil, COLS_CHOICES,
    function() return widget.cols end,
    function(v) widget.cols = v; changed() end)

  line = form.addLine("Vibration bei Tastendruck")
  form.addBooleanField(line, nil,
    function() return widget.haptic == 1 end,
    function(v) widget.haptic = v and 1 or 0; changed() end)

  pcall(function()
    form.addStaticText(form.addLine("Speicherdatei"), nil, "daten/" .. tostring(widget.fid) .. BAK_EXT)
  end)

  -- Sichern / Wiederherstellen
  local bakParent = nil
  if form.addExpansionPanel then
    bakParent = form.addExpansionPanel("Sichern / Wiederherstellen")
    if bakParent and bakParent.open then bakParent:open(false) end
  end
  if widget.bakName == nil then
    local mname = "standard"
    if model and model.name then
      local ok, n = pcall(model.name)
      if ok and n then mname = n end
    end
    widget.bakName = sanitizeName(mname)
  end

  form.addTextField(form.addLine("Name der Sicherung", bakParent), nil,
    function() return widget.bakName end,
    function(v) widget.bakName = sanitizeName(v) end)

  local backups = listBackups()
  local choiceField = nil
  local function backupChoices()
    local c = {}
    for i, n in ipairs(backups) do c[#c + 1] = { n, i } end
    if #c == 0 then c[1] = { "(keine gefunden)", 0 } end
    return c
  end
  widget.bakSel = (#backups > 0) and 1 or 0
  if system.listFiles then
    choiceField = form.addChoiceField(form.addLine("Vorhandene Sicherungen", bakParent), nil, backupChoices(),
      function() return widget.bakSel end,
      function(v)
        widget.bakSel = v
        if backups[v] then widget.bakName = backups[v] end
      end)
  end

  form.addTextButton(form.addLine("Einstellungen sichern", bakParent), nil, "Sichern",
    function()
      local ok, info = saveBackup(widget, widget.bakName)
      if ok then
        backups = listBackups()
        if choiceField and choiceField.values then pcall(choiceField.values, choiceField, backupChoices()) end
        message("Gesichert", info)
      else
        message("Fehler", info)
      end
    end)

  form.addTextButton(form.addLine("Einstellungen laden", bakParent), nil, "Laden",
    function()
      local ok, info = loadBackup(widget, widget.bakName)
      if ok then
        saveData(widget)
        message("Geladen", info)
      else
        message("Fehler", info)
      end
    end)

  for i = 1, MAX_BTN do
    local b = widget.btn[i]
    local parent = nil
    if form.addExpansionPanel then
      parent = form.addExpansionPanel("Taste " .. i)
      if parent and parent.open then parent:open(false) end
    end
    local function L(title) return form.addLine(title, parent) end

    form.addTextField(L("Name"), nil,
      function() return b.name end,
      function(v) b.name = v or ""; changed() end)

    form.addNumberField(L("Position (Reihenfolge)"), nil, 1, MAX_BTN,
      function() return b.pos end,
      function(v) b.pos = v; changed() end)

    form.addChoiceField(L("Funktion"), nil, MODE_CHOICES,
      function() return b.mode end,
      function(v) b.mode = v; if v == MODE_MOMENT then setState(b, 1) else setState(b, b.start) end; changed() end)

    form.addChoiceField(L("Ausgang (Lua-Quelle)"), nil, OUT_CHOICES,
      function() return b.out end,
      function(v)
        if b.out >= 1 and b.out <= NUM_OUT then outputs[b.out] = -FULL end
        b.out = v; setState(b, b.state); changed()
      end)

    form.addChoiceField(L("Startzustand"), nil, START_CHOICES,
      function() return b.start end,
      function(v) b.start = v; changed() end)

    for s = 1, 3 do
      local st = b.st[s]
      form.addTextField(L(STATE_LABEL[s] .. " Text"), nil,
        function() return st.text end,
        function(v) st.text = v or ""; changed() end)

      addImageField(L(STATE_LABEL[s] .. " Bild"),
        function() return st.img end,
        function(v) st.img = v or ""; changed() end)

      local clrLine = L(STATE_LABEL[s] .. " Bild entfernen")
      form.addTextButton(clrLine, nil, "Entfernen",
        function() st.img = ""; changed() end)

      form.addChoiceField(L(STATE_LABEL[s] .. " Farbe"), nil, COLOR_CHOICES,
        function() return st.color end,
        function(v) st.color = v; changed() end)
    end
  end
end

---------------------------------------------------------------------
-- Speichern / Laden
---------------------------------------------------------------------
local function write(widget)
  saveData(widget)
  pcall(storage.write, "fid", widget.fid)
end

-- Altes Format (nur noch zum Übernehmen bestehender Einstellungen)
local function readLegacy(widget)
  if tonumber(storage.read("ver")) ~= STORAGE_VER then
    return false
  end
  local function num(v, d, lo, hi)
    v = tonumber(v)
    if v == nil or v < lo or v > hi then return d end
    return math.floor(v)
  end
  local function str(v, d) if type(v) == "string" then return v end return d end

  widget.count  = num(storage.read("count"), 4, 1, MAX_BTN)
  widget.cols   = num(storage.read("cols"), 0, 0, MAX_BTN)
  widget.haptic = num(storage.read("haptic"), 1, 0, 1)
  for i = 1, MAX_BTN do
    local b = defaultButton(i)
    local p = "b" .. i .. "_"
    b.name  = str(storage.read(p .. "name"), b.name)
    b.pos   = num(storage.read(p .. "pos"), i, 1, MAX_BTN)
    b.mode  = num(storage.read(p .. "mode"), MODE_ONOFF, 1, 3)
    b.out   = num(storage.read(p .. "out"), i, 1, NUM_OUT)
    b.start = num(storage.read(p .. "start"), 1, 1, 3)
    for s = 1, 3 do
      b.st[s].text  = str(storage.read(p .. "z" .. s .. "_text"), b.st[s].text)
      b.st[s].img   = str(storage.read(p .. "z" .. s .. "_img"), "")
      b.st[s].color = num(storage.read(p .. "z" .. s .. "_color"), b.st[s].color, 1, #COLORS)
    end
    widget.btn[i] = b
  end
  return true
end

local function read(widget)
  local ok, fid = pcall(storage.read, "fid")
  if ok and type(fid) == "string" and fid ~= "" then widget.fid = fid end
  widget.loaded = true
  if not loadData(widget) then
    -- Noch keine Datei: ggf. Einstellungen aus dem alten Ethos-Speicher übernehmen
    local okL, found = pcall(readLegacy, widget)
    if okL and found then saveData(widget) end
  end
  applyAll(widget)
end

-- Falls Ethos read() nicht aufruft (z. B. neues Widget): Datei trotzdem laden
loadIfNeeded = function(widget)
  widget.loaded = true
  loadData(widget)
  applyAll(widget)
end

---------------------------------------------------------------------
-- Lua-Quellen (Ausgänge) registrieren
---------------------------------------------------------------------
-- Alle Quellen nutzen dieselben Handler; die Zuordnung erfolgt über den
-- Quellennamen (gleiches Muster wie bewährte Ethos-Skripte, z. B. Yaapu).
local SRC_INDEX = {}
for i = 1, NUM_OUT do SRC_INDEX[OUT_NAME(i)] = i end

local function sourceIndex(source)
  if source == nil then return nil end
  local ok, n = pcall(source.name, source)
  if ok and n then return SRC_INDEX[n] end
  return nil
end

local function sourceInit(source)
  local i = sourceIndex(source)
  if i == nil then return end
  pcall(source.decimals, source, 0)
  source:value(outputs[i])
end

local function sourceWakeup(source)
  local i = sourceIndex(source)
  if i == nil then return end
  source:value(outputs[i])
end

local function registerSources()
  for i = 1, NUM_OUT do
    local ok, err = pcall(system.registerSource, {
      key = string.format("FT_%02d", i),   -- max. 7 Zeichen
      name = OUT_NAME(i),
      init = sourceInit,
      wakeup = sourceWakeup,
    })
    if not ok then print("FTaste: registerSource " .. i .. " fehlgeschlagen: " .. tostring(err)) end
  end
end

local function init()
  system.registerWidget({
    key = "ftaste",
    name = "Funktionstasten",
    create = create,
    paint = paint,
    wakeup = wakeup,
    event = event,
    configure = configure,
    read = read,
    write = write,
    title = false,
  })
  registerSources()
end

return { init = init }
