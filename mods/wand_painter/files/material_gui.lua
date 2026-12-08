dofile_once("data/scripts/lib/utilities.lua")
dofile_once("mods/wand_painter/files/materials.lua")

local gui
local panel_open = false
local mouse_over_panel = false
local BLOCK_SIZE = 100

local function create_block(player, material_name, available)
  local amount = math.min(available, BLOCK_SIZE)
  if amount <= 0 then return end

  local x, y = EntityGetTransform(player)
  local block = EntityLoad("mods/wand_painter/files/items/material_block.xml", x, y)
  if not block or block == 0 then return end

  wp_set_var(block, "material_name", material_name, 0)
  wp_set_var(block, "amount", "", amount)
  GamePickUpInventoryItem(player, block, false)
  wp_log(("created %s block with %d material"):format(material_name, amount))
end

function material_gui_mouse_over()
  return mouse_over_panel
end

function material_gui_update()
  local ok, err = pcall(function()
    gui = gui or GuiCreate()
    GuiStartFrame(gui)
    mouse_over_panel = false

    local id = 7000
    local function new_id()
      id = id + 1
      return id
    end

    local player = wp_get_player()
    if not player then return end
    local inventory = wp_ensure_material_inventory(player)
    local _, screen_h = GuiGetScreenDimensions(gui)

    if GuiButton(gui, new_id(), 108, screen_h - 14, panel_open and "[Close materials]" or "[Materials]") then
      panel_open = not panel_open
      wp_log("material panel " .. (panel_open and "opened" or "closed"))
    end
    local _, _, toggle_hovered = GuiGetPreviousWidgetInfo(gui)
    mouse_over_panel = mouse_over_panel or toggle_hovered

    if not panel_open then return end

    local rows = #WP_MATERIALS
    local win_w, win_h = 176, 26 + rows * 13
    local win_x, win_y = 4, math.max(4, screen_h - win_h - 22)
    GuiZSetForNextWidget(gui, 20)
    GuiImageNinePiece(gui, new_id(), win_x, win_y, win_w, win_h)
    local _, _, background_hovered = GuiGetPreviousWidgetInfo(gui)
    mouse_over_panel = mouse_over_panel or background_hovered
    GuiText(gui, win_x + 5, win_y + 3, "Materials")

    for i, entry in ipairs(WP_MATERIALS) do
      local material_name = entry.inventory
      local material_id = CellFactory_GetType(material_name)
      local ui_name = GameTextGetTranslatedOrNot(CellFactory_GetUIName(material_id))
      if ui_name == "" then ui_name = entry.label or material_name end
      local count = wp_material_count(inventory, material_name)
      local row_y = win_y + 14 + (i - 1) * 13

      GuiText(gui, win_x + 5, row_y, ("%s: %d"):format(ui_name, count))
      if count > 0 and GuiButton(gui, new_id(), win_x + 126, row_y - 1, "[Block]") then
        create_block(player, material_name, count)
      end
      local _, _, row_hovered = GuiGetPreviousWidgetInfo(gui)
      mouse_over_panel = mouse_over_panel or row_hovered
    end
  end)
  if not ok then
    wp_log("material GUI error: " .. tostring(err))
  end
end
