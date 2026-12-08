dofile_once("data/scripts/lib/utilities.lua")
dofile_once("mods/wand_painter/files/materials.lua")

local USE_INTERVAL = 7

local function update_block()
  local item = GetUpdatedEntityID()
  if not item or item == 0 then return end

  local material_name = wp_get_var(item, "material_name")
  local _, amount = wp_get_var(item, "amount")
  amount = tonumber(amount) or 0
  if not material_name or material_name == "" or amount <= 0 then
    EntityKill(item)
    return
  end

  -- The LuaComponent is tagged enabled_in_hand, so reaching this point means
  -- the item is the currently held one; querying Inventory2Component here is fragile.
  local player = wp_get_player()
  if not player or not wp_fire_down(player) then return end

  local frame = GameGetFrameNum()
  local _, stored_use_frame = wp_get_var(item, "last_use_frame")
  local last_use_frame = tonumber(stored_use_frame) or -1000
  if frame - last_use_frame < USE_INTERVAL then return end

  local mx, my = wp_mouse_world(player)
  if not mx then return end

  SetRandomSeed(frame, item)
  local count = math.min(amount, Random(6, 10))
  local inventory = wp_ensure_material_inventory(player)
  local removed = wp_remove_material(inventory, material_name, count)
  if removed <= 0 then
    wp_log(("material block %d has no %s left in the material inventory"):format(item, material_name))
    wp_set_var(item, "amount", "", 0)
    EntityKill(item)
    return
  end

  GameCreateParticle(material_name, mx, my, removed, 12, -8, false, false, true)
  wp_set_var(item, "last_use_frame", "", frame)

  amount = amount - removed
  wp_set_var(item, "amount", "", amount)
  if amount <= 0 then
    wp_log(("material block %d empty, removing"):format(item))
    EntityKill(item)
  end
end

local ok, err = pcall(update_block)
if not ok then
  wp_log("material block error: " .. tostring(err))
end
