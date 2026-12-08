dofile_once("data/scripts/lib/utilities.lua")
dofile_once("mods/wand_painter/files/materials.lua")

local RANGE = 48
local PROBE_INTERVAL = 12

local function spawn_probe(terrain_material, x, y)
  local probe = EntityLoad("mods/wand_painter/files/entities/material_probe.xml", x, y)
  if not probe or probe == 0 then return end

  wp_set_var(probe, "terrain_material", terrain_material, 0)
  wp_set_var(probe, "inventory_material", WP_TERRAIN_TO_INVENTORY[terrain_material] or terrain_material, 0)

  local checker = EntityGetFirstComponentIncludingDisabled(probe, "MaterialAreaCheckerComponent")
  if checker then
    local material_id = CellFactory_GetType(terrain_material)
    component_write(checker, {
      material = material_id,
      material2 = material_id,
      look_for_failure = false,
      count_min = 1,
      always_check_fullness = true,
      kill_after_message = true,
    })
  end
end

local function clear_pending_area(item, frame)
  local _, clear_frame = wp_get_var(item, "pending_clear_frame")
  clear_frame = tonumber(clear_frame) or -1
  if clear_frame < 0 or frame < clear_frame then return end

  local _, clear_x = wp_get_var(item, "pending_clear_x")
  local _, clear_y = wp_get_var(item, "pending_clear_y")
  clear_x = math.floor(tonumber(clear_x) or 0) - 1
  clear_y = math.floor(tonumber(clear_y) or 0) - 1

  -- The probes normally credit and remove the matching material first. This
  -- delayed material-specific clear is the visible fallback if a checker fails.
  local air_id = CellFactory_GetType("air")
  for _, material_name in ipairs(WP_PROBE_MATERIALS) do
    ConvertMaterialOnAreaInstantly(clear_x, clear_y, 3, 3, CellFactory_GetType(material_name), air_id, true, false)
  end
  wp_set_var(item, "pending_clear_frame", "", -1)
end

local function update_pickaxe()
  local item = GetUpdatedEntityID()
  if not item or item == 0 then return end

  local frame = GameGetFrameNum()
  clear_pending_area(item, frame)

  -- The LuaComponent is tagged enabled_in_hand, so reaching this point means
  -- the item is the currently held one; querying Inventory2Component here is fragile.
  local player = wp_get_player()
  if not player or not wp_fire_down(player) then return end

  local _, stored_probe_frame = wp_get_var(item, "last_probe_frame")
  local last_probe_frame = tonumber(stored_probe_frame) or -1000
  if frame - last_probe_frame < PROBE_INTERVAL then return end

  local mx, my = wp_mouse_world(player)
  if not mx then return end
  local px, py = EntityGetTransform(player)
  local dx, dy = mx - px, my - py
  local dist = math.sqrt(dx * dx + dy * dy)
  if dist > RANGE then
    dx, dy = dx / dist * RANGE, dy / dist * RANGE
  end
  local tx, ty = px + dx, py + dy

  local surface_hit, surface_x, surface_y = RaytraceSurfaces(px, py, tx, ty)
  local liquiform_hit, liquiform_x, liquiform_y = RaytraceSurfacesAndLiquiform(px, py, tx, ty)
  local did_hit, hit_x, hit_y = surface_hit, surface_x, surface_y
  if liquiform_hit then
    -- RaytraceSurfaces passes through water and oil; the liquiform ray sees those pockets.
    did_hit, hit_x, hit_y = true, liquiform_x, liquiform_y
  end
  if not did_hit then return end

  wp_set_var(item, "last_probe_frame", "", frame)
  GameCreateParticle("spark", hit_x, hit_y, 2, 0, -12, true, false, true)
  for _, material_name in ipairs(WP_PROBE_MATERIALS) do
    spawn_probe(material_name, hit_x, hit_y)
  end
  wp_set_var(item, "pending_clear_x", "", math.floor(hit_x))
  wp_set_var(item, "pending_clear_y", "", math.floor(hit_y))
  wp_set_var(item, "pending_clear_frame", "", frame + 2)
  wp_log(("pickaxe probing %.1f, %.1f"):format(hit_x, hit_y))
end

local ok, err = pcall(update_pickaxe)
if not ok then
  wp_log("pickaxe error: " .. tostring(err))
end
