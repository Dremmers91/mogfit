local addonName, Addon = ...

-- Keep Mogfit isolated when these files are embedded in another addon.
Addon.Mogfit = Addon.Mogfit or {}
local Mogfit = Addon.Mogfit

Mogfit.Codec = {}
local Codec = Mogfit.Codec

local PREFIX = "MOGFIT1:"
local CHECKSUM_MODULUS = 1679616 -- 36 ^ 4
local MAX_RECORDS = 64
local DIGITS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"

local function ToBase36(value)
    value = tonumber(value)
    if not value or value < 0 or value ~= math.floor(value) then
        return nil
    end

    if value == 0 then
        return "0"
    end

    local result = ""
    while value > 0 do
        local remainder = value % 36
        result = DIGITS:sub(remainder + 1, remainder + 1) .. result
        value = math.floor(value / 36)
    end
    return result
end

local function FromBase36(value)
    if type(value) ~= "string" or value == "" then
        return nil
    end

    local result = 0
    for index = 1, #value do
        local character = value:sub(index, index):upper()
        local digit = DIGITS:find(character, 1, true)
        if not digit then
            return nil
        end
        result = (result * 36) + digit - 1
    end
    return result
end

local function Split(value, separator)
    local result = {}
    if value == "" then
        return result
    end

    local startIndex = 1
    while true do
        local separatorIndex = value:find(separator, startIndex, true)
        if not separatorIndex then
            table.insert(result, value:sub(startIndex))
            break
        end
        table.insert(result, value:sub(startIndex, separatorIndex - 1))
        startIndex = separatorIndex + #separator
    end
    return result
end

local function Checksum(payload)
    local checksum = 0
    for index = 1, #payload do
        checksum = ((checksum * 31) + payload:byte(index)) % CHECKSUM_MODULUS
    end
    return ToBase36(checksum)
end

local function SortRecords(left, right)
    if left.slot ~= right.slot then
        return left.slot < right.slot
    end
    if left.type ~= right.type then
        return left.type < right.type
    end
    return left.option < right.option
end

function Codec:Encode(outfit)
    if type(outfit) ~= "table" or type(outfit.records) ~= "table" then
        return nil, "The outfit data is incomplete."
    end

    local records = {}
    for _, record in ipairs(outfit.records) do
        table.insert(records, record)
    end
    table.sort(records, SortRecords)

    local encodedRecords = {}
    for _, record in ipairs(records) do
        local fields = {
            ToBase36(record.slot),
            ToBase36(record.type),
            ToBase36(record.option),
            ToBase36(record.transmogID),
            ToBase36(record.displayType),
            ToBase36(record.sheatheCategory or 0),
        }
        for _, field in ipairs(fields) do
            if not field then
                return nil, "The outfit contains an invalid slot value."
            end
        end
        table.insert(encodedRecords, table.concat(fields, "."))
    end

    local encodedSecondaryStates = {}
    for slot, enabled in pairs(outfit.secondaryStates or {}) do
        local encodedSlot = ToBase36(slot)
        if not encodedSlot then
            return nil, "The outfit contains an invalid secondary-slot value."
        end
        table.insert(encodedSecondaryStates, encodedSlot .. "." .. (enabled and "1" or "0"))
    end
    table.sort(encodedSecondaryStates)

    local payload = table.concat(encodedRecords, "~") .. "|" .. table.concat(encodedSecondaryStates, "~")
    return PREFIX .. payload .. ":" .. Checksum(payload)
end

local function ValidateRecord(record)
    return record.slot <= 14
        and record.type <= 1
        and record.option <= 11
        and record.transmogID <= 2147483647
        and record.displayType <= 4
        and record.sheatheCategory <= 3
end

function Codec:Decode(code)
    if type(code) ~= "string" then
        return nil, "Paste a Mogfit outfit code first."
    end

    -- WoW's multiline EditBox can copy visual wrapping as line breaks on some
    -- systems. Mogfit codes never contain meaningful whitespace, so remove it
    -- before validating the checksum.
    code = code:gsub("%s+", "")
    local payload, suppliedChecksum = code:match("^MOGFIT1:([^:]*):([0-9A-Za-z]+)$")
    if not payload then
        return nil, "This is not a valid Mogfit 1 outfit code."
    end

    if suppliedChecksum:upper() ~= Checksum(payload) then
        return nil, "The outfit code is damaged or incomplete."
    end

    local recordPayload, secondaryPayload = payload:match("^([^|]*)|([^|]*)$")
    if not recordPayload then
        return nil, "The outfit code has an invalid payload."
    end

    local encodedRecords = Split(recordPayload, "~")
    if #encodedRecords == 0 or #encodedRecords > MAX_RECORDS then
        return nil, "The outfit code contains an invalid number of slots."
    end

    local outfit = { records = {}, secondaryStates = {} }
    local seenLocations = {}
    for _, encodedRecord in ipairs(encodedRecords) do
        local fields = Split(encodedRecord, ".")
        if #fields ~= 6 then
            return nil, "The outfit code contains a malformed slot."
        end

        local record = {
            slot = FromBase36(fields[1]),
            type = FromBase36(fields[2]),
            option = FromBase36(fields[3]),
            transmogID = FromBase36(fields[4]),
            displayType = FromBase36(fields[5]),
            sheatheCategory = FromBase36(fields[6]),
        }
        if record.slot == nil
            or record.type == nil
            or record.option == nil
            or record.transmogID == nil
            or record.displayType == nil
            or record.sheatheCategory == nil
        then
            return nil, "The outfit code contains an invalid number."
        end
        if not ValidateRecord(record) then
            return nil, "The outfit code contains an out-of-range slot value."
        end

        local locationKey = table.concat({ record.slot, record.type, record.option }, ":")
        if seenLocations[locationKey] then
            return nil, "The outfit code contains a duplicate slot."
        end
        seenLocations[locationKey] = true
        table.insert(outfit.records, record)
    end

    for _, encodedState in ipairs(Split(secondaryPayload, "~")) do
        local fields = Split(encodedState, ".")
        local slot = fields[1] and FromBase36(fields[1])
        if #fields ~= 2 or not slot or slot > 14 or (fields[2] ~= "0" and fields[2] ~= "1") then
            return nil, "The outfit code contains an invalid secondary-slot state."
        end
        outfit.secondaryStates[slot] = fields[2] == "1"
    end

    return outfit
end

function Codec:GetPrefix()
    return PREFIX
end
