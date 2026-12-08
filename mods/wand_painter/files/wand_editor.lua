-- Wand Painter: in-game pixel editor for the player's active wand sprite.
--
-- How the sprite is replaced (chosen after checking tools_modding/lua_api_documentation.txt):
--  * PNGs cannot be written through ModTextFileSetContent, so the ModImage* API is used.
--  * ModImageMakeEditable is documented as "available only in init.lua during mod init" and returns
--    id 0 outside init for filenames that were not created during init. acquire_image() still tries
--    it once at runtime and logs the result; if it returns 0 (expected), the pool below is used.
--  * Pool fallback: wand_editor_init_images() (called from init.lua) creates SLOT_COUNT blank
--    16x8 in-memory images under mods/wand_painter/_virtual/. Apply writes pixels into a slot that
--    has not been displayed yet this session (ModImageIdFromFilename + ModImageSetPixel work
--    everywhere) and switches the wand's AbilityComponent.sprite_file, SpriteComponent("item")
--    .image_file and ItemComponent.ui_sprite to it. A slot is never rewritten after it was shown,
--    because the game may already have uploaded the texture.
--  * Pixels are stored on the wand (VariableStorageComponent), and wands whose image was not
--    written in the current session (e.g. after Continue) are repainted into a fresh slot.
dofile_once("data/scripts/lib/utilities.lua")

local W, H = 16, 8
local GRIP_X, GRIP_Y = 2, 4
local CELL = 8
local SLOT_COUNT = 64
local SLOT_PATH = "mods/wand_painter/_virtual/wand_slot_%02d.png"
local RUNTIME_PATH = "mods/wand_painter/_virtual/wand_rt_%s_%d.png"
local PIXEL_SPRITE = "mods/wand_painter/files/ui/pixel.png"
local SWATCH_SPRITE = "mods/wand_painter/files/ui/swatch.png"
local ERASER_SPRITE = "mods/wand_painter/files/ui/eraser.png"
local PIXELS_VAR = "wand_painter_pixels"
local IMAGE_VAR = "wand_painter_image"
local RESTORE_INTERVAL = 30

local PALETTE = {
  { 0.08, 0.08, 0.10 }, -- black
  { 1.00, 1.00, 1.00 }, -- white
  { 0.55, 0.55, 0.58 }, -- gray
  { 0.85, 0.15, 0.15 }, -- red
  { 1.00, 0.55, 0.10 }, -- orange
  { 1.00, 0.90, 0.20 }, -- yellow
  { 0.25, 0.75, 0.25 }, -- green
  { 0.20, 0.65, 1.00 }, -- light blue
  { 0.45, 0.25, 0.85 }, -- purple
  { 0.50, 0.30, 0.15 }, -- brown
}
local ERASER = 0

local gui
local editor_open = false
local selected_color = 1
local pixels = {}
local editing_wand = 0
local controls_disabled = false

local pool = {}
local slot_used = {}
local images_written = {}
local runtime_supported = nil
local runtime_counter = 0
local session_token = nil

local function log(msg)
  print("[wand_painter] " .. msg)
end

local function clear_pixels()
  for i = 1, W * H do
    pixels[i] = ERASER
  end
end
clear_pixels()

local function encode(px)
  local t = {}
  for i = 1, W * H do
    t[i] = string.format("%x", px[i] or 0)
  end
  return table.concat(t)
end

local function decode(str)
  if type(str) ~= "string" or #str ~= W * H then
    return nil
  end
  local px = {}
  for i = 1, W * H do
    px[i] = tonumber(str:sub(i, i), 16) or 0
    if px[i] > #PALETTE then px[i] = 0 end
  end
  return px
end

local function get_var(entity, name)
  for _, comp in ipairs(EntityGetComponentIncludingDisabled(entity, "VariableStorageComponent") or {}) do
    if ComponentGetValue2(comp, "name") == name then
      return ComponentGetValue2(comp, "value_string")
    end
  end
  return nil
end

local function set_var(entity, name, value)
  for _, comp in ipairs(EntityGetComponentIncludingDisabled(entity, "VariableStorageComponent") or {}) do
    if ComponentGetValue2(comp, "name") == name then
      ComponentSetValue2(comp, "value_string", value)
      return
    end
  end
  EntityAddComponent2(entity, "VariableStorageComponent", { name = name, value_string = value })
end

local function get_player()
  return EntityGetWithTag("player_unit")[1]
end

local function get_active_item()
  local player = get_player()
  if not player then return 0 end
  local inv = EntityGetFirstComponentIncludingDisabled(player, "Inventory2Component")
  if not inv then return 0 end
  return ComponentGetValue2(inv, "mActiveItem") or 0
end

local function is_wand(entity)
  return entity ~= nil and entity ~= 0 and EntityGetIsAlive(entity) and EntityHasTag(entity, "wand")
end

-- Must be called from init.lua: ModImageMakeEditable is only available during mod init.
function wand_editor_init_images()
  if ModImageMakeEditable == nil then
    log("ModImageMakeEditable is nil during init, wand painting disabled")
    return
  end
  for i = 1, SLOT_COUNT do
    local filename = SLOT_PATH:format(i)
    local id = ModImageMakeEditable(filename, W, H)
    if id ~= 0 then
      pool[#pool + 1] = filename
    end
  end
  log(("created %d/%d editable wand image slots"):format(#pool, SLOT_COUNT))
end

local function get_session_token()
  if not session_token then
    local y, mo, d, h, mi, s = GameGetDateAndTimeLocal()
    session_token = string.format("%04d%02d%02d%02d%02d%02d", y, mo, d, h, mi, s)
  end
  return session_token
end

-- Returns filename, image_id of a fresh image that has never been displayed this session.
local function acquire_image()
  if runtime_supported ~= false and ModImageMakeEditable ~= nil then
    runtime_counter = runtime_counter + 1
    local filename = RUNTIME_PATH:format(get_session_token(), runtime_counter)
    local ok, id = pcall(ModImageMakeEditable, filename, W, H)
    if ok and id and id ~= 0 then
      if runtime_supported == nil then
        log("runtime ModImageMakeEditable works, using unique runtime images")
      end
      runtime_supported = true
      return filename, id
    end
    runtime_supported = false
    log("runtime ModImageMakeEditable unavailable (" .. tostring(id) .. "), using init-time image pool")
  elseif ModImageMakeEditable == nil and runtime_supported == nil then
    runtime_supported = false
    log("ModImageMakeEditable is nil at runtime, using init-time image pool")
  end

  for _, filename in ipairs(pool) do
    if not slot_used[filename] then
      slot_used[filename] = true
      local id = ModImageIdFromFilename(filename)
      if id ~= 0 then
        return filename, id
      end
      log("ModImageIdFromFilename returned 0 for " .. filename)
    end
  end
  return nil, 0
end

local function write_image(id, px)
  for y = 0, H - 1 do
    for x = 0, W - 1 do
      local idx = px[y * W + x + 1]
      local c = 0
      if idx ~= ERASER then
        local col = PALETTE[idx]
        c = color_abgr_merge(math.floor(col[1] * 255), math.floor(col[2] * 255), math.floor(col[3] * 255), 255)
      end
      ModImageSetPixel(id, x, y, c)
    end
  end
end

local function set_wand_sprite(wand, filename)
  local ability = EntityGetFirstComponentIncludingDisabled(wand, "AbilityComponent")
  if ability then
    ComponentSetValue2(ability, "sprite_file", filename)
  end
  local sprite = EntityGetFirstComponentIncludingDisabled(wand, "SpriteComponent", "item")
  if sprite then
    ComponentSetValue2(sprite, "image_file", filename)
    ComponentSetValue2(sprite, "offset_x", GRIP_X)
    ComponentSetValue2(sprite, "offset_y", GRIP_Y)
    EntityRefreshSprite(wand, sprite)
  end
  local item = EntityGetFirstComponentIncludingDisabled(wand, "ItemComponent")
  if item then
    ComponentSetValue2(item, "ui_sprite", filename)
  end
  local hotspot = EntityGetFirstComponentIncludingDisabled(wand, "HotspotComponent", "shoot_pos")
  if hotspot then
    ComponentSetValue2(hotspot, "offset", W - 1 - GRIP_X, 0)
  end
end

local function paint_wand(wand, px)
  local filename, id = acquire_image()
  if not filename then
    GamePrint("Wand Painter: no free image slots left, save & quit to free them")
    log("out of image slots")
    return false
  end
  write_image(id, px)
  images_written[filename] = true
  set_wand_sprite(wand, filename)
  set_var(wand, PIXELS_VAR, encode(px))
  set_var(wand, IMAGE_VAR, filename)
  log(("painted wand %d with %s"):format(wand, filename))
  return true
end

-- Wands painted in a previous session reference images that are blank now; repaint them.
local function restore_painted_wands()
  local wands = EntityGetWithTag("wand") or {}
  -- Reserve every saved slot first so a restored wand never takes a slot another stale wand still references.
  for _, wand in ipairs(wands) do
    local image = get_var(wand, IMAGE_VAR)
    if image then slot_used[image] = true end
  end
  for _, wand in ipairs(wands) do
    local image = get_var(wand, IMAGE_VAR)
    if image and not images_written[image] then
      local px = decode(get_var(wand, PIXELS_VAR))
      if px then
        log(("restoring painted wand %d (was %s)"):format(wand, image))
        paint_wand(wand, px)
      end
    end
  end
end

local function set_controls_enabled(enabled)
  if controls_disabled == not enabled then return end
  local player = get_player()
  local controls = player and EntityGetFirstComponentIncludingDisabled(player, "ControlsComponent")
  if not controls then
    controls_disabled = false
    return
  end
  ComponentSetValue2(controls, "enabled", enabled)
  if not enabled then
    for prop, _ in pairs(ComponentGetMembers(controls) or {}) do
      if prop:sub(1, 11) == "mButtonDown" and not prop:find("DelayLine") then
        ComponentSetValue2(controls, prop, false)
      end
    end
  end
  controls_disabled = not enabled
end

local function load_from_wand(wand)
  local px = decode(get_var(wand, PIXELS_VAR))
  if px then
    pixels = px
    log(("loaded pixels from wand %d"):format(wand))
  else
    clear_pixels()
  end
end

local function draw_editor(new_id, screen_w)
  local win_w, win_h = W * CELL + 32, H * CELL + 86
  local win_x, win_y = math.floor(screen_w / 2 - win_w / 2), 40
  local mouse_over = false

  GuiZSetForNextWidget(gui, 20)
  GuiImageNinePiece(gui, new_id(), win_x, win_y, win_w, win_h)
  local _, _, hovered = GuiGetPreviousWidgetInfo(gui)
  mouse_over = mouse_over or hovered

  GuiText(gui, win_x + 4, win_y + 2, "Wand editor")

  local wand = get_active_item()
  local has_wand = is_wand(wand)
  if has_wand and wand ~= editing_wand then
    load_from_wand(wand)
  end
  editing_wand = has_wand and wand or 0

  local gx, gy = win_x + 16, win_y + 16
  local left_down, right_down = InputIsMouseButtonDown(1), InputIsMouseButtonDown(2)
  for y = 0, H - 1 do
    for x = 0, W - 1 do
      local i = y * W + x + 1
      local idx = pixels[i]
      if idx == ERASER then
        local shade = ((x + y) % 2 == 0) and 0.30 or 0.20
        GuiColorSetForNextWidget(gui, shade, shade, shade, 0.8)
      else
        local col = PALETTE[idx]
        GuiColorSetForNextWidget(gui, col[1], col[2], col[3], 1)
      end
      local clicked, right_clicked = GuiImageButton(gui, new_id(), gx + x * CELL, gy + y * CELL, "", PIXEL_SPRITE)
      local _, _, cell_hovered = GuiGetPreviousWidgetInfo(gui)
      mouse_over = mouse_over or cell_hovered
      if right_clicked or (cell_hovered and right_down) then
        pixels[i] = ERASER
      elseif clicked or (cell_hovered and left_down) then
        pixels[i] = selected_color
      end
    end
  end

  local py = gy + H * CELL + 6
  for c = 0, #PALETTE do
    local sx = gx + c * 12
    local clicked
    if c == ERASER then
      clicked = GuiImageButton(gui, new_id(), sx, py, "", ERASER_SPRITE)
      GuiTooltip(gui, "Eraser", "Right click on the grid also erases")
    else
      local col = PALETTE[c]
      GuiColorSetForNextWidget(gui, col[1], col[2], col[3], 1)
      clicked = GuiImageButton(gui, new_id(), sx, py, "", SWATCH_SPRITE)
    end
    if clicked then
      selected_color = c
    end
    if c == selected_color then
      GuiText(gui, sx + 2, py + 9, "^")
    end
  end

  GuiLayoutBeginHorizontal(gui, gx, py + 20, true, 8, 0)
  if GuiButton(gui, new_id(), 0, 0, "[Clear]") then
    clear_pixels()
    log("canvas cleared")
  end
  if GuiButton(gui, new_id(), 0, 0, "[Apply]") then
    if has_wand then
      if paint_wand(wand, pixels) then
        GamePrint("Wand painted!")
      end
    else
      GamePrint("Hold a wand to paint it")
    end
  end
  GuiLayoutEnd(gui)

  if has_wand then
    local ability = EntityGetFirstComponentIncludingDisabled(wand, "AbilityComponent")
    local name = ability and GameTextGetTranslatedOrNot(ComponentGetValue2(ability, "ui_name")) or "wand"
    GuiText(gui, gx, py + 36, "Editing: " .. name)
  else
    GuiColorSetForNextWidget(gui, 1, 0.6, 0.4, 1)
    GuiText(gui, gx, py + 36, "Hold a wand to paint it")
  end

  return mouse_over
end

function wand_editor_update()
  gui = gui or GuiCreate()
  GuiStartFrame(gui)

  local id = 1000
  local function new_id()
    id = id + 1
    return id
  end

  if GameGetFrameNum() % RESTORE_INTERVAL == 0 then
    restore_painted_wands()
  end

  local screen_w, screen_h = GuiGetScreenDimensions(gui)
  if GuiButton(gui, new_id(), 4, screen_h - 14, editor_open and "[Close wand editor]" or "[Wand editor]") then
    editor_open = not editor_open
    log("editor " .. (editor_open and "opened" or "closed"))
  end

  local mouse_over = false
  if editor_open then
    mouse_over = draw_editor(new_id, screen_w)
  end
  -- Keep clicks on the editor or material panel from firing the held item.
  local material_mouse_over = material_gui_mouse_over and material_gui_mouse_over() or false
  set_controls_enabled(not (mouse_over or material_mouse_over))
end
