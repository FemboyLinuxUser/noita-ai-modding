dofile_once("data/scripts/lib/utilities.lua")
dofile_once("mods/wand_painter/files/materials.lua")
dofile_once("mods/wand_painter/files/material_gui.lua")
dofile_once("mods/wand_painter/files/wand_editor.lua")
local nxml = dofile_once("mods/wand_painter/files/nxml.lua")

local function log(msg)
  print("[wand_painter] " .. msg)
end

-- Register the arena biome color used by files/biome_map.lua.
-- biome_offset_y=3 puts world y=0 on row 3 of the 20x12 map (vanilla: 14 on a 70x48 map).
local biomes_xml = nxml.parse(ModTextFileGetContent("data/biome/_biomes_all.xml"))
biomes_xml.attr.biome_offset_y = 3
biomes_xml:add_children(nxml.parse_many([[
<Biome
  biome_filename="mods/wand_painter/files/biomes/arena.xml"
  height_index="0"
  color="ff3d1f5a">
</Biome>
]]))
ModTextFileSetContent("data/biome/_biomes_all.xml", tostring(biomes_xml))

-- Replace the vanilla world pixel scenes (mountain, lake, ...) with the arena only.
-- Arena: 480x256 scene at world (16, 128); the procedural biome fills the enlarged map around it.
ModTextFileSetContent("data/biome/_pixel_scenes.xml", [[
<PixelScenes>
  <PixelSceneFiles>
  </PixelSceneFiles>
  <mBufferedPixelScenes>
    <PixelScene DEBUG_RELOAD_ME="0" background_filename="" clean_area_before="1" colors_filename="" material_filename="mods/wand_painter/files/arena/arena.png" pos_x="16" pos_y="128" skip_biome_checks="1" skip_edge_textures="0" />
  </mBufferedPixelScenes>
</PixelScenes>
]])

ModMagicNumbersFileAdd("mods/wand_painter/files/magic_numbers.xml")

-- ModImageMakeEditable only works during mod init, so the editable wand images are created here.
wand_editor_init_images()

log("init done")

function OnPlayerSpawned(player)
  local ok, err = pcall(function()
    if GlobalsGetValue("wand_painter_initialized", "0") == "1" then
      return
    end
    GlobalsSetValue("wand_painter_initialized", "1")

    local x, y = EntityGetTransform(player)
    EntityLoad("data/entities/items/wand_level_01.xml", x - 40, y - 10)
    EntityLoad("data/entities/items/wand_level_02.xml", x + 40, y - 10)

    wp_ensure_material_inventory(player)
    local pickaxe = EntityLoad("mods/wand_painter/files/items/pickaxe.xml", x, y - 12)
    if pickaxe and pickaxe ~= 0 then
      GamePickUpInventoryItem(player, pickaxe, false)
    end
    log(("spawned paintable wands and pickaxe near player at %d, %d"):format(x, y))
  end)
  if not ok then
    log("OnPlayerSpawned error: " .. tostring(err))
  end
end

function OnWorldPreUpdate()
  local ok, err = pcall(function()
    material_gui_update()
    wand_editor_update()
  end)
  if not ok then
    log("OnWorldPreUpdate error: " .. tostring(err))
  end
end
