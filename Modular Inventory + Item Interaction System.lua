-- =========================================================================
-- MODULAR INVENTORY & ITEM INTERACTION SYSTEM
-- =========================================================================

-- ==========================================
-- 1. UTILITIES
-- ==========================================
local function printf(fmt, ...)
    print(string.format(fmt, ...))
end

-- ==========================================
-- 2. BASE ITEM CLASS
-- ==========================================
local Item = {}
Item.__index = Item

function Item.new(id, name, desc, weight, maxStack, typeStr)
    local self = setmetatable({}, Item)
    self.id = id
    self.name = name or "Unknown Item"
    self.description = desc or "No description."
    self.weight = weight or 0.1
    self.maxStack = maxStack or 1
    self.stackCount = 1
    self.type = typeStr or "Misc"
    return self
end

function Item:Clone()
    local clone = Item.new(self.id, self.name, self.description, self.weight, self.maxStack, self.type)
    clone.stackCount = self.stackCount
    return clone
end

function Item:GetTotalWeight()
    return self.weight * self.stackCount
end

function Item:OnUse(user)
    printf("You examine the %s. %s", self.name, self.description)
    return false -- Returns false if item is not consumed
end

-- ==========================================
-- 3. INHERITED ITEM TYPES
-- ==========================================

-- Consumable Item
local Consumable = setmetatable({}, {__index = Item})
Consumable.__index = Consumable

function Consumable.new(id, name, desc, weight, maxStack, healAmount)
    local self = setmetatable(Item.new(id, name, desc, weight, maxStack, "Consumable"), Consumable)
    self.healAmount = healAmount or 10
    return self
end

function Consumable:OnUse(user)
    if user.health then
        user.health = math.min(user.maxHealth, user.health + self.healAmount)
        printf("%s consumed %s and healed for %d HP! (Current HP: %d)", user.name, self.name, self.healAmount, user.health)
        return true -- Item was consumed
    end
    return false
end

-- Weapon Item
local Weapon = setmetatable({}, {__index = Item})
Weapon.__index = Weapon

function Weapon.new(id, name, desc, weight, damage)
    -- Weapons usually don't stack
    local self = setmetatable(Item.new(id, name, desc, weight, 1, "Weapon"), Weapon)
    self.damage = damage or 5
    self.durability = 100
    return self
end

function Weapon:OnUse(user)
    if not user.equippedWeapon then
        user.equippedWeapon = self
        printf("%s equipped the %s (Damage: %d).", user.name, self.name, self.damage)
    else
        printf("%s unequipped the %s.", user.name, user.equippedWeapon.name)
        user.equippedWeapon = nil
    end
    return false
end

-- ==========================================
-- 4. ITEM DATABASE
-- ==========================================
local ItemDatabase = {}
ItemDatabase.Items = {
    ["apple"] = Consumable.new("apple", "Red Apple", "A juicy red apple.", 0.2, 10, 15),
    ["potion"] = Consumable.new("potion", "Health Potion", "Restores 50 HP.", 0.5, 5, 50),
    ["sword"] = Weapon.new("sword", "Iron Sword", "A basic iron blade.", 4.5, 25),
    ["stone"] = Item.new("stone", "Smooth Stone", "Just a rock.", 1.0, 99, "Material")
}

function ItemDatabase.CreateItem(id)
    local template = ItemDatabase.Items[id]
    if template then
        return template:Clone()
    end
    print("Warning: Item ID '" .. tostring(id) .. "' not found in database.")
    return nil
end

-- ==========================================
-- 5. INVENTORY SYSTEM
-- ==========================================
local Inventory = {}
Inventory.__index = Inventory

function Inventory.new(capacity, maxWeight)
    local self = setmetatable({}, Inventory)
    self.slots = {}
    self.capacity = capacity or 20
    self.maxWeight = maxWeight or 50.0
    self.currentWeight = 0.0
    return self
end

function Inventory:CalculateWeight()
    local total = 0
    for _, item in ipairs(self.slots) do
        total = total + item:GetTotalWeight()
    end
    self.currentWeight = total
    return total
end

function Inventory:CanAccept(item, amount)
    amount = amount or 1
    if #self.slots >= self.capacity and not self:HasSpaceInStacks(item.id, amount) then
        return false, "Inventory is full."
    end
    if self.currentWeight + (item.weight * amount) > self.maxWeight then
        return false, "Overencumbered."
    end
    return true, "Success"
end

function Inventory:HasSpaceInStacks(id, amount)
    for _, slotItem in ipairs(self.slots) do
        if slotItem.id == id and slotItem.stackCount < slotItem.maxStack then
            return true
        end
    end
    return false
end

function Inventory:AddItem(item, amount)
    amount = amount or 1
    local canAccept, reason = self:CanAccept(item, amount)
    if not canAccept then
        printf("Cannot add %s: %s", item.name, reason)
        return false
    end

    local amountLeft = amount
    -- Try to fill existing stacks first
    for _, slotItem in ipairs(self.slots) do
        if slotItem.id == item.id and slotItem.stackCount < slotItem.maxStack then
            local spaceLeft = slotItem.maxStack - slotItem.stackCount
            if amountLeft <= spaceLeft then
                slotItem.stackCount = slotItem.stackCount + amountLeft
                amountLeft = 0
                break
            else
                slotItem.stackCount = slotItem.maxStack
                amountLeft = amountLeft - spaceLeft
            end
        end
    end

    -- Create new stacks if there are leftovers
    while amountLeft > 0 do
        local newItem = item:Clone()
        if amountLeft <= newItem.maxStack then
            newItem.stackCount = amountLeft
            table.insert(self.slots, newItem)
            amountLeft = 0
        else
            newItem.stackCount = newItem.maxStack
            table.insert(self.slots, newItem)
            amountLeft = amountLeft - newItem.maxStack
        end
    end

    self:CalculateWeight()
    return true
end

function Inventory:RemoveItem(id, amount)
    amount = amount or 1
    local amountLeft = amount

    -- Iterate backwards to safely remove empty stacks
    for i = #self.slots, 1, -1 do
        local slotItem = self.slots[i]
        if slotItem.id == id then
            if slotItem.stackCount > amountLeft then
                slotItem.stackCount = slotItem.stackCount - amountLeft
                amountLeft = 0
                break
            else
                amountLeft = amountLeft - slotItem.stackCount
                table.remove(self.slots, i)
            end
        end
    end

    self:CalculateWeight()
    if amountLeft > 0 then
        return false -- Didn't have enough to remove the full amount
    end
    return true
end

function Inventory:Print()
    print("\n--- INVENTORY ---")
    printf("Weight: %.1f / %.1f", self.currentWeight, self.maxWeight)
    printf("Slots: %d / %d", #self.slots, self.capacity)
    if #self.slots == 0 then
        print(" (Empty)")
    else
        for i, item in ipairs(self.slots) do
            printf(" [%d] %s (x%d) - %.1f kg - Type: %s", i, item.name, item.stackCount, item:GetTotalWeight(), item.type)
        end
    end
    print("-----------------\n")
end

-- ==========================================
-- 6. WORLD / INTERACTION SYSTEM
-- ==========================================
local World = {
    GroundItems = {}
}

function World.SpawnItemOnGround(id, amount, x, y, z)
    local item = ItemDatabase.CreateItem(id)
    if not item then return end
    item.stackCount = amount or 1
    
    local worldItem = {
        item = item,
        x = x or 0,
        y = y or 0,
        z = z or 0,
        uid = tostring(math.random(10000, 99999))
    }
    table.insert(World.GroundItems, worldItem)
    printf("* Dropped %sx %s on the ground at (%.1f, %.1f, %.1f)", item.stackCount, item.name, x, y, z)
end

function World.GetItemsInRange(x, y, z, range)
    local inRange = {}
    for i, wItem in ipairs(World.GroundItems) do
        local dist = math.sqrt((wItem.x - x)^2 + (wItem.y - y)^2 + (wItem.z - z)^2)
        if dist <= range then
            table.insert(inRange, {worldItem = wItem, index = i, distance = dist})
        end
    end
    return inRange
end

function World.RemoveGroundItem(index)
    table.remove(World.GroundItems, index)
end

-- ==========================================
-- 7. PLAYER ENTITY
-- ==========================================
local Player = {}
Player.__index = Player

function Player.new(name)
    local self = setmetatable({}, Player)
    self.name = name
    self.maxHealth = 100
    self.health = 50
    self.inventory = Inventory.new(10, 30.0) -- 10 slots, 30kg max
    self.x = 0
    self.y = 0
    self.z = 0
    self.equippedWeapon = nil
    self.interactionRange = 2.5
    return self
end

function Player:MoveTo(x, y, z)
    self.x, self.y, self.z = x, y, z
    printf("%s moved to (%.1f, %.1f, %.1f)", self.name, x, y, z)
end

function Player:InteractNearby()
    print("\n* Searching for nearby items...")
    local nearby = World.GetItemsInRange(self.x, self.y, self.z, self.interactionRange)
    
    if #nearby == 0 then
        print("Nothing nearby to interact with.")
        return
    end

    -- Pick up all nearby items
    -- Sorting backwards so array indices don't shift during removal
    for i = #nearby, 1, -1 do
        local data = nearby[i]
        local wItem = data.worldItem
        local success = self.inventory:AddItem(wItem.item, wItem.item.stackCount)
        
        if success then
            printf(">> Picked up %s (x%d)", wItem.item.name, wItem.item.stackCount)
            World.RemoveGroundItem(data.index)
        else
            printf(">> Failed to pick up %s (Inventory Full)", wItem.item.name)
        end
    end
end

function Player:UseItemFromInventory(slotIndex)
    local item = self.inventory.slots[slotIndex]
    if not item then
        print("Invalid inventory slot.")
        return
    end

    -- Trigger the polymorphism OnUse
    local consumed = item:OnUse(self)
    
    if consumed then
        self.inventory:RemoveItem(item.id, 1)
    end
end

function Player:DropItem(slotIndex, amount)
    local item = self.inventory.slots[slotIndex]
    if not item then return end
    
    amount = amount or 1
    if amount > item.stackCount then amount = item.stackCount end

    self.inventory:RemoveItem(item.id, amount)
    World.SpawnItemOnGround(item.id, amount, self.x, self.y, self.z)
end

-- ==========================================
-- 8. EXECUTION / DEMONSTRATION
-- ==========================================

math.randomseed(os.time())

print("--- INITIALIZING WORLD ---")
-- Spawn some items in the world
World.SpawnItemOnGround("sword", 1, 0, 0, 0)
World.SpawnItemOnGround("apple", 5, 1, 0, 0)
World.SpawnItemOnGround("stone", 20, 0, 0, 2)
World.SpawnItemOnGround("potion", 2, 10, 0, 10) -- Out of range

-- Create Player
local hero = Player.new("Arthur")
hero:MoveTo(0, 0, 0)

-- Interaction
hero:InteractNearby()

-- View Inventory
hero.inventory:Print()

-- Use an item (eating an apple to heal)
hero:UseItemFromInventory(2) -- Slot 2 is the Apple stack
hero.inventory:Print()

-- Equip a weapon
hero:UseItemFromInventory(1) -- Slot 1 is the Sword

-- Drop items
print("\n* Dropping some stones...")
hero:DropItem(3, 10) -- Drops 10 stones from slot 3
hero.inventory:Print()

-- Move to the potion and pick it up
hero:MoveTo(10, 0, 10)
hero:InteractNearby()
hero.inventory:Print()

-- ==========================================
-- END SCRIPT
-- ==========================================