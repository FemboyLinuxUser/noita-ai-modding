dofile_once("data/scripts/lib/utilities.lua")

WP_MATERIALS = {
  { inventory = "grass", terrain = "grass", color = { 58, 187, 48 } },
  { inventory = "soil", terrain = "soil", color = { 96, 78, 45 } },
  { inventory = "wood_loose", terrain = "wood_static", label = "wood", color = { 132, 82, 24 } },
  { inventory = "rock_loose", terrain = "rock_static", label = "rock", color = { 147, 125, 88 } },
  { inventory = "coal", terrain = "coal_static", color = { 80, 80, 82 } },
  { inventory = "gold", terrain = "gold_static", color = { 235, 205, 1 } },
  { inventory = "oil", terrain = "oil", color = { 59, 59, 60 } },
  { inventory = "sand", terrain = "sand_static", color = { 235, 205, 0 } },
  { inventory = "water", terrain = "water", color = { 47, 110, 150 } },
}

WP_TERRAIN_TO_INVENTORY = {}
WP_PROBE_MATERIALS = {}
local probe_material_seen = {}
for _, entry in ipairs(WP_MATERIALS) do
  WP_TERRAIN_TO_INVENTORY[entry.terrain] = entry.inventory
  for _, material_name in ipairs({ entry.terrain, entry.inventory }) do
    if not probe_material_seen[material_name] then
      probe_material_seen[material_name] = true
      WP_PROBE_MATERIALS[#WP_PROBE_MATERIALS + 1] = material_name
    end
  end
end

-- The starting arena shell is temple brick rather than one of the terrain
-- layers. Let the pickaxe remove it and credit it as ordinary rock without
-- adding a duplicate rock row to the material GUI.
WP_TERRAIN_TO_INVENTORY["templebrick_static"] = "rock_loose"
if not probe_material_seen["templebrick_static"] then
  probe_material_seen["templebrick_static"] = true
  WP_PROBE_MATERIALS[#WP_PROBE_MATERIALS + 1] = "templebrick_static"
end

function wp_log(msg)
  print("[wand_painter] " .. tostring(msg))
end

function wp_get_player()
  local players = EntityGetWithTag("player_unit") or {}
  return players[1]
end

function wp_get_var(entity, name)
  for _, comp in ipairs(EntityGetComponentIncludingDisabled(entity, "VariableStorageComponent") or {}) do
    if ComponentGetValue2(comp, "name") == name then
      return ComponentGetValue2(comp, "value_string"), ComponentGetValue2(comp, "value_int")
    end
  end
  return nil, nil
end

function wp_set_var(entity, name, value_string, value_int)
  for _, comp in ipairs(EntityGetComponentIncludingDisabled(entity, "VariableStorageComponent") or {}) do
    if ComponentGetValue2(comp, "name") == name then
      ComponentSetValue2(comp, "value_string", value_string or "")
      ComponentSetValue2(comp, "value_int", value_int or 0)
      return
    end
  end
  EntityAddComponent2(entity, "VariableStorageComponent", {
    name = name,
    value_string = value_string or "",
    value_int = value_int or 0,
  })
end

function wp_ensure_material_inventory(player)
  if not player or player == 0 then return 0 end
  local children = EntityGetAllChildren(player, "wand_painter_material_inventory") or {}
  if #children > 0 then return children[1] end

  local inventory = EntityCreateNew("wand_painter_material_inventory")
  EntityAddTag(inventory, "wand_painter_material_inventory")
  EntityAddComponent2(inventory, "MaterialInventoryComponent", {
    max_capacity = -1,
    drop_as_item = false,
    on_death_spill = false,
    leak_gently = false,
  })
  EntityAddChild(player, inventory)
  wp_log("created material inventory for player " .. tostring(player))
  return inventory
end

local function wp_count_var_name(material_name)
  return "wp_count_" .. material_name
end

function wp_material_count(inventory, material_name)
  if not inventory or inventory == 0 then return 0 end

  -- Keep a mirrored count in VariableStorage: count_per_material_type is a
  -- custom double-vector whose runtime access is unreliable in some game versions.
  local _, shadow_count = wp_get_var(inventory, wp_count_var_name(material_name))
  if shadow_count ~= nil then
    return tonumber(shadow_count) or 0
  end

  local comp = EntityGetFirstComponentIncludingDisabled(inventory, "MaterialInventoryComponent")
  if not comp then return 0 end
  local material_id = CellFactory_GetType(material_name)
  local size = ComponentGetVectorSize(comp, "count_per_material_type", "float") or 0
  if material_id < 0 or material_id >= size then return 0 end
  return tonumber(ComponentGetVectorValue(comp, "count_per_material_type", "float", material_id)) or 0
end

function wp_add_material(inventory, material_name, amount)
  amount = math.floor(tonumber(amount) or 0)
  if not inventory or inventory == 0 or amount <= 0 then return end
  local before = wp_material_count(inventory, material_name)
  AddMaterialInventoryMaterial(inventory, material_name, amount)
  wp_set_var(inventory, wp_count_var_name(material_name), "", before + amount)
end

-- RemoveMaterialInventoryMaterial removes the whole material stack, so partial
-- removal is emulated by restoring the remainder immediately afterwards.
function wp_remove_material(inventory, material_name, amount)
  amount = math.floor(tonumber(amount) or 0)
  if not inventory or inventory == 0 or amount <= 0 then return 0 end
  local before = wp_material_count(inventory, material_name)
  local taken = math.min(before, amount)
  if taken <= 0 then return 0 end
  RemoveMaterialInventoryMaterial(inventory, material_name)
  local remainder = before - taken
  if remainder > 0 then
    AddMaterialInventoryMaterial(inventory, material_name, remainder)
  end
  wp_set_var(inventory, wp_count_var_name(material_name), "", remainder)
  return taken
end

-- Blocks created before block ownership moved out of the material inventory
-- were still backed by that inventory. Convert such a block once: move as much
-- backing as actually remains into the block and shrink or remove unbacked excess.
function wp_migrate_legacy_block(player, item)
  local _, charged = wp_get_var(item, "inventory_charged")
  if charged ~= nil then return true end

  local material_name = wp_get_var(item, "material_name")
  local _, amount = wp_get_var(item, "amount")
  amount = tonumber(amount) or 0
  if not material_name or material_name == "" then
    return true
  end
  if amount <= 0 then
    wp_set_var(item, "inventory_charged", "", 1)
    EntityKill(item)
    return false
  end

  local inventory = wp_ensure_material_inventory(player)
  local backed = math.min(amount, wp_material_count(inventory, material_name))
  if backed > 0 then
    wp_remove_material(inventory, material_name, backed)
  end
  wp_set_var(item, "amount", "", backed)
  wp_set_var(item, "inventory_charged", "", 1)
  if backed <= 0 then
    wp_log(("legacy material block %d has no backed %s left, removing"):format(item, material_name))
    EntityKill(item)
    return false
  end
  wp_log(("migrated legacy material block %d with %d backed %s"):format(item, backed, material_name))
  return true
end

function wp_active_item(player)
  if not player or player == 0 then return 0 end
  local inv = EntityGetFirstComponentIncludingDisabled(player, "Inventory2Component")
  if not inv then return 0 end
  return ComponentGetValue2(inv, "mActiveItem") or 0
end

function wp_item_is_active(item)
  local player = wp_get_player()
  return player and wp_active_item(player) == item, player
end

function wp_item_inventory_slot(item)
  local comp = item and EntityGetFirstComponentIncludingDisabled(item, "ItemComponent")
  if not comp then return nil, nil end
  local ok, x, y = pcall(ComponentGetValue2, comp, "inventory_slot")
  if ok then return tonumber(x), tonumber(y) end

  local members = ComponentGetMembers(comp)
  if members then
    return tonumber(members["inventory_slot.x"]), tonumber(members["inventory_slot.y"])
  end
  return nil, nil
end

function wp_set_item_inventory_slot(item, slot_x, slot_y)
  local comp = item and EntityGetFirstComponentIncludingDisabled(item, "ItemComponent")
  if not comp then return false end
  local ok = pcall(ComponentSetValue2, comp, "inventory_slot", slot_x, slot_y or 0)
  if not ok then
    ok = pcall(ComponentSetValueVector2, comp, "inventory_slot", slot_x, slot_y or 0)
  end
  return ok
end

function wp_inventory_item_at_slot(player, slot_x, slot_y)
  slot_y = slot_y or 0
  for _, item in ipairs(GameGetAllInventoryItems(player) or {}) do
    -- GameGetAllInventoryItems also returns backpack contents. Quick and full
    -- inventory slots use overlapping coordinates, so only quick children count here.
    local parent = EntityGetParent(item)
    if EntityGetName(parent) == "inventory_quick" then
      local x, y = wp_item_inventory_slot(item)
      if x == slot_x and y == slot_y then
        return item
      end
    end
  end
  return nil
end

function wp_world_to_gui(gui, world_x, world_y)
  local screen_w, screen_h = GuiGetScreenDimensions(gui)
  local camera_x, camera_y, camera_w, camera_h = GameGetCameraBounds()
  if not screen_w or screen_w == 0 or not screen_h or screen_h == 0
    or not camera_w or camera_w == 0 or not camera_h or camera_h == 0 then
    return nil, nil
  end
  return (world_x - camera_x) / camera_w * screen_w, (world_y - camera_y) / camera_h * screen_h
end

function wp_mouse_gui(gui)
  local ok, world_x, world_y = pcall(DEBUG_GetMouseWorld)
  if ok and world_x and world_y then
    local gui_x, gui_y = wp_world_to_gui(gui, world_x, world_y)
    if gui_x then return gui_x, gui_y end
  end

  -- Fallback used by EZMouse-style mods: the raw mouse coordinate is normally
  -- reported in a 1280x720 logical screen regardless of the GUI resolution.
  local raw_x, raw_y = InputGetMousePosOnScreen()
  local screen_w, screen_h = GuiGetScreenDimensions(gui)
  if raw_x and screen_w and screen_w ~= 0 then
    return raw_x * screen_w / 1280, raw_y * screen_h / 720
  end
  return nil, nil
end

function wp_fire_down(player)
  local controls = player and EntityGetFirstComponentIncludingDisabled(player, "ControlsComponent")
  if not controls or ComponentGetValue2(controls, "enabled") == false then return false end
  if InputIsMouseButtonDown ~= nil and InputIsMouseButtonDown(1) then return true end
  return ComponentGetValue2(controls, "mButtonDownFire") == true
    or ComponentGetValue2(controls, "mButtonDownLeftClick") == true
end

local mouse_gui

function wp_mouse_world(player)
  local ok, x, y = pcall(DEBUG_GetMouseWorld)
  if ok and x and y then return x, y end

  local controls = player and EntityGetFirstComponentIncludingDisabled(player, "ControlsComponent")
  if controls then
    local ok_mouse, sx, sy = pcall(ComponentGetValue2, controls, "mMousePosition")
    if ok_mouse and sx and sy then
      mouse_gui = mouse_gui or GuiCreate()
      local screen_w, screen_h = GuiGetScreenDimensions(mouse_gui)
      local camera_x, camera_y, camera_w, camera_h = GameGetCameraBounds()
      if screen_w and screen_w ~= 0 and screen_h and screen_h ~= 0 and camera_w and camera_h then
        return camera_x + sx / screen_w * camera_w, camera_y + sy / screen_h * camera_h
      end
    end

    local ok_pad, mx, my = pcall(ComponentGetValue2, controls, "mGamePadCursorInWorld")
    if ok_pad and mx and my then return mx, my end
  end
  return nil, nil
end
