local config = require 'config.shared'

local core = exports.core

local WEAPON_TYPES <const> = {
    WEAPON_APRD = 'rifle',
    WEAPON_ARPSH = 'rifle',
    WEAPON_ARP5 = 'rifle',
    WEAPON_MCX = 'rifle',
    WEAPON_DRACO2 = 'smg',
    WEAPON_DRACOZ = 'smg',
    WEAPON_DRACOB = 'smg',
    WEAPON_MAC10 = 'smg',
    WEAPON_TEC9 = 'smg',
    WEAPON_KVEC = 'smg',
}

---@param weaponName string
---@return string
local function formatWeaponLabel(weaponName)
    local label = weaponName:gsub('^WEAPON_', '')
    label = label:gsub('_', ' ')
    return label
end

local function registerSnsWeapons()
    for i = 1, #config.allowedWeapons do
        local weaponName = config.allowedWeapons[i]:upper()

        if not core:GetWeaponDataById(weaponName) then
            core:RegisterWeapon(
                weaponName,
                formatWeaponLabel(weaponName),
                WEAPON_TYPES[weaponName] or 'pistol',
                'sns.weapon'
            )
        end
    end
end

registerSnsWeapons()
