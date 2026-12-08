local entity_id = GetUpdatedEntityID()
local x, y = EntityGetTransform(entity_id)

local owner = EntityGetRootEntity(entity_id)
EntityInflictDamage(owner, 100 / 25, "DAMAGE_FIRE", "$adventure_mode_heatstroke", "NORMAL", 0, 0)
