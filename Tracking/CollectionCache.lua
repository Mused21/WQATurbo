---@class WQATurbo
local WQA = WQATurbo
local RewardType = WQA.Constants.RewardType
local TrackingPolicy = WQA.TrackingPolicy

local IsQuestFlaggedCompleted = C_QuestLog.IsQuestFlaggedCompleted

--[[
Collection cache
================

The original WQATurbo AddMounts/AddPets implementation scans the entire
Mount Journal / Pet Journal once for every expansion that contains collectible
data.

For example, CreateQuestList() currently calls AddMounts three times and
AddPets four times. That means the same account-wide journals are traversed
seven times during one refresh.

This module preserves the original behaviour but changes the access pattern:

  1. Snapshot the journal once per CreateQuestList() refresh.
  2. Index ownership by the IDs WQA already uses:
       mount spellID
       pet companion/creatureID
  3. AddMounts/AddPets iterate only WQA's small static data tables and perform
     O(1) ownership lookups.

AddToys lives here as the third static collectible-registration path. Toy
ownership comes directly from Blizzard's API and does not need a snapshot.

The snapshot is deliberately rebuilt once per refresh rather than cached
forever. This keeps behaviour aligned with upstream if the player's collection
or Pet Journal filters change, while still removing the repeated scans.
]]

WQA.collectionCache = WQA.collectionCache or {
	mountKnown = {},
	mountCollected = {},
	petKnown = {},
	petOwned = {},
	petSpecies = {},
	petCountChecked = {},
	mountValid = false,
	petValid = false,
	mountJournalEntries = 0,
	petJournalEntries = 0,
	mountBuilds = 0,
	petBuilds = 0
}

---Invalidate both journal snapshots.
---Called once at the beginning of each CreateQuestList() rebuild.
function WQA:InvalidateCollectionCache()
	local cache = self.collectionCache
	cache.mountValid = false
	cache.petValid = false
end

---Build a spellID -> collection-state index for the Mount Journal.
function WQA:BuildMountCollectionCache()
	local cache = self.collectionCache

	wipe(cache.mountKnown)
	wipe(cache.mountCollected)

	local mountIDs = C_MountJournal.GetMountIDs() or {}
	cache.mountJournalEntries = #mountIDs
	cache.mountBuilds = cache.mountBuilds + 1

	for i = 1, #mountIDs do
		local mountID = mountIDs[i]
		local _, spellID, _, _, _, _, _, _, _, _, isCollected =
			C_MountJournal.GetMountInfoByID(mountID)

		if spellID then
			cache.mountKnown[spellID] = true
			cache.mountCollected[spellID] = isCollected == true
		end
	end

	cache.mountValid = true
end

---Build a companionID -> ownership index for the Pet Journal.
---
---GetPetInfoByIndex() may expose the same companion more than once, so an
---owned result always wins over an unowned result.
function WQA:BuildPetCollectionCache()
	local cache = self.collectionCache

	wipe(cache.petKnown)
	wipe(cache.petOwned)
	wipe(cache.petSpecies)
	wipe(cache.petCountChecked)

	local total = C_PetJournal.GetNumPets() or 0
	cache.petJournalEntries = total
	cache.petBuilds = cache.petBuilds + 1

	for i = 1, total do
		local _, speciesID, owned, _, _, _, _, _, _, _, companionID =
			C_PetJournal.GetPetInfoByIndex(i)

		if companionID then
			cache.petKnown[companionID] = true
			cache.petSpecies[companionID] = speciesID

			if owned then
				cache.petOwned[companionID] = true
			elseif cache.petOwned[companionID] == nil then
				cache.petOwned[companionID] = false
			end
		end
	end

	cache.petValid = true
end

---Register a pet that the filtered journal snapshot did not expose.
---
---GetNumPets()/GetPetInfoByIndex() only walk the Pet Journal's *filtered*
---list. With "Not Collected" unchecked, a search string, or a source/family
---filter active, uncollected pets are missing from the snapshot and were
---silently skipped. Resolve the species from the pet's item instead, which
---does not depend on journal filters.
---@param companionID number
---@param itemID number?
---@return boolean known
function WQA:ResolvePetOutsideJournalFilter(companionID, itemID)
	local cache = self.collectionCache

	if cache.petKnown[companionID] then
		return true
	end

	if not itemID or not C_PetJournal.GetPetInfoByItemID then
		return false
	end

	local _, _, _, creatureID, _, _, _, _, _, _, _, _, speciesID =
		C_PetJournal.GetPetInfoByItemID(itemID)

	if type(speciesID) ~= "number" or (creatureID and creatureID ~= companionID) then
		return false
	end

	cache.petKnown[companionID] = true
	cache.petSpecies[companionID] = speciesID
	cache.petCountChecked[companionID] = nil
	cache.petOwned[companionID] = nil

	return true
end

---Return cached Mount Journal ownership for a mount spell ID.
---@param spellID number
---@return boolean
function WQA:IsMountCollectedBySpellID(spellID)
	local cache = self.collectionCache

	if not cache.mountValid then
		self:BuildMountCollectionCache()
	end

	return cache.mountCollected[spellID] == true
end

---Return cached Pet Journal ownership for a companion/creature ID.
---@param companionID number
---@param itemID number?
---@return boolean
function WQA:IsPetOwnedByCreatureID(companionID, itemID)
	local cache = self.collectionCache

	if not cache.petValid then
		self:BuildPetCollectionCache()
	end

	if itemID and not cache.petKnown[companionID] then
		self:ResolvePetOutsideJournalFilter(companionID, itemID)
	end

	if cache.petOwned[companionID] == true then
		return true
	end

	local speciesID = cache.petSpecies[companionID]
	if
		speciesID
		and not cache.petCountChecked[companionID]
		and C_PetJournal.GetNumCollectedInfo
	then
		local numCollected = C_PetJournal.GetNumCollectedInfo(speciesID)
		if type(numCollected) == "number" then
			cache.petCountChecked[companionID] = true
			cache.petOwned[companionID] = numCollected > 0
		end
	end

	return cache.petOwned[companionID] == true
end

---Register mapped mount sources using the shared collection snapshot.
---@param mounts table
function WQA:AddMounts(mounts)
	local cache = self.collectionCache

	if not cache.mountValid then
		self:BuildMountCollectionCache()
	end

	-- Iterate only the addon data for this expansion instead of traversing the
	-- entire Mount Journal again.
	for _, mount in pairs(mounts) do
		local spellID = mount.spellID

		-- Upstream only sees mounts that exist in GetMountIDs(), so preserve
		-- that behaviour instead of treating an unknown spellID as uncollected.
		if spellID and cache.mountKnown[spellID] then
			local enabled, forced = TrackingPolicy.GetState(
				self.db.profile.mounts, spellID, self.playerName)

			if enabled then
				if not cache.mountCollected[spellID] or forced then
					for _, quest in pairs(mount.quest) do
						if not IsQuestFlaggedCompleted(quest.trackingID or 0) then
							self:AddRewardToQuest(quest.wqID, RewardType.Chance, mount.itemID)
						end
					end
				end
			end
		end
	end
end

---Register mapped pet sources using the shared collection snapshot.
---@param pets table
function WQA:AddPets(pets)
	local cache = self.collectionCache

	if not cache.petValid then
		self:BuildPetCollectionCache()
	end

	-- Upstream searches the static pet table for each journal entry. Reverse
	-- that lookup: visit each WQA pet once and check ownership in O(1).
	--
	-- The upstream loop breaks after the first match for a companionID, so
	-- preserve that property if a data table ever contains duplicates.
	local processed = {}

	for _, pet in pairs(pets) do
		local companionID = pet.creatureID

		if
			companionID
			and not processed[companionID]
			and (cache.petKnown[companionID]
				or self:ResolvePetOutsideJournalFilter(companionID, pet.itemID))
		then
			processed[companionID] = true

			local enabled, forced = TrackingPolicy.GetState(
				self.db.profile.pets, companionID, self.playerName)

			if enabled then
				if not self:IsPetOwnedByCreatureID(companionID) or forced then
					if pet.emissary == true then
						self:AddEmissaryReward(pet.questID, RewardType.Chance, pet.itemID)
					end

					if pet.source and pet.source.type == "ITEM" then
						self.itemList[pet.source.itemID] = true
					end

					if pet.questID then
						self:AddRewardToQuest(pet.questID, RewardType.Chance, pet.itemID)
					end

					if pet.quest then
						for _, quest in pairs(pet.quest) do
							if not IsQuestFlaggedCompleted(quest.trackingID) then
								self:AddRewardToQuest(quest.wqID, RewardType.Chance, pet.itemID)
							end
						end
					end
				end
			end
		end
	end
end

---Register mapped toy sources using Blizzard ownership and quest completion.
---@param toys table
function WQA:AddToys(toys)
	for _, toy in pairs(toys) do
		local itemID = toy.itemID
		local enabled, forced = TrackingPolicy.GetState(
			self.db.profile.toys, itemID, self.playerName)

		if enabled then
			if not PlayerHasToy(toy.itemID) or forced then
				if toy.source and toy.source.type == "ITEM" then
					self.itemList[toy.source.itemID] = true
				else
					if toy.questID then
						self:AddRewardToQuest(toy.questID, RewardType.Chance, toy.itemID)
					else
						for _, v in pairs(toy.quest) do
							if not IsQuestFlaggedCompleted(v.trackingID) then
								self:AddRewardToQuest(v.wqID, RewardType.Chance, toy.itemID)
							end
						end
					end
				end
			end
		end
	end
end

---Small diagnostic command:
---  /wqacache
function WQA:CollectionCacheSlash()
	local cache = self.collectionCache

	print("|cff00ccffWQA CACHE|r collection snapshots")
	print(string.format(
		"mounts: journal=%d builds=%d valid=%s",
		cache.mountJournalEntries or 0,
		cache.mountBuilds or 0,
		tostring(cache.mountValid)
	))
	print(string.format(
		"pets:   journal=%d builds=%d valid=%s",
		cache.petJournalEntries or 0,
		cache.petBuilds or 0,
		tostring(cache.petValid)
	))
end

WQA:RegisterChatCommand("wqacache", "CollectionCacheSlash")
