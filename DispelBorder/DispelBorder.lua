


-- this is where I can easily add localization for tooltip type reading
-- thanks norya for German translation
local ENRAGE_STRING, MAGIC_STRING
if (GetLocale() == "enUS") then
	ENRAGE_STRING, MAGIC_STRING = "Enrage", "Magic"
elseif (GetLocale() == "deDE") then 
	ENRAGE_STRING, MAGIC_STRING = "Wut", "Magie"
elseif (GetLocale() == "ruRU") then
	ENRAGE_STRING, MAGIC_STRING = "Неистовство", "Магия"
else
	ENRAGE_STRING, MAGIC_STRING = "Enrage", "Magic"
end


-- our main frame
DispelBorder = LibStub("AceAddon-3.0"):NewAddon("DispelBorder", "AceEvent-3.0")
DispelBorder.version = "1.6.0"
DispelBorder.date = "2011-02-11"


-- our tooltip frame so we can look for enrage buffs
local DBT = CreateFrame("GameTooltip","DispelBorderTooltip", nil, "GameTooltipTemplate")
-- helper function to prep the tooltip for use
local function ResetTooltip()
	DBT:Hide()
	DBT:SetOwner(WorldFrame, "ANCHOR_NONE")
	DBT:ClearLines()
end

local function GetTooltipAuraType()
	for index = 1, DBT:NumLines() do
		local cell = _G["DispelBorderTooltipTextRight" .. index]
		local text = cell and cell:GetText()
		if text == MAGIC_STRING then
			return "Magic"
		elseif text == ENRAGE_STRING then
			return "Enrage"
		end
	end
end


-- class name storage
local _, eclass = UnitClass("player")


-- store original versions of API calls
local old_UnitBuff = UnitBuff
local old_UnitAura = UnitAura


-- AceConfig options tree
local options = {
	order = 1,
	name = "DispelBorder",
	type = "group",

	args = {
		General = {
			order = 1,
			type = "group",
			name = "General Settings",
			desc = "General Settings",
			args = {
				desc = {
					type = "description",
					order = 1,
					name = "Version " .. DispelBorder.version,
				},
				desc2 = {
					type = "description",
					order = 2,
					name = "Addon that shows the same border around dispellable buffs that appears around spellstealable buffs.",
				},
				credit = {
					type = "description",
					order = 2.5,
					name = "|cff808080Sirus Reborn: Qb (qblolz)|r",
				},
				hdr1 = {
					type = "header",
					name = "Target Frame",
					order = 3,
				},
				enabletarget = {
					type = "toggle",
					order = 4,
					width = "double",
					name = "Enabled",
					desc = "Enables/disables border around dispellable buffs",
					get = function() return DispelBorderDB.enabletarget end,
					set = function() DispelBorderDB.enabletarget = not DispelBorderDB.enabletarget end,
				},
				hdr2 = {
					type = "header",
					name = "Focus Frame",
					order = 7,
				},
				enablefocus = {
					type = "toggle",
					order = 8,
					width = "double",
					name = "Enabled",
					desc = "Enables/disables border around dispellable buffs",
					get = function() return DispelBorderDB.enablefocus end,
					set = function() DispelBorderDB.enablefocus = not DispelBorderDB.enablefocus end,
				},
			}, -- args
		}, -- General
	}, -- args
} -- options


-- we are loaded!
function DispelBorder:OnInitialize()
	-- set defaults if first-time load (or first-time upgrade to 1.6+)
	if not DispelBorderDB or DispelBorderDB.profiles then
		DispelBorderDB = {}
		DispelBorderDB.enabletarget = true
		DispelBorderDB.enablefocus = true
	end
	-- Drop legacy options that depended on replacing global aura APIs.
	DispelBorderDB.enlargetarget = nil
	DispelBorderDB.enlargesstarget = nil
	DispelBorderDB.enlargefocus = nil
	DispelBorderDB.enlargessfocus = nil
	DispelBorderDB.hookunitaura = nil

	-- installs option panel
	LibStub("AceConfigRegistry-3.0"):RegisterOptionsTable("DispelBorder", options)
	-- The client's Settings backend can be broken (SettingsInbound nil); fail softly.
	pcall(function()
		LibStub("AceConfigDialog-3.0"):AddToBlizOptions("DispelBorder", nil, nil, "General")
	end)

	-- if we are a warlock, we only want to highlight if the fel hunter is out, so register this event to help track
	if (eclass == "WARLOCK") then
		self:RegisterEvent("PET_BAR_UPDATE", "PET_BAR_UPDATE")
	end
end


-- Border updates are applied after Blizzard's TargetFrame_UpdateAuras.
-- Replacing the global UnitBuff/UnitAura functions tainted Blizzard's secure
-- target frame update and caused ADDON_ACTION_BLOCKED on the target healthbar.
-- The border is drawn on an addon-owned texture so other addons that re-render
-- target auras (QbUI-AuraFilter) cannot overwrite it.
local function DispelBorder_ShouldShowOverlay(unit, auraIndex, filter)
	if (not DispelBorderDB) then
		return false
	end
	local name, rank, icon, count, debuffType, duration, expirationTime, unitCaster, isStealable, shouldConsolidate, spellID =
		old_UnitBuff(unit, auraIndex, filter)
	if (not name or not icon) then
		return false
	end
	if (UnitIsUnit("player", unit)) then
		return false
	end
	local isTarget = (unit == "target")
	local isFocus = (unit == "focus")
	if (not isTarget and not isFocus) then
		return false
	end
	if (isStealable) then
		-- Blizzard (or QbUI-AuraFilter) already draws the stealable border.
		return false
	end
	local enabled = (isTarget and DispelBorderDB.enabletarget) or (isFocus and DispelBorderDB.enablefocus)
	if (enabled and DispelBorder_CanDispelEnemy() and (UnitIsEnemy("player", unit) or UnitCanAttack("player", unit))) then
		if (debuffType ~= "Magic" and debuffType ~= "Enrage") then
			ResetTooltip()
			DBT:SetUnitBuff(unit, auraIndex, filter)
			debuffType = GetTooltipAuraType() or debuffType
		end
		if (DispelBorder_CanDispelEnemyType(debuffType) or spellID == 74396) then
			return true
		end
	end
	return false
end

local function DispelBorder_GetOverlay(frame)
	local texture = frame.DispelBorderOverlay
	if (not texture) then
		texture = frame:CreateTexture(nil, "OVERLAY")
		texture:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Stealable")
		texture:SetSize(24, 24)
		texture:SetPoint("CENTER", frame, "CENTER", 0, 0)
		if (texture.SetBlendMode) then
			texture:SetBlendMode("ADD")
		end
		texture:Hide()
		frame.DispelBorderOverlay = texture
	end
	return texture
end

local function DispelBorder_UpdateFrame(self)
	if (not DispelBorderDB or not self) then
		return
	end
	local unit = self.unit
	if (unit ~= "target" and unit ~= "focus") then
		return
	end
	local selfName = self:GetName()
	if (not selfName) then
		return
	end
	local filter
	if (_G.SHOW_CASTABLE_BUFFS == "1" and UnitCanAssist("player", unit)) then
		filter = "RAID"
	end
	local maxBuffs = self.maxBuffs or 32
	for i = 1, maxBuffs do
		local frame = _G[selfName .. "Buff" .. i]
		if (not frame) then
			break
		end
		if (frame:IsShown()) then
			local overlay = DispelBorder_GetOverlay(frame)
			local auraIndex = frame:GetID()
			if (auraIndex and DispelBorder_ShouldShowOverlay(unit, auraIndex, filter)) then
				overlay:Show()
			else
				overlay:Hide()
			end
		end
	end
end

local dispelBorderPending = {}
local dispelBorderScheduled = false

local function DispelBorder_FlushPending()
	dispelBorderScheduled = false
	for frame in pairs(dispelBorderPending) do
		dispelBorderPending[frame] = nil
		DispelBorder_UpdateFrame(frame)
	end
end

local function DispelBorder_QueueUpdate(self)
	if (not self) then
		return
	end
	dispelBorderPending[self] = true
	if (dispelBorderScheduled) then
		return
	end
	dispelBorderScheduled = true
	if (C_Timer and C_Timer.After) then
		C_Timer.After(0, DispelBorder_FlushPending)
	else
		DispelBorder_FlushPending()
	end
end


-- just some helper functions to check dispel type logic

-- monitor warlock pet changes to see if he has a felhunter out or not
local HasDispelPet = false
function DispelBorder:PET_BAR_UPDATE()
	HasDispelPet = false
	if (eclass == "WARLOCK") then
		-- In MoP GetSpellBookItemInfo() takes (index, bookType), so detect the
		-- Felhunter by its Devour Magic pet spell instead.
		if (UnitExists("pet") and IsSpellKnown(19505, true)) then
			HasDispelPet = true
		end
	end
end

-- can this class dispel enemy buffs at all?
function DispelBorder_CanDispelEnemy()
	-- technically mages can also dispel enemy buffs, but only spellstealable ones and they get the border by default so ignore them
	-- if we include them, they would incorrectly get borders around all magic buffs, even ones they cannot actually spellsteal
	
	-- only true for warriors if prot, and for warlocks if fel hunter is out
	if (eclass == "HUNTER" or eclass == "MAGE" or eclass == "PRIEST" or eclass == "SHAMAN" or eclass == "DRUID" or (eclass == "WARLOCK" and HasDispelPet) or (eclass == "WARRIOR" and GetSpecialization() == 3)) then
		return true
	end
	
	return false
end

-- can this class dispel specific enemy buffs (of type t)?
function DispelBorder_CanDispelEnemyType(t)
	if (t == "Magic") then
		-- once again ignoring mages
		
		-- only show for warriors if prot, and for warlock if fel hunter is out
		if (eclass == "HUNTER" or eclass == "PRIEST" or eclass == "SHAMAN" or (eclass == "WARLOCK" and HasDispelPet) or (eclass == "WARRIOR" and GetSpecialization() == 3)) then
			return true
		end
	elseif (t == "Enrage") then
		-- MoP has no rogue enrage dispel (Anesthetic Poison is gone).
		if (eclass == "HUNTER" or eclass == "DRUID") then
			return true
		end
	end
	
	return false
end

local dispelBorderHooked = false
local function InstallDispelBorderHook()
	if (dispelBorderHooked) then
		return true
	end
	if (type(TargetFrame_UpdateAuras) ~= "function") then
		return false
	end
	dispelBorderHooked = true
	hooksecurefunc("TargetFrame_UpdateAuras", DispelBorder_QueueUpdate)
	return true
end

if (not InstallDispelBorderHook()) then
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("PLAYER_ENTERING_WORLD")
	frame:SetScript("OnEvent", function(self)
		if (not InstallDispelBorderHook()) then
			print("|cffff8080DispelBorder:|r TargetFrame_UpdateAuras not found; border updates disabled.")
		end
		self:UnregisterAllEvents()
	end)
end
