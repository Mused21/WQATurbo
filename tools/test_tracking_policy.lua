-- Run from the repository root with Lua 5.1:
-- lua5.1 tools/test_tracking_policy.lua
-- An optional source directory allows the same cases to check a prior baseline.
local sourceRoot = arg[1] or "."
local legacyPaths = {
    ["Tracking/TrackingPolicy.lua"] = "TrackingPolicy.lua",
    ["Data/RuntimeData.lua"] = "DB/RuntimeData.lua",
    ["Tracking/CollectionCache.lua"] = "CollectionCache.lua",
    ["Tracking/Custom.lua"] = "WQATurbo.lua",
    ["Tracking/Achievements.lua"] = "Achievements.lua",
    ["UI/Options.lua"] = "Options.lua"
}
local function loadSource(name)
    local path = sourceRoot .. "/" .. name
    local file = io.open(path, "r")
    if file then
        file:close()
    elseif legacyPaths[name] then
        path = sourceRoot .. "/" .. legacyPaths[name]
    end
    dofile(path)
end

local function noop() end
local owned, blocked = false, {}
local questZoneIDs = {}
local serverTime = 1782345500
local secondsUntilWeeklyReset = 100
local petRowOwned
local petCollectedCount
local petSpeciesID = 10
local petCompanionID = 100
C_QuestLog = {
    IsQuestFlaggedCompleted = function(id) return blocked[id] end,
    GetQuestTagInfo = function() return nil end,
    GetTitleForQuestID = function() return nil end
}
C_TaskQuest = {
    GetQuestZoneID = function(questID) return questZoneIDs[questID] end
}
C_DateAndTime = {
    GetSecondsUntilWeeklyReset = function() return secondsUntilWeeklyReset end
}
GetServerTime = function() return serverTime end
C_CurrencyInfo = {}
Enum = {
    QuestTagType = {
        PvP = 1, PetBattle = 2, Profession = 3, Dungeon = 4,
        Normal = 2, WorldBoss = 18
    },
    GarrisonType = {}
}
CreateFrame = function() return { SetOwner = noop } end
UnitFullName = function() return "Tester", "Realm" end
PlayerHasToy = function() return owned end
local brokerDataObject
local broker = { NewDataObject = function(_, name, data)
    assert(name == "WQATurbo")
    brokerDataObject = data
    return {}
end }
LibStub = setmetatable({ GetLibrary = function() return broker end }, {
    __call = function() return {} end
})
wipe = function(t) for key in pairs(t) do t[key] = nil end end
C_MountJournal = {
    GetMountIDs = function() return { 1 } end,
    GetMountInfoByID = function()
        return nil, 100, nil, nil, nil, nil, nil, nil, nil, nil, owned
    end
}
C_PetJournal = {
    GetNumPets = function() return 1 end,
    GetPetInfoByIndex = function()
        local rowOwned = petRowOwned
        if rowOwned == nil then rowOwned = owned end
        return nil, petSpeciesID, rowOwned, nil, nil, nil, nil, nil, nil, nil, petCompanionID
    end,
    GetNumCollectedInfo = function(speciesID)
        assert(speciesID == petSpeciesID)
        if petCollectedCount ~= nil then return petCollectedCount, 3 end
        return owned and 1 or 0, 3
    end
}

WQATurbo = {
    data = {}, Criterias = {}, Rewards = {},
    L = setmetatable({}, { __index = function(_, key) return key end }),
    RegisterChatCommand = noop,
    playerName = "Tester-Realm",
    db = { profile = {} }
}
local WQA = WQATurbo
loadSource("Constants.lua")
loadSource("Tracking/TrackingPolicy.lua")
loadSource("Data/RuntimeData.lua")
assert(WQA.EmissaryQuestIDList == WQA.RuntimeData.EmissaryQuestIDsByExpansion)
assert(WQA.RuntimeData.CurrencyIDsByExpansion[12][1] == 3316)
assert(WQA.RuntimeData.WorldQuestTypesByLabel.LE_QUEST_TAG_TYPE_PVP == 1)
local criteriaNamespace, rewardsNamespace = WQA.Criterias, WQA.Rewards
WQA.Criterias.sentinel, WQA.Rewards.sentinel = true, true
loadSource("Criterias/CriteriaType.lua")
loadSource("Rewards/RewardType.lua")
assert(WQA.Criterias == criteriaNamespace and WQA.Criterias.sentinel)
assert(WQA.Rewards == rewardsNamespace and WQA.Rewards.sentinel)
loadSource("WQATurbo.lua")
if not arg[1] then
    assert(brokerDataObject and brokerDataObject.type == "launcher",
        "The clickable LibDataBroker object must be registered as a launcher")
    assert(WQA:GetEffectiveWorldQuestType(42270, {
        tagID = 289, worldQuestType = Enum.QuestTagType.Normal
    }) == Enum.QuestTagType.WorldBoss,
        "The World Boss quest tag must override a legacy Normal worldQuestType")
    assert(WQA:GetEffectiveWorldQuestType(9000, {
        tagID = 109, worldQuestType = Enum.QuestTagType.Normal
    }) == Enum.QuestTagType.Normal,
        "Ordinary World Quests must remain Normal")
end
if not arg[1] then loadSource("Utilities.lua") end
local coreCreateQuestList = WQA.CreateQuestList
local legacyCustom, legacyMounts, legacyPets, legacyToys, legacyCheckWQ, legacyReward =
    WQA.AddCustom, WQA.AddMounts, WQA.AddPets, WQA.AddToys, WQA.CheckWQ, WQA.Reward
if not arg[1] then
    assert(legacyCustom == nil, "The compatibility core must not define AddCustom")
    assert(legacyMounts == nil, "The compatibility core must not define AddMounts")
    assert(legacyPets == nil, "The compatibility core must not define AddPets")
    assert(legacyToys == nil, "The compatibility core must not define AddToys")
    assert(legacyCheckWQ == nil, "The compatibility core must not define CheckWQ")
    assert(legacyReward == nil, "The compatibility core must not define Reward")
end
if not arg[1] then loadSource("Tracking/Custom.lua") end
if not arg[1] then loadSource("Tracking/Callings.lua") end
loadSource("Tracking/CollectionCache.lua")
if not arg[1] then
    assert(WQA.CreateQuestList == coreCreateQuestList,
        "CollectionCache must not replace the core CreateQuestList owner")
end
local shadowlandsChompy
if not arg[1] then
    loadSource("Data/Expansions/Shadowlands.lua")
    for _, pet in ipairs(WQA.data[9].pets) do
        if pet.creatureID == 179230 then
            shadowlandsChompy = pet
            break
        end
    end
    assert(shadowlandsChompy and shadowlandsChompy.name == "Chompy")
    assert(shadowlandsChompy.itemID == 186548)
    assert(shadowlandsChompy.source.type == "ITEM")
    assert(shadowlandsChompy.source.itemID == 186548)
end
loadSource("Tracking/Achievements.lua")
dofile("tools/load_options.lua")(sourceRoot)

local publications, refreshes = 0, 0
local publishedQuestIDs = {}
WQA.AddRewardToQuest = function(_, questID, kind)
    assert(kind == "CHANCE" or kind == "ACHIEVEMENT")
    publications = publications + 1
    publishedQuestIDs[#publishedQuestIDs + 1] = questID
end
WQA.ScheduleOptionsRefresh = function() refreshes = refreshes + 1 end

-- The June 23-25 regional resets end the first Naigtal week. Both regional
-- reset timestamps and the following Val week must resolve to one active map.
if not arg[1] then
    WQA.questList = {}
    WQA.db.profile.options = {
        reward = { general = { worldQuestType = {} } },
        showWarModeQuestsWithoutWarMode = false,
        zone = { [2599] = true, [2600] = true }
    }
    questZoneIDs[9001] = 2599
    questZoneIDs[9002] = 2600
    assert(WQA:GetActiveValNaigtalMapID() == 2600)
    assert(WQA:IsMapCurrentlyAvailable(2600) == true)
    assert(WQA:IsMapCurrentlyAvailable(2599) == false)
    assert(WQA:ShouldIncludeWorldQuestForCurrentMode(9001) == false,
        "Achievement-backed Val quests must be excluded during a Naigtal week")
    assert(WQA:ShouldIncludeWorldQuestForCurrentMode(9002) == true)

    serverTime = serverTime + 7 * 24 * 60 * 60
    assert(WQA:GetActiveValNaigtalMapID() == 2599)
    assert(WQA:ShouldIncludeWorldQuestForCurrentMode(9001) == true)
    assert(WQA:ShouldIncludeWorldQuestForCurrentMode(9002) == false,
        "Achievement-backed Naigtal quests must be excluded during a Val week")

    -- A localized live portal POI overrides the calendar fallback, so a
    -- Blizzard schedule change does not require a data update.
    serverTime = 1782345500
    C_Map = {
        GetMapInfo = function(mapID)
            if mapID == 2599 then return { name = "Localized Val" } end
            if mapID == 2600 then return { name = "Localized Naigtal" } end
        end
    }
    C_AreaPoiInfo = {
        GetAreaPOIForMap = function(mapID)
            assert(mapID == 2405)
            return { 77 }
        end,
        GetAreaPOIInfo = function(mapID, areaPoiID)
            assert(mapID == 2405 and areaPoiID == 77)
            return { name = "Portal: Localized Val" }
        end
    }
    assert(WQA:GetActiveValNaigtalMapID() == 2599)

    C_Map = nil
    C_AreaPoiInfo = nil
    secondsUntilWeeklyReset = nil
    assert(WQA:GetActiveValNaigtalMapID() == nil)
    assert(WQA:IsMapCurrentlyAvailable(2599) == true)
    assert(WQA:IsMapCurrentlyAvailable(2600) == true)
    assert(WQA:IsMapCurrentlyAvailable(2405) == true)
    secondsUntilWeeklyReset = 100
end

local modes = {
    { value = "default", unowned = true, owned = false, bulk = true },
    { value = "disabled", unowned = false, owned = false, bulk = true },
    { value = "always", unowned = true, owned = true, bulk = true },
    { value = "exclusive", owner = "Tester-Realm", unowned = true, owned = false },
    { value = "exclusive", owner = "Other-Realm", unowned = false, owned = false },
    { value = "exclusive", unowned = false, owned = false },
    -- Collectibles historically treat this achievement mode like Default.
    { value = "wasEarnedByMe", unowned = true, owned = false },
    { value = "unknown", unowned = true, owned = false },
    { unowned = true, owned = false }
}
local function settings(case)
    return { [100] = case.value, exclusive = { [100] = case.owner } }
end
local function reset(group, case)
    WQA.db.profile[group] = settings(case)
    publications, refreshes = 0, 0
    publishedQuestIDs = {}
    WQA.itemList = {}
    blocked = {}
    petRowOwned = nil
    petCollectedCount = nil
    petSpeciesID = 10
    petCompanionID = 100
end

local collectors = {
    { group = "mounts", run = WQA.AddMounts, data = { { spellID = 100, itemID = 200, quest = { { wqID = 300, trackingID = 400 } } } } },
    { group = "pets", run = WQA.AddPets, data = { { creatureID = 100, itemID = 200, quest = { { wqID = 300, trackingID = 400 } } } } },
    { group = "toys", run = WQA.AddToys, data = { { itemID = 100, quest = { { wqID = 300, trackingID = 400 } } } } }
}
if legacyMounts then
    collectors[#collectors + 1] = { group = "mounts", run = legacyMounts, data = { { spellID = 100, itemID = 200, quest = { { wqID = 300, trackingID = 400 } } } } }
end
if legacyPets then
    collectors[#collectors + 1] = { group = "pets", run = legacyPets, data = { { creatureID = 100, itemID = 200, quest = { { wqID = 300, trackingID = 400 } } } } }
end
for _, collector in ipairs(collectors) do
    for _, case in ipairs(modes) do
        for _, isOwned in ipairs({ false, true }) do
            reset(collector.group, case)
            owned = isOwned
            WQA:InvalidateCollectionCache()
            collector.run(WQA, collector.data)
            local expected = case.unowned
            if isOwned then expected = case.owned end
            assert(publications == (expected and 1 or 0), collector.group .. ": " .. tostring(case.value))
            publications = 0
            blocked[400] = true
            collector.run(WQA, collector.data)
            assert(publications == 0, "Always must not bypass a completed tracking quest")
        end
    end
end

-- Chompy is an advertised randomized reward from either Korthia visitor daily.
-- Watch its exact reward item only while unowned so unrelated daily rewards do
-- not produce false positive quest matches.
if shadowlandsChompy then
    reset("pets", modes[1])
    owned = false
    petSpeciesID = 3127
    petCompanionID = 179230
    WQA:InvalidateCollectionCache()
    WQA:AddPets({ shadowlandsChompy })
    assert(publications == 0)
    assert(WQA.itemList[186548] == true)

    WQA.itemList = {}
    owned = true
    WQA:InvalidateCollectionCache()
    WQA:AddPets({ shadowlandsChompy })
    assert(WQA.itemList[186548] == nil, "Owned Chompy must suppress its reward watch")
end

-- Species collection counts take precedence when a journal row temporarily
-- reports an owned species as unowned. One copy is sufficient; the cap is not
-- a completion target.
for _, collectedCount in ipairs({ 1, 3 }) do
    reset("pets", modes[1])
    owned = false
    petRowOwned = false
    petCollectedCount = collectedCount
    WQA:InvalidateCollectionCache()
    WQA:AddPets(collectors[2].data)
    assert(publications == 0, "Any collected copy must suppress a pet in Default mode")
    assert(WQA:IsPetOwnedByCreatureID(100) == true)
end

if not arg[1] then
    local getNumPets = C_PetJournal.GetNumPets
    local itemLookups = 0
    C_PetJournal.GetNumPets = function() return 0 end
    C_PetJournal.GetPetInfoByItemID = function(itemID)
        assert(itemID == 200)
        itemLookups = itemLookups + 1
        return nil, nil, nil, petCompanionID, nil, nil, nil, nil, nil, nil, nil, nil, petSpeciesID
    end
    local getDisplayName = WQA.GetTrackedObjectDisplayName
    local getSearchText = WQA.GetTrackedObjectSearchText
    WQA.GetTrackedObjectDisplayName = function() return "Test Pet" end
    WQA.GetTrackedObjectSearchText = WQA.GetTrackedObjectDisplayName
    local pets = collectors[2].data

    reset("pets", modes[1])
    petCollectedCount = 1
    WQA:InvalidateCollectionCache()
    local groups = {}
    WQA:CreateGroup(groups, { pets = pets }, "pets")
    assert(groups.pets.args.completed and not groups.pets.args.notCompleted,
        "Settings must list a filtered owned pet as completed before scanning")
    WQA:AddPets(pets)
    assert(publications == 0, "Default mode must hide the owned filtered pet")
    assert(itemLookups == 1, "Settings and scanning must share the item lookup")
    WQA.db.profile.pets[100] = "always"
    WQA:AddPets(pets)
    assert(publications == 1, "Always mode must still track the owned filtered pet")

    reset("pets", modes[1])
    petCollectedCount = 0
    WQA:InvalidateCollectionCache()
    WQA:AddPets(pets)
    assert(publications == 1 and publishedQuestIDs[1] == 300,
        "Default mode must track an unowned pet hidden by journal filters")

    WQA.GetTrackedObjectDisplayName = getDisplayName
    WQA.GetTrackedObjectSearchText = getSearchText
    C_PetJournal.GetNumPets = getNumPets
    C_PetJournal.GetPetInfoByItemID = nil
end

-- Repeated expansion registration still builds each journal snapshot once.
owned = false
reset("mounts", modes[1])
reset("pets", modes[1])
WQA:InvalidateCollectionCache()
local mountsBefore, petsBefore = WQA.collectionCache.mountBuilds, WQA.collectionCache.petBuilds
for i = 1, 3 do
    WQA:AddMounts(collectors[1].data)
    WQA:AddPets(collectors[2].data)
end
assert(WQA.collectionCache.mountBuilds == mountsBefore + 1)
assert(WQA.collectionCache.petBuilds == petsBefore + 1)
publications = 0
WQA:AddMounts({ { spellID = 999, quest = { { wqID = 300 } } } })
WQA:AddPets({ { creatureID = 999, questID = 300 } })
assert(publications == 0, "Missing journal entries must not become unowned matches")

-- Settings completion checks reuse the same snapshots instead of scanning a
-- whole journal for every tracked mount or pet.
owned = true
WQA:InvalidateCollectionCache()
mountsBefore, petsBefore = WQA.collectionCache.mountBuilds, WQA.collectionCache.petBuilds
assert(WQA:IsTrackedObjectCompleted("mounts", 100) == true)
assert(WQA:IsTrackedObjectCompleted("mounts", 100) == true)
assert(WQA:IsTrackedObjectCompleted("mounts", 999) == false)
assert(WQA:IsTrackedObjectCompleted("pets", 100) == true)
assert(WQA:IsTrackedObjectCompleted("pets", 100) == true)
assert(WQA:IsTrackedObjectCompleted("pets", 999) == false)
assert(WQA.collectionCache.mountBuilds == mountsBefore + 1)
assert(WQA.collectionCache.petBuilds == petsBefore + 1)

local completed, earned = false, false
GetAchievementInfo = function()
    return nil, nil, nil, completed, nil, nil, nil, nil, nil, nil, nil, nil, earned
end
for _, case in ipairs(modes) do
    for _, isCompleted in ipairs({ false, true }) do
        for _, isEarned in ipairs({ false, true }) do
            for _, notAccountwide in ipairs({ false, true }) do
                reset("achievements", case)
                completed, earned = isCompleted, isEarned
                WQA.Achievements:Register({ id = 100, criteriaType = "QUEST_SINGLE", criteria = 300, notAccountwide = notAccountwide })
                local expected = case.unowned and (not completed or (notAccountwide and not earned)
                    or case.value == "always" or case.value == "wasEarnedByMe")
                assert(publications == (expected and 1 or 0), "Achievement mode: " .. tostring(case.value))
            end
        end
    end
end

-- Character-only forcing on a parent achievement must reach nested criteria.
reset("achievements", modes[1])
completed, earned = true, true
local parent = { id = 101, criteriaType = "ACHIEVEMENT", criteria = {
    { id = 100, criteriaType = "QUEST_SINGLE", criteria = 300 }
} }
WQA.db.profile.achievements[101] = "wasEarnedByMe"
WQA.Achievements:Register(parent)
local expectedInheritedPublications = arg[1] and 0 or 1
assert(publications == expectedInheritedPublications,
    "Character-only forcing must match the selected source baseline")
publications = 0
WQA.db.profile.achievements[101] = "always"
WQA.Achievements:Register(parent)
assert(publications == 1, "Always forcing must propagate to the child")

-- One malformed quest-pin criterion must not hide valid later criteria.
reset("achievements", modes[1])
completed, earned = false, false
C_QuestLine = {
    RequestQuestLinesForMap = function(mapID)
        assert(mapID == 1462)
    end
}
GetAchievementNumCriteria = function(id)
    assert(id == 102)
    return 2
end
GetAchievementCriteriaInfo = function(id, index)
    assert(id == 102)
    if index == 1 then
        return nil, nil, false, nil, nil, nil, nil, nil
    end
    return nil, nil, false, nil, nil, nil, nil, 301
end
WQA.questPinList = {}
WQA.questPinMapList = {}
WQA.Achievements:Register({ id = 102, criteriaType = "QUEST_PIN", mapID = 1462, criteriaInfo = {} })
local expectedPinPublications = arg[1] and 0 or 1
assert(publications == expectedPinPublications,
    "Quest-pin continuation must match the selected source baseline")
if not arg[1] then
    assert(publishedQuestIDs[1] == 301)
    assert(WQA.questPinList[301] == true)
    assert(WQA.questPinMapList[1462] == true)
end

local groups = { "achievements", "mounts", "pets", "toys" }
for _, group in ipairs(groups) do
    for _, case in ipairs(modes) do
        reset(group, { value = "exclusive", owner = "Other-Realm" })
        WQA:SetTrackingForCategory({ { id = 100 } }, group, case.value)
        if case.bulk then
            assert(WQA.db.profile[group][100] == case.value)
            assert(WQA.db.profile[group].exclusive[100] == nil)
            assert(refreshes == 1)
            assert(WQA:GetBulkTrackingState({ { id = 100 } }, group) == case.value)
        else
            assert(WQA.db.profile[group][100] == "exclusive")
            assert(WQA.db.profile[group].exclusive[100] == "Other-Realm")
            assert(refreshes == 0)
            assert(WQA:GetBulkTrackingState({ { id = 100 } }, group) == "mixed")
        end
    end
end
local expansion = {}
for _, group in ipairs(groups) do
    reset(group, { value = "exclusive", owner = "Other-Realm" })
    expansion[group] = { { id = 100 } }
end
WQA:SetTrackingForExpansion(expansion, "always")
assert(refreshes == 1, "Expansion bulk changes must schedule exactly one refresh")
assert(WQA:GetExpansionBulkTrackingState(expansion) == "always")
WQA:SetTrackingValue("toys", 100, "exclusive")
assert(WQA.db.profile.toys.exclusive[100] == "Tester-Realm")
assert(WQA:GetExpansionBulkTrackingState(expansion) == "mixed")
local rows = {}
WQA.GetTrackedObjectDisplayName = function() return "Toy" end
WQA:AddTrackedObjectRow(rows, "toys", { itemID = 100 }, "", 1)
WQA.db.profile.toys.exclusive[100] = "Other-Realm"
assert(rows["100"].get() == "other")
WQA.db.profile.toys.exclusive[100] = nil
assert(rows["100"].get() == "exclusive", "A missing owner keeps the existing UI value")

-- The core rebuild owns cache invalidation, so one rebuild invalidates both
-- snapshots exactly once without a load-order wrapper.
if not arg[1] then
    local invalidations = 0
    local taskRetryResets = 0
    local invalidateCollectionCache = WQA.InvalidateCollectionCache
    WQA.InvalidateCollectionCache = function(self)
        invalidations = invalidations + 1
        return invalidateCollectionCache(self)
    end
    WQA.ResetTaskResolverRetry = function()
        taskRetryResets = taskRetryResets + 1
    end
    WQA.data = {}
    for expansionID = 7, 12 do
        WQA.data[expansionID] = {}
    end
    WQA.Criterias.AreaPoi = { list = { stale = true } }
    WQA.itemList = { stale = true }
    WQA.collectionCache.mountValid = true
    WQA.collectionCache.petValid = true
    WQA.AddCustom = noop
    WQA.Special = noop
    WQA.Reward = noop
    WQA.EmissaryReward = noop
    WQA:CreateQuestList()
    assert(taskRetryResets == 1, "CreateQuestList must begin one task retry generation")
    assert(invalidations == 1, "CreateQuestList must invalidate collection snapshots once")
    assert(next(WQA.itemList) == nil, "CreateQuestList must discard stale collectible source items")
    assert(WQA.collectionCache.mountValid == false)
    assert(WQA.collectionCache.petValid == false)
end

print("Tracking regression checks passed (collectibles, achievements, nested forcing, quest pins, ownership, bulk refreshes, rebuild invalidation, journal caching, Settings cache reuse).")
