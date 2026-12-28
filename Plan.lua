-- Pint's Craft Upgrades - the Craft Plan: every character's best craftable upgrade per slot, grouped by the profession
-- that makes it, as an order sheet you can keep open in game. Four pages:
--   Jobs      - each piece, who it's for, who makes it, the upgrade, where to learn the recipe, the stats it adds or
--               takes away, its materials, and the enchant to put on it
--   Stats     - those gains and losses added up for each character
--   Enchants  - each enchant from your best enchanter, who it's for, and its materials
--   Shopping  - every material, per profession and altogether, with how many your characters have and the price
-- Characters can be ticked off at the top (the lists and totals follow). Refresh scores everyone again (one pass).
-- Uses Pint's Alts (characters, gear, recipe books), Recipe Sources (where recipes come from) and, if there, Pint's
-- Auctions (prices). /craftup plan opens it.
local API, S = CraftUpgradesAPI, CraftUpgradesScore
if not (API and API.ScanAll and S) then return end
local GII = (C_Item and C_Item.GetItemInfo) or GetItemInfo
-- gold, silver and copper with their icons (WoW Forever's own coin text can come out as bare digits)
local function Coins(v)
  v = math.floor((tonumber(v) or 0) + 0.5)
  local g, s2, c = math.floor(v / 10000), math.floor(v / 100) % 100, v % 100
  local out = {}
  if g > 0 then out[#out + 1] = g .. "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t" end
  if s2 > 0 then out[#out + 1] = s2 .. "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t" end
  if c > 0 or #out == 0 then out[#out + 1] = c .. "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t" end
  return table.concat(out, " ")
end
local function Print(m) print("|cffd4a017Pint's|r Craft Plan: " .. m) end
local function L() return _G.PintsLedger end
local CLASSCOL = function(cf) local c = cf and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cf]; return c and (c.colorStr or "ffffffff") or "ffffffff" end
local STAT = { STR = "Strength", AGI = "Agility", STA = "Stamina", INT = "Intellect", SPI = "Spirit", ARMOR = "Armor", AP = "Attack Power",
  RAP = "Ranged AP", SP = "Spell Power", HEAL = "Healing", HIT = "Hit %", SHIT = "Spell Hit %", CRIT = "Crit %", SCRIT = "Spell Crit %",
  DEF = "Defense", DODGE = "Dodge %", DPS = "Weapon DPS", MP5 = "Mana / 5 sec", BLOCK = "Block %", BLOCKV = "Block Value" }
local STAT_ORDER = { "STR", "AGI", "STA", "INT", "SPI", "ARMOR", "AP", "RAP", "SP", "HEAL", "HIT", "SHIT", "CRIT", "SCRIT", "DEF", "DODGE", "BLOCK", "BLOCKV", "MP5", "DPS" }
local RANK = {}; for i, k in ipairs(STAT_ORDER) do RANK[k] = i end

---------------------------------------------------------------- building the plan
-- where an unlearned recipe is learned: up to 3 lines from Recipe Sources, plus a reputation it needs
local makeSpell
local function Where(itemID)
  local RS, D = _G.RecipeSourcesAPI, _G.RecipeSourcesData
  if not (itemID and RS and RS.Where and D and D.make) then return end
  if not makeSpell then
    makeSpell = {}
    for sid, mk in pairs(D.make) do if type(mk) == "table" and mk[1] and not makeSpell[mk[1]] then makeSpell[mk[1]] = sid end end
  end
  local sid = makeSpell[itemID]
  if not sid then return end
  local ok, lines, recipeItem = pcall(RS.Where, sid)
  if not ok or type(lines) ~= "table" then return end
  local out = {}
  for i = 1, math.min(3, #lines) do out[#out + 1] = lines[i].text end
  local rep = recipeItem and RS.RepNeeded and select(2, pcall(RS.RepNeeded, recipeItem))
  if type(rep) == "string" then out[#out + 1] = "Needs " .. rep end
  if #lines > 3 then out[#out + 1] = ("+%d more"):format(#lines - 3) end
  return #out > 0 and out or nil
end
-- what a piece changes: its stats minus the piece(s) it replaces
local function StatDiff(r)
  local d = {}
  for k, v in pairs(S.Stats(r.link) or {}) do d[k] = (d[k] or 0) + v end
  for _, l in ipairs({ r.old or false, r.old2 or false }) do
    if l then for k, v in pairs(S.Stats(l) or {}) do d[k] = (d[k] or 0) - v end end
  end
  local out, any = {}, false
  for k, v in pairs(d) do v = math.floor(v * 10 + 0.5) / 10; if v ~= 0 then out[k] = v; any = true end end
  return any and out or nil
end
-- your best enchanter (highest Enchanting) and the enchants they know, with materials
local function Enchanter()
  local best
  for _, ch in ipairs(L() and L().Characters and L().Characters() or {}) do
    local book = ch.rec.recipes and ch.rec.recipes.Enchanting
    if book and book.list then
      local rank = 0
      for _, p in ipairs(ch.rec.profs or {}) do if p.name == "Enchanting" then rank = p.rank or 0 end end
      if not best or rank > best.rank then
        local list = {}
        for _, e in ipairs(book.list) do
          if type(e[1]) == "string" and e[1]:find("^Enchant ") then
            local mats = {}
            for _, m in ipairs(e[6] or {}) do mats[#mats + 1] = { id = m[1], count = m[2] } end
            list[e[1]] = mats
          end
        end
        best = { name = ch.name, rank = rank, list = list }
      end
    end
  end
  return best
end
-- the enchant for a piece: by the slot, what the character wants and the piece's level (a few levels' head start is
-- no use on a level 20 piece); "Enchant " + one of these, the best the enchanter knows
local T = {
  chestSta = { { "Chest - Inferior Stamina", 1 }, { "Chest - Lesser Stamina", 15 }, { "Chest - Stamina", 25 }, { "Chest - Greater Stamina", 38 }, { "Chest - Superior Stamina", 48 } },
  chestInt = { { "Chest - Minor Intellect", 1 }, { "Chest - Lesser Intellect", 15 }, { "Chest - Intellect", 25 }, { "Chest - Greater Intellect", 35 }, { "Chest - Superior Intellect", 45 } },
  chestStats = { { "Chest - Minor Stats", 30 }, { "Chest - Lesser Stats", 40 }, { "Chest - Stats", 50 } },
  wristSta = { { "Bracer - Inferior Stamina", 1 }, { "Bracer - Minor Stamina", 5 }, { "Bracer - Lesser Stamina", 20 }, { "Bracer - Stamina", 30 }, { "Bracer - Greater Stamina", 40 }, { "Bracer - Superior Stamina", 52 } },
  wristStr = { { "Bracer - Minor Strength", 5 }, { "Bracer - Lesser Strength", 20 }, { "Bracer - Strength", 30 }, { "Bracer - Greater Strength", 40 } },
  wristInt = { { "Bracer - Minor Stamina", 5 }, { "Bracer - Lesser Intellect", 20 }, { "Bracer - Intellect", 30 }, { "Bracer - Greater Intellect", 42 } },
  wristSpi = { { "Bracer - Minor Spirit", 5 }, { "Bracer - Lesser Spirit", 20 }, { "Bracer - Spirit", 30 }, { "Bracer - Greater Spirit", 40 }, { "Bracer - Superior Spirit", 50 } },
  wristAgi = { { "Bracer - Minor Agility", 5 }, { "Bracer - Lesser Stamina", 20 }, { "Bracer - Stamina", 30 }, { "Bracer - Greater Stamina", 40 }, { "Bracer - Superior Agility", 52 } },
  handsAgi = { { "Gloves - Agility", 18 }, { "Gloves - Greater Agility", 52 } },
  handsStr = { { "Gloves - Strength", 18 }, { "Gloves - Greater Strength", 55 } },
  feetSta = { { "Boots - Minor Stamina", 10 }, { "Boots - Lesser Stamina", 20 }, { "Boots - Stamina", 32 }, { "Boots - Greater Stamina", 45 } },
  feetAgi = { { "Boots - Minor Agility", 10 }, { "Boots - Lesser Agility", 20 }, { "Boots - Agility", 32 }, { "Boots - Greater Agility", 48 } },
  backDef = { { "Cloak - Minor Protection", 5 }, { "Cloak - Lesser Protection", 15 }, { "Cloak - Defense", 25 }, { "Cloak - Greater Defense", 35 }, { "Cloak - Superior Defense", 50 } },
  backAgi = { { "Cloak - Minor Agility", 10 }, { "Cloak - Lesser Agility", 30 } },
  twoMelee = { { "2H Weapon - Minor Impact", 10 }, { "2H Weapon - Lesser Impact", 20 }, { "2H Weapon - Impact", 30 }, { "2H Weapon - Greater Impact", 40 }, { "2H Weapon - Superior Impact", 50 } },
  twoCaster = { { "2H Weapon - Lesser Intellect", 10 }, { "2H Weapon - Major Spirit", 55 } },
  oneMelee = { { "Weapon - Minor Striking", 10 }, { "Weapon - Lesser Striking", 20 }, { "Weapon - Striking", 30 }, { "Weapon - Greater Striking", 42 } },
  shield = { { "Shield - Minor Stamina", 10 }, { "Shield - Lesser Stamina", 20 }, { "Shield - Stamina", 32 }, { "Shield - Greater Stamina", 45 } },
}
local CASTER = { MAGE = true, WARLOCK = true, PRIEST = true, SHAMAN = true }
local function Role(classFile, prof)
  if CASTER[classFile] then return "caster" end
  if classFile == "DRUID" then return prof == "Tailoring" and "caster" or "agi" end
  if classFile == "HUNTER" or classFile == "ROGUE" then return "agi" end
  return "str"
end
local function Tiers(slot, role, classFile)
  local s = (slot or ""):lower()
  if s:find("chest") then return { "chestStats", role == "caster" and "chestInt" or "chestSta" } end
  if s:find("wrist") then return { role == "caster" and (classFile == "PRIEST" and "wristSpi" or "wristInt") or role == "agi" and "wristAgi" or "wristStr" } end
  if s:find("hand") then return role == "caster" and {} or { role == "agi" and "handsAgi" or "handsStr" } end
  if s:find("feet") then return { role == "agi" and "feetAgi" or "feetSta" } end
  if s:find("back") then return { role == "agi" and "backAgi" or "backDef" } end
  if s:find("shield") then return { "shield" } end
  if s:find("two") then return { role == "caster" and "twoCaster" or "twoMelee" } end
  if s:find("main") or s:find("one") then return role == "caster" and {} or { "oneMelee" } end
  return {}
end
local function PickEnchant(ench, it, classFile)
  if not ench then return end
  local lvl = math.max(it.minLevel or 0, 1)
  for _, k in ipairs(Tiers(it.slot, Role(classFile, it.prof), classFile)) do
    local best
    for _, t in ipairs(T[k]) do if t[2] <= lvl and ench.list["Enchant " .. t[1]] then best = "Enchant " .. t[1] end end
    if best then return best end
  end
end
-- "Rain Mon (Tailoring 300/280), Clint Orcwood (Tailoring)" -> the makers and the profession
local function Makers(who)
  local out, prof = {}, nil
  for name, p in (who or ""):gmatch("([^,()]-)%s*%(([^)]+)%)") do
    name = name:gsub("^%s+", ""):gsub("^learn:%s*", "")
    local pn = p:match("^(%a[%a ]-)%s*%d") or p
    prof = prof or pn
    out[#out + 1] = name .. (p:find("%d") and (" (" .. p:match("%d+/%d+") .. ")") or "")
  end
  return out, prof or "Other"
end
local function Build(results)
  local f = CraftUpgradesDB and CraftUpgradesDB.filters
  local plan = { date = date("%Y-%m-%d %H:%M"), chars = {}, order = {} }
  local byChar = {}
  for _, r in ipairs(results or {}) do
    if r.forName and (not f or f[r.cat]) and (not r.lvlSoon or (f and f.wearsoon)) and (r.pct or 0) > 0 then
      local t = byChar[r.forName] or {}; byChar[r.forName] = t
      if not t[r.slot] or (r.pct or 0) > (t[r.slot].pct or 0) then t[r.slot] = r end
    end
  end
  local chars = L() and L().Characters and L().Characters() or {}
  table.sort(chars, function(a, b) return (a.rec.level or 0) > (b.rec.level or 0) end)
  for _, ch in ipairs(chars) do
    local items = {}
    for slot, r in pairs(byChar[ch.name] or {}) do
      local id = r.link and tonumber(r.link:match("item:(%d+)"))
      local mats = {}
      for _, m in ipairs(r.mats or {}) do mats[#mats + 1] = { id = m.id, count = m.count } end
      local makers, prof = Makers(r.who)
      items[#items + 1] = { slot = slot, order = r.order, id = id, link = r.link, pct = r.empty and -1 or r.pct, cat = r.cat, minLevel = r.minLevel,
        makers = makers, prof = prof, mats = mats, where = (r.cat ~= "known") and Where(id) or nil, stats = StatDiff(r),
        replaces = r.old and r.old:match("%[(.-)%]") or nil }
    end
    table.sort(items, function(a, b) return (a.order or 0) < (b.order or 0) end)
    plan.chars[ch.name] = { level = ch.rec.level, class = ch.rec.class, classFile = ch.rec.classFile, items = items }
    plan.order[#plan.order + 1] = ch.name
  end
  local ench = Enchanter()
  if ench then
    plan.enchanter = { name = ench.name, rank = ench.rank, list = {} }
    for _, name in ipairs(plan.order) do
      local c = plan.chars[name]
      for _, it in ipairs(c.items) do
        local e = PickEnchant(ench, it, c.classFile)
        if e then it.enchant = e; plan.enchanter.list[e] = ench.list[e] end
      end
    end
  end
  return plan
end

---------------------------------------------------------------- the window
local W, H, ROW = 900, 580, 16
local win = CreateFrame("Frame", "CraftUpgradesPlanFrame", UIParent, "BackdropTemplate")
win:SetSize(W, H); win:SetPoint("CENTER"); win:SetFrameStrata("DIALOG"); win:SetToplevel(true)
win:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = true, tileSize = 16, edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
win:SetBackdropColor(0, 0, 0, 0.94)
win:EnableMouse(true); win:SetMovable(true); win:RegisterForDrag("LeftButton"); win:SetClampedToScreen(true)
win:SetScript("OnDragStart", win.StartMoving); win:SetScript("OnDragStop", win.StopMovingOrSizing)
win:Hide()
tinsert(UISpecialFrames, "CraftUpgradesPlanFrame")
local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); title:SetPoint("TOPLEFT", 14, -12)
title:SetText("|cffd4a017Pint's|r Craft Plan")
local sub = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); sub:SetPoint("LEFT", title, "RIGHT", 12, -1)
local closeBtn = CreateFrame("Button", nil, win, "UIPanelCloseButton"); closeBtn:SetPoint("TOPRIGHT", -2, -2)
local totals = win:CreateFontString(nil, "OVERLAY", "GameFontNormal"); totals:SetPoint("TOPLEFT", 14, -36); totals:SetJustifyH("LEFT")
local refresh = CreateFrame("Button", nil, win, "UIPanelButtonTemplate"); refresh:SetSize(90, 20); refresh:SetPoint("TOPRIGHT", -30, -10); refresh:SetText("Refresh")
local page = "jobs"
local tabs = {}
local PAGES = { { "jobs", "Jobs" }, { "stats", "Stat changes" }, { "ench", "Enchants" }, { "shop", "Shopping list" } }
-- character chips: click one to leave them out (kept between sessions)
local chips = {}
local chipBar = CreateFrame("Frame", nil, win); chipBar:SetPoint("TOPLEFT", 12, -56); chipBar:SetPoint("TOPRIGHT", -12, -56); chipBar:SetHeight(22)
-- the list
local scroll = CreateFrame("ScrollFrame", "CraftUpgradesPlanScroll", win, "UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 14, -112); scroll:SetPoint("BOTTOMRIGHT", -32, 34)
local function Wd() return win:GetWidth() or W end
local body = CreateFrame("Frame", nil, scroll); body:SetSize(W - 60, 10); scroll:SetScrollChild(body)
local foot = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); foot:SetPoint("BOTTOMLEFT", 16, 14); foot:SetWidth(W - 40); foot:SetJustifyH("LEFT")
local rows = {}
local function Row(i)
  local r = rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, body); r:SetHeight(ROW)
  r.l = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.l:SetPoint("LEFT"); r.l:SetJustifyH("LEFT"); r.l:SetWordWrap(false)
  r.r = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.r:SetPoint("RIGHT", -4, 0); r.r:SetJustifyH("RIGHT")
  r:SetScript("OnEnter", function(self)
    if self.link then GameTooltip:SetOwner(self, "ANCHOR_CURSOR"); GameTooltip:SetHyperlink(self.link); GameTooltip:Show()
    elseif self.tip then GameTooltip:SetOwner(self, "ANCHOR_CURSOR"); for _, t in ipairs(self.tip) do GameTooltip:AddLine(t, 1, 1, 1, true) end; GameTooltip:Show() end
  end)
  r:SetScript("OnLeave", GameTooltip_Hide)
  r:SetScript("OnClick", function(self) if self.link and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then ChatEdit_InsertLink(self.link) end end)
  rows[i] = r
  return r
end

local function DB() CraftUpgradesDB = CraftUpgradesDB or {}; return CraftUpgradesDB end
local function Off() local d = DB(); d.planOff = d.planOff or {}; return d.planOff end
local function ItemText(id, link)
  if link then return link end
  local name, l = GII(id)
  if not name and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
  return l or name or ("item " .. id)
end
local function StatText(st)
  if not st then return nil end
  local ks = {}
  for k, v in pairs(st) do if math.abs(v) >= 0.05 then ks[#ks + 1] = k end end
  if #ks == 0 then return nil end
  table.sort(ks, function(a, b) return (RANK[a] or 99) < (RANK[b] or 99) end)
  local out = {}
  for _, k in ipairs(ks) do
    local v = st[k]
    out[#out + 1] = (v > 0 and "|cff40ff40+" or "|cffff6060-") .. (math.floor(math.abs(v) * 10 + 0.5) / 10) .. " " .. (STAT[k] or k) .. "|r"
  end
  return table.concat(out, "   ")
end
local function Price(id)
  local PA = _G.PintsAuctions
  local p = PA and PA.Price and PA.Price(id)
  return type(p) == "number" and p > 0 and p or nil
end
local function Have(id)
  local Lg = L()
  if Lg and Lg.ItemCounts then local _, tot = Lg.ItemCounts(id); return tot or 0 end
  return GetItemCount and GetItemCount(id, true) or 0
end

local lines
local function Add(left, right, indent, link, tip) lines[#lines + 1] = { left, right, indent or 0, link, tip } end
local function Gap() lines[#lines + 1] = false end
local PROF_ORDER = { Tailoring = 1, Leatherworking = 2, Blacksmithing = 3, Engineering = 4 }

local Render
local function Jobs(plan, act)
  local profs, by = {}, {}
  for _, j in ipairs(act) do local p = j.it.prof or "Other"; if not by[p] then by[p] = {}; profs[#profs + 1] = p end; table.insert(by[p], j) end
  table.sort(profs, function(a, b) return (PROF_ORDER[a] or 9) < (PROF_ORDER[b] or 9) end)
  if #profs == 0 then Add("|cff888888No jobs for the characters ticked.|r") end
  for _, p in ipairs(profs) do
    local js = by[p]
    table.sort(js, function(a, b) if a.c.level ~= b.c.level then return (a.c.level or 0) > (b.c.level or 0) end return (a.it.order or 0) < (b.it.order or 0) end)
    local crafters, seen = {}, {}
    for _, j in ipairs(js) do for _, m in ipairs(j.it.makers or {}) do local n = m:match("^[^(]+"):gsub("%s+$", ""); if not seen[n] then seen[n] = true; crafters[#crafters + 1] = n end end end
    Add("|cffffd100" .. p .. "|r  |cff9a9a9a" .. #js .. " job" .. (#js == 1 and "" or "s") .. "  -  crafters: " .. table.concat(crafters, ", ") .. "|r")
    for _, j in ipairs(js) do
      local it, c = j.it, j.c
      local learn = it.cat ~= "known" and "  |cffffd100[learn]|r" or ""
      Add(ItemText(it.id, it.link) .. learn .. "  |c" .. CLASSCOL(c.classFile) .. j.char .. "|r |cff9a9a9a" .. (c.level or "?") .. " " .. (c.class or "") .. " - " .. (it.slot or "")
        .. ((it.minLevel or 0) > (c.level or 0) and (" - wear at " .. it.minLevel) or "") .. "|r",
        it.pct and it.pct < 0 and "|cffffd100empty slot|r" or ("|cff40ff40+" .. (it.pct or 0) .. "%|r"), 8, it.link)
      if it.where then for k, w in ipairs(it.where) do Add((k == 1 and "|cffffd100Learn it:|r " or "            ") .. w, nil, 24) end end
      local st = StatText(it.stats)
      if st then Add(st .. (it.replaces and ("   |cff9a9a9avs " .. it.replaces .. "|r") or ""), nil, 24) end
      local m = {}
      for _, x in ipairs(it.mats or {}) do m[#m + 1] = x.count .. "x " .. (GII(x.id) or ("item " .. x.id)) end
      if #m > 0 then Add("|cffbbbbbb" .. table.concat(m, ", ") .. "|r", nil, 24) end
      Add("|cff9a9a9aMade by " .. table.concat(it.makers or {}, ", ") .. "|r", nil, 24)
      if it.enchant and plan.enchanter then Add("|cffb48cffEnchant:|r " .. it.enchant:gsub("^Enchant ", "") .. " |cff9a9a9a(" .. plan.enchanter.name .. ")|r", nil, 24) end
    end
    Gap()
  end
end
local function Stats(plan, act)
  local by, order = {}, {}
  for _, j in ipairs(act) do
    if j.it.stats then
      if not by[j.char] then by[j.char] = { n = 0, st = {}, pieces = {} }; order[#order + 1] = j.char end
      local t = by[j.char]; t.n = t.n + 1
      for k, v in pairs(j.it.stats) do t.st[k] = (t.st[k] or 0) + v end
      t.pieces[#t.pieces + 1] = j.it
    end
  end
  if #order == 0 then Add("|cff888888No stat changes - Refresh to score everyone again.|r") end
  for _, n in ipairs(order) do
    local c, t = plan.chars[n], by[n]
    Add("|c" .. CLASSCOL(c.classFile) .. n .. "|r  |cff9a9a9a" .. (c.level or "?") .. " " .. (c.class or "") .. " - " .. t.n .. " piece" .. (t.n == 1 and "" or "s") .. "|r")
    Add("|cffffd100Total:|r  " .. (StatText(t.st) or "|cff9a9a9ano change|r"), nil, 8)
    for _, it in ipairs(t.pieces) do Add(ItemText(it.id, it.link) .. "  " .. (StatText(it.stats) or ""), nil, 24, it.link) end
    Gap()
  end
end
local function Enchants(plan, act)
  local e = plan.enchanter
  if not e then Add("|cff888888None of your characters has Enchanting recorded in Pint's Alts.|r"); return end
  local by, order, mats = {}, {}, {}
  for _, j in ipairs(act) do
    local n = j.it.enchant
    if n then
      if not by[n] then by[n] = {}; order[#order + 1] = n end
      table.insert(by[n], j.char .. " (" .. (j.it.slot or "") .. ")")
      for _, m in ipairs(e.list[n] or {}) do mats[m.id] = (mats[m.id] or 0) + m.count end
    end
  end
  Add("|cff9a9a9aFrom " .. e.name .. " (Enchanting " .. (e.rank or 0) .. "): Strength for warriors and paladins, Agility for hunters, rogues and leather druids, Intellect for casters (Spirit on a priest's bracers), Stamina or Defense where nothing better fits the piece's level.|r")
  Gap()
  table.sort(order)
  if #order == 0 then Add("|cff888888No enchants for the characters ticked.|r") end
  for _, n in ipairs(order) do
    Add("|cffb48cff" .. n:gsub("^Enchant ", "") .. "|r", nil, 0)
    Add("|cffdddddd" .. table.concat(by[n], ", ") .. "|r", nil, 16)
  end
  Gap()
  Add("|cffffd100Enchant materials|r")
  local ids = {}
  for id in pairs(mats) do ids[#ids + 1] = id end
  table.sort(ids, function(a, b) return mats[a] > mats[b] end)
  for _, id in ipairs(ids) do
    local have, p = Have(id), Price(id)
    Add(ItemText(id), ("need %d   |cff%shave %d|r%s"):format(mats[id], have >= mats[id] and "40ff40" or "ff8080", have, p and ("   ~" .. Coins(p)) or ""), 8, select(2, GII(id)))
  end
end
local function Shopping(plan, act)
  local function Table(label, list)
    Add("|cffffd100" .. label .. "|r")
    local ids, cost = {}, 0
    for id in pairs(list) do ids[#ids + 1] = id end
    table.sort(ids, function(a, b) if list[a] ~= list[b] then return list[a] > list[b] end return a < b end)
    for _, id in ipairs(ids) do
      local need, have, p = list[id], Have(id), Price(id)
      local short = math.max(0, need - have)
      if p and short > 0 then cost = cost + p * short end
      Add(ItemText(id), ("need %d   |cff%shave %d|r%s"):format(need, have >= need and "40ff40" or "ff8080", have, p and ("   ~" .. Coins(p) .. " each") or ""), 8, select(2, GII(id)))
    end
    if cost > 0 then Add("|cff9a9a9aTo buy what you're short of: about " .. Coins(math.floor(cost)) .. "|r", nil, 8) end
    Gap()
  end
  local all, per, profs = {}, {}, {}
  for _, j in ipairs(act) do
    local p = j.it.prof or "Other"
    if not per[p] then per[p] = {}; profs[#profs + 1] = p end
    for _, m in ipairs(j.it.mats or {}) do all[m.id] = (all[m.id] or 0) + m.count; per[p][m.id] = (per[p][m.id] or 0) + m.count end
  end
  if not next(all) then Add("|cff888888Nothing to buy for the characters ticked.|r"); return end
  Table("Everything", all)
  table.sort(profs, function(a, b) return (PROF_ORDER[a] or 9) < (PROF_ORDER[b] or 9) end)
  for _, p in ipairs(profs) do Table(p, per[p]) end
end

function Render()
  local plan = DB().plan
  for _, t in ipairs(tabs) do if t.key == page then t:LockHighlight() else t:UnlockHighlight() end end
  if not plan then
    sub:SetText(""); totals:SetText("No plan yet - click Refresh to score every character (takes a few seconds).")
    for _, r in ipairs(rows) do r:Hide() end
    for _, c in ipairs(chips) do c:Hide() end
    return
  end
  sub:SetText("|cff9a9a9aas of " .. (plan.date or "?") .. "|r")
  -- chips
  local off, x, y = Off(), 0, 0
  for i, n in ipairs(plan.order) do
    local c = plan.chars[n]
    local b = chips[i]
    if not b then
      b = CreateFrame("Button", nil, chipBar, "BackdropTemplate"); b:SetHeight(20)
      b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
      b.t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); b.t:SetPoint("CENTER")
      b:SetScript("OnClick", function(self) local o = Off(); o[self.n] = not o[self.n] or nil; Render() end)
      b:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:AddLine("Click to leave " .. self.n .. " out of the lists (or put them back)"); GameTooltip:Show() end)
      b:SetScript("OnLeave", GameTooltip_Hide)
      chips[i] = b
    end
    b.n = n
    b.t:SetText((off[n] and "|cff777777" or ("|c" .. CLASSCOL(c.classFile))) .. n .. "|r |cff9a9a9a" .. (c.level or "") .. "|r")
    b:SetWidth(b.t:GetStringWidth() + 16)
    b:SetBackdropColor(0.15, 0.15, 0.18, off[n] and 0.4 or 0.9); b:SetBackdropBorderColor(0.4, 0.4, 0.45, off[n] and 0.4 or 1)
    if x + b:GetWidth() > Wd() - 30 then x = 0; y = y + 24 end
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", x, -y); b:Show()
    x = x + b:GetWidth() + 6
  end
  for i = #plan.order + 1, #chips do chips[i]:Hide() end
  for _, t in ipairs(tabs) do t:ClearAllPoints() end
  local ty = -84 - y
  for i, t in ipairs(tabs) do t:SetPoint("TOPLEFT", 12 + (i - 1) * 124, ty) end
  scroll:ClearAllPoints(); scroll:SetPoint("TOPLEFT", 14, ty - 28); scroll:SetPoint("BOTTOMRIGHT", -32, 34)
  -- what's ticked
  local act, empty, learn, enchN = {}, 0, 0, 0
  for _, n in ipairs(plan.order) do
    if not off[n] then
      local c = plan.chars[n]
      for _, it in ipairs(c.items) do
        act[#act + 1] = { char = n, c = c, it = it }
        if it.pct and it.pct < 0 then empty = empty + 1 end
        if it.cat ~= "known" then learn = learn + 1 end
        if it.enchant then enchN = enchN + 1 end
      end
    end
  end
  totals:SetText(("|cffffd100%d|r jobs to craft     |cffffffff%d|r empty slots filled     |cffffffff%d|r need a recipe learned     |cffffffff%d|r enchants to add"):format(#act, empty, learn, enchN))
  lines = {}
  if page == "jobs" then Jobs(plan, act) elseif page == "stats" then Stats(plan, act) elseif page == "ench" then Enchants(plan, act) else Shopping(plan, act) end
  local yy = 0
  for i, l in ipairs(lines) do
    local r = Row(i)
    if l then
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", l[3], -yy); r:SetWidth(Wd() - 64 - l[3])
      r.l:SetText(l[1] or ""); r.r:SetText(l[2] or "")
      r.l:SetPoint("RIGHT", r, "RIGHT", l[2] and -230 or -4, 0)
      r.link, r.tip = l[4], l[5]
      r:Show()
      yy = yy + ROW
    else
      r:Hide(); yy = yy + 8
    end
  end
  for i = #lines + 1, #rows do rows[i]:Hide() end
  body:SetWidth(Wd() - 60); foot:SetWidth(Wd() - 40)
  body:SetHeight(math.max(10, yy))
  foot:SetText("Hover an item for its tooltip, Shift-click to link it. Have = all your characters (bags, bank, mail) from Pint's Alts. Prices from Pint's Auctions' last scan."
    .. (page == "shop" and "" or ""))
end
for i, p in ipairs(PAGES) do
  local t = CreateFrame("Button", nil, win, "UIPanelButtonTemplate"); t:SetSize(118, 22); t:SetText(p[2]); t.key = p[1]
  t:SetScript("OnClick", function(self) page = self.key; scroll:SetVerticalScroll(0); Render() end)
  tabs[i] = t
end

-- Refresh: score every character in one pass, then build and keep the plan
local busy
local function Refresh()
  if busy then return end
  local _, _, alts = API.Results()
  if alts then Print("switch Craft for Alts off first (Back to one, in Craft Upgrades)."); return end
  busy = true; refresh:SetText("Scoring..."); totals:SetText("Scoring every craftable for every character...")
  local started = API.ScanAll(function(results)
    -- (item names and stats the game hadn't loaded yet get a moment to arrive before the plan is built)
    C_Timer.After(1, function()
      local ok, plan = pcall(Build, results)
      busy = false; refresh:SetText("Refresh")
      if ok then DB().plan = plan; Render() else Print("couldn't build the plan: " .. tostring(plan)) end
    end)
  end)
  if not started then busy = false; refresh:SetText("Refresh"); Print("couldn't start a scan right now.") end
end
refresh:SetScript("OnClick", Refresh)
win:SetScript("OnShow", function() Render(); if not DB().plan then Refresh() end end)
local ev = CreateFrame("Frame"); ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
local pend
ev:SetScript("OnEvent", function() if win:IsShown() and not pend then pend = true; C_Timer.After(0.5, function() pend = nil; Render() end) end end)

-- docked: inside Pint's Alts' Craft Upgrades tab the plan takes the upgrades list's place (same spot and size) instead of
-- opening a window of its own; "Back to upgrades", picking a character on the left, or leaving the tab brings the list back
local cuDocked, planDocked = false, false
local back = CreateFrame("Button", nil, win, "UIPanelButtonTemplate"); back:SetSize(130, 20); back:SetText("Back to upgrades")
back:SetPoint("RIGHT", refresh, "LEFT", -6, 0); back:Hide()
local function Undock()
  if not planDocked then return end
  planDocked = false
  win:Hide(); win:SetParent(UIParent); win:ClearAllPoints(); win:SetSize(W, H); win:SetPoint("CENTER")
  win:SetFrameStrata("DIALOG"); win:SetMovable(true); closeBtn:Show(); back:Hide()
end
local function Back()
  Undock()
  if cuDocked and API.Frame then API.Frame:Show() end
end
back:SetScript("OnClick", Back)
-- hidden while docked (Esc, or the Ledger window closing): put the upgrades list back so the tab isn't left empty
win:HookScript("OnHide", function() if planDocked then Back() end end)
local function DockShow()
  local cu = API.Frame
  win:Hide(); planDocked = true; win:SetParent(cu:GetParent()); win:ClearAllPoints(); win:SetSize(cu:GetWidth(), cu:GetHeight())
  local p, rel, rp, x, y = cu:GetPoint(1)
  if p then win:SetPoint(p, rel, rp, x, y) else win:SetAllPoints(cu) end
  win:SetFrameStrata(cu:GetFrameStrata()); win:SetFrameLevel(cu:GetFrameLevel() + 5); win:SetMovable(false)
  closeBtn:Hide(); back:Show()
  cu:Hide(); win:Show()
end
hooksecurefunc(API, "SetDocked", function(d) cuDocked = d and true or false; if not d then Undock() end end)
hooksecurefunc(API, "SetTarget", function() if planDocked then Back() end end)
function API.TogglePlan()
  if planDocked then Back()
  elseif cuDocked and API.Frame and API.Frame:IsShown() then DockShow()
  elseif win:IsShown() then win:Hide() else win:Show() end
end
-- a "Craft Plan" button on the Craft Upgrades window, beside Rescan
if API.Frame and API.Rescan then
  local b = CreateFrame("Button", nil, API.Frame, "UIPanelButtonTemplate")
  b:SetSize(100, 20); b:SetText("Craft Plan")
  -- left of Craft for Alts; when docked in Pint's Alts, past the Export button that sits there
  local function Place(docked)
    b:ClearAllPoints()
    if API.AltsBtn then b:SetPoint("RIGHT", API.AltsBtn, "LEFT", docked and -146 or -6, 0)
    else b:SetPoint("BOTTOMRIGHT", API.Rescan, "BOTTOMLEFT", -272, 0) end
  end
  Place(false)
  hooksecurefunc(API, "SetDocked", Place)
  b:SetScript("OnClick", API.TogglePlan)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine("Craft Plan")
    GameTooltip:AddLine("Every character's best craftable upgrades as one order sheet: jobs by profession, stat changes, enchants and a shopping list.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", GameTooltip_Hide)
end
