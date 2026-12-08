dofile_once("data/scripts/lib/utilities.lua")
dofile_once("mods/wand_painter/files/materials.lua")

function material_area_checker_success(pos_x, pos_y)
  local ok, err = pcall(function()
    local probe = GetUpdatedEntityID()
    local probe_x, probe_y = EntityGetTransform(probe)
    pos_x = tonumber(pos_x) or probe_x
    pos_y = tonumber(pos_y) or probe_y
    local terrain_material = wp_get_var(probe, "terrain_material")
    local inventory_material = wp_get_var(probe, "inventory_material")
    if not terrain_material or terrain_material == "" then return end
    if not inventory_material or inventory_material == "" then
      inventory_material = terrain_material
    end

    local player = wp_get_player()
    local inventory = wp_ensure_material_inventory(player)
    if inventory == 0 then return end

    local material_id = CellFactory_GetType(terrain_material)
    local air_id = CellFactory_GetType("air")
    local x = math.floor(pos_x) - 1
    local y = math.floor(pos_y) - 1
    ConvertMaterialOnAreaInstantly(x, y, 3, 3, material_id, air_id, true, false)

    -- MaterialAreaCheckerComponent reports presence, not the exact cell count.
    -- The fixed yield approximates the solid cells in the 3x3 probe area.
    local yield = 4
    wp_add_material(inventory, inventory_material, yield)
    wp_log(("mined %s as %s at %d, %d"):format(terrain_material, inventory_material, x, y))
  end)
  if not ok then
    wp_log("material probe error: " .. tostring(err))
  end
end
