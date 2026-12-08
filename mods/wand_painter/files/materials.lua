dofile_once("data/scripts/lib/utilities.lua")

WP_MATERIALS = {
  { inventory = "grass", terrain = "grass" },
  { inventory = "soil", terrain = "soil" },
  { inventory = "wood_loose", terrain = "wood_static", label = "wood" },
  { inventory = "rock_loose", terrain = "rock_static", label = "rock" },
  { inventory = "coal", terrain = "coal_static" },
  { inventory = "gold", terrain = "gold_static" },
  { inventory = "oil", terrain = "oil" },
  { inventory = "sand", terrain = "sand_static" },
  { inventory = "water", terrain = "water" },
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
