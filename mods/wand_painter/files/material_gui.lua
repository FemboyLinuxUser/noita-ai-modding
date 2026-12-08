dofile_once("data/scripts/lib/utilities.lua")
dofile_once("mods/wand_painter/files/materials.lua")

local gui
local panel_open = false
local mouse_over_panel = false
local dragging = nil
local BLOCK_SIZE = 100
local PIXEL = "mods/wand_painter/files/ui/pixel.png"
local ICON_DIR = "mods/wand_painter/files/ui/material_icons/"
local GRID_COLS = 4
local SLOT_COUNT = 10
local QUICK_SLOT_Y = 0

local function inside(x, y, rx, ry, rw, rh)
  return x and y and x >= rx and x <= rx + rw and y >= ry and y <= ry + rh
end

local function material_entry(material_name)
  for _, entry in ipairs(WP_MATERIALS) do
    if entry.inventory == material_name then return entry end
  end
  return nil
end

local function material_label(entry)
  local material_id = CellFactory_GetType(entry.inventory)
  local ui_name = GameTextGetTranslatedOrNot(CellFactory_GetUIName(material_id))
  if ui_name == "" then ui_name = entry.label or entry.inventory end
  return ui_name
end

local function draw_scaled_pixel(gui_, id, x, y, w, h, rgb, alpha)
  GuiColorSetForNextWidget(gui_, rgb[1] / 255, rgb[2] / 255, rgb[3] / 255, 1)
  GuiImage(gui_, id, x, y, PIXEL, alpha, math.max(w / 7, 0.01), math.max(h / 7, 0.01))
end

local function draw_hollow_rect(gui_, new_id, x, y, w, h, rgb)
  draw_scaled_pixel(gui_, new_id(), x, y, w, h, rgb, 0.12)
  draw_scaled_pixel(gui_, new_id(), x, y, w, 1, rgb, 0.75)
  draw_scaled_pixel(gui_, new_id(), x, y + h - 1, w, 1, rgb, 0.75)
  draw_scaled_pixel(gui_, new_id(), x, y, 1, h, rgb, 0.75)
  draw_scaled_pixel(gui_, new_id(), x + w - 1, y, 1, h, rgb, 0.75)
end

local function item_ui_sprite(item)
  local comp = item and EntityGetFirstComponentIncludingDisabled(item, "ItemComponent")
  if not comp then return nil end
  local ok, sprite = pcall(ComponentGetValue2, comp, "ui_sprite")
  if ok and sprite and sprite ~= "" then return sprite end
  return nil
end

local function create_block(player, inventory, material_name, available, slot_x)
  local amount = math.min(available, BLOCK_SIZE)
  if amount <= 0 then return end

  local existing = wp_inventory_item_at_slot(player, slot_x, QUICK_SLOT_Y)
  local existing_material = existing and wp_get_var(existing, "material_name") or nil
  if existing and existing_material and existing_material ~= "" and not wp_migrate_legacy_block(player, existing) then
    existing = nil
  end
  if existing then
    existing_material = wp_get_var(existing, "material_name")
    if existing_material ~= material_name then
      wp_log(("quick slot %d is occupied; block not created"):format(slot_x + 1))
      GamePrint("That quick slot is occupied")
      return
    end
    local removed = wp_remove_material(inventory, material_name, amount)
    if removed <= 0 then return end
    local _, existing_amount = wp_get_var(existing, "amount")
    wp_set_var(existing, "amount", "", (tonumber(existing_amount) or 0) + removed)
    wp_log(("added %d %s material to existing block in slot %d"):format(removed, material_name, slot_x + 1))
    return
  end

  local x, y = EntityGetTransform(player)
  local block = EntityLoad("mods/wand_painter/files/items/material_block.xml", x, y)
  if not block or block == 0 then return end

  local removed = wp_remove_material(inventory, material_name, amount)
  if removed <= 0 then
    EntityKill(block)
    return
  end

  wp_set_var(block, "material_name", material_name, 0)
  wp_set_var(block, "amount", "", removed)
  wp_set_var(block, "inventory_charged", "", 1)
  wp_set_item_inventory_slot(block, slot_x, QUICK_SLOT_Y)
  GamePickUpInventoryItem(player, block, false)
  wp_set_item_inventory_slot(block, slot_x, QUICK_SLOT_Y)
  wp_log(("created %s block with %d material for quick slot %d"):format(material_name, removed, slot_x + 1))
end

function material_gui_mouse_over()
  return mouse_over_panel
end

local function draw_build_ghost(gui_, new_id, player)
  local active = wp_active_item(player)
  local frame = GameGetFrameNum()
  local _, marker_id = wp_get_var(player, "wp_active_block_id")
  local _, marker_frame = wp_get_var(player, "wp_active_block_frame")
  marker_id = tonumber(marker_id) or 0
  marker_frame = tonumber(marker_frame) or -1000
  if marker_id ~= 0 and frame - marker_frame <= 4 then
    active = marker_id
  end
  if not active or active == 0 then return end
  local material_name = wp_get_var(active, "material_name")
  if not material_name or material_name == "" then return end
  local entry = material_entry(material_name)
  if not entry then return end

  local wx, wy = wp_mouse_world(player)
  if not wx then return end
  local gx, gy = wp_world_to_gui(gui_, wx, wy)
  if not gx then return end
  local _, _, camera_w, camera_h = GameGetCameraBounds()
  local screen_w, screen_h = GuiGetScreenDimensions(gui_)
  if not camera_w or camera_w == 0 or not camera_h or camera_h == 0 then return end

  local world_size = 8
  local w = math.max(3, world_size / camera_w * screen_w)
  local h = math.max(3, world_size / camera_h * screen_h)
  local x = gx - w / 2
  local y = gy - h / 2
  GuiZSetForNextWidget(gui_, -500)
  draw_hollow_rect(gui_, new_id, x, y, w, h, entry.color)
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

    draw_build_ghost(gui, new_id, player)

    if GuiButton(gui, new_id(), 108, screen_h - 14, panel_open and "[Close materials]" or "[Materials]") then
      panel_open = not panel_open
      wp_log("material panel " .. (panel_open and "opened" or "closed"))
    end
    local _, _, toggle_hovered = GuiGetPreviousWidgetInfo(gui)
    mouse_over_panel = mouse_over_panel or toggle_hovered

    local mouse_x, mouse_y = wp_mouse_gui(gui)
    local just_down = InputIsMouseButtonJustDown(1)
    local just_up = InputIsMouseButtonJustUp(1)

    if not panel_open then
      if dragging and not InputIsMouseButtonDown(1) then dragging = nil end
      mouse_over_panel = mouse_over_panel or dragging ~= nil
      return
    end

    local win_w = 196
    local win_h = 149
    local win_x, win_y = 4, math.max(4, screen_h - win_h - 22)
    local grid_x, grid_y = win_x + 8, win_y + 17
    local cell_w, cell_h, cell_gap = 30, 27, 2
    local slot_label_y = win_y + 104
    local slot_y = win_y + 116
    local slot_size = 17

    mouse_over_panel = mouse_over_panel or inside(mouse_x, mouse_y, win_x, win_y, win_w, win_h) or dragging ~= nil

    local cell_positions = {}
    local counts = {}
    for i, entry in ipairs(WP_MATERIALS) do
      local col = (i - 1) % GRID_COLS
      local row = math.floor((i - 1) / GRID_COLS)
      cell_positions[i] = {
        x = grid_x + col * (cell_w + cell_gap),
        y = grid_y + row * (cell_h + cell_gap),
      }
      counts[entry.inventory] = wp_material_count(inventory, entry.inventory)
    end

    if just_down and mouse_x then
      for i, entry in ipairs(WP_MATERIALS) do
        local pos = cell_positions[i]
        if counts[entry.inventory] > 0 and inside(mouse_x, mouse_y, pos.x, pos.y, cell_w, cell_h) then
          dragging = {
            material = entry.inventory,
            count = counts[entry.inventory],
            label = material_label(entry),
          }
          break
        end
      end
    end

    GuiZSetForNextWidget(gui, 20)
    GuiImageNinePiece(gui, new_id(), win_x, win_y, win_w, win_h)
    GuiText(gui, win_x + 5, win_y + 3, "Materials")

    local hovered_material = nil
    for i, entry in ipairs(WP_MATERIALS) do
      local pos = cell_positions[i]
      local count = counts[entry.inventory]
      local alpha = count > 0 and 1 or 0.28
      GuiImageNinePiece(gui, new_id(), pos.x, pos.y, cell_w, cell_h, 0.72)
      GuiImage(gui, new_id(), pos.x + 9, pos.y + 2, ICON_DIR .. entry.inventory .. ".png", alpha, 1)
      GuiText(gui, pos.x + 2, pos.y + 18, tostring(count), 0.75)
      if inside(mouse_x, mouse_y, pos.x, pos.y, cell_w, cell_h) then
        hovered_material = material_label(entry)
      end
    end

    GuiText(gui, win_x + 5, slot_label_y, "Drag to quick slots", 0.8)

    local slot_positions = {}
    for slot = 0, SLOT_COUNT - 1 do
      local sx = win_x + 8 + slot * 18
      slot_positions[slot] = { x = sx, y = slot_y }
      local target_active = dragging and inside(mouse_x, mouse_y, sx, slot_y, slot_size, slot_size)
      if target_active then
        GuiColorSetForNextWidget(gui, 0.3, 0.9, 0.4, 1)
      end
      GuiImageNinePiece(gui, new_id(), sx, slot_y, slot_size, slot_size, target_active and 1 or 0.72)
      GuiText(gui, sx + 5, slot_y + 1, tostring((slot + 1) % 10), 0.55)

      local item = wp_inventory_item_at_slot(player, slot, QUICK_SLOT_Y)
      if item then
        local item_material = wp_get_var(item, "material_name")
        local sprite = item_material and item_material ~= "" and ICON_DIR .. item_material .. ".png" or item_ui_sprite(item)
        if sprite then
          GuiImage(gui, new_id(), sx + 2, slot_y + 2, sprite, 0.95, 0.75)
        end
      end
    end

    local status = hovered_material or "Drop creates up to 100 cells"
    if dragging then status = "Dragging " .. dragging.label end
    GuiText(gui, win_x + 5, win_y + 136, status, 0.72)

    if just_up and dragging and mouse_x then
      for slot = 0, SLOT_COUNT - 1 do
        local pos = slot_positions[slot]
        if inside(mouse_x, mouse_y, pos.x, pos.y, slot_size, slot_size) then
          create_block(player, inventory, dragging.material, dragging.count, slot)
          break
        end
      end
      dragging = nil
    elseif dragging and not InputIsMouseButtonDown(1) then
      dragging = nil
    end

    if dragging and mouse_x then
      GuiZSetForNextWidget(gui, -600)
      GuiImage(gui, new_id(), mouse_x - 6, mouse_y - 6, ICON_DIR .. dragging.material .. ".png", 0.82, 1)
    end
  end)
  if not ok then
    wp_log("material GUI error: " .. tostring(err))
  end
end
