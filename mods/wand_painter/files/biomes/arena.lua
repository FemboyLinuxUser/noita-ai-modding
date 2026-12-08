-- Spawn functions for markers in files/arena/arena.png (see generate_arena.py).
-- The arena pixel scene itself is registered in data/biome/_pixel_scenes.xml by init.lua.
dofile_once("data/scripts/lib/utilities.lua")

RegisterSpawnFunction(0xff01f0a1, "spawn_dummy")
RegisterSpawnFunction(0xff01f0a2, "spawn_lantern")
RegisterSpawnFunction(0xff01f0a3, "spawn_torch")
RegisterSpawnFunction(0xff01f0a4, "spawn_crate")
RegisterSpawnFunction(0xff01f0a5, "spawn_chest")
RegisterSpawnFunction(0xff01f0a6, "spawn_fountain")
RegisterSpawnFunction(0xff01f0a7, "spawn_sheep")
RegisterSpawnFunction(0xff01f0a8, "spawn_duck")
RegisterSpawnFunction(0xff01f0a9, "spawn_random_buildings")

local function spawn(file, x, y)
  print(("[wand_painter] arena spawn %s at %d, %d"):format(file, x, y))
  return EntityLoad(file, x, y)
end

function spawn_dummy(x, y)
  spawn("data/entities/props/dummy_target.xml", x, y)
end

function spawn_lantern(x, y)
  spawn("data/entities/props/physics_lantern.xml", x, y + 4)
end

function spawn_torch(x, y)
  spawn("data/entities/props/physics_torch_stand.xml", x, y - 8)
end

function spawn_crate(x, y)
  spawn("data/entities/props/physics_crate.xml", x, y)
end

function spawn_chest(x, y)
  spawn("data/entities/items/pickup/chest_random.xml", x, y)
end

function spawn_fountain(x, y)
  spawn("mods/wand_painter/files/entities/fountain.xml", x, y)
end

function spawn_sheep(x, y)
  spawn("data/entities/animals/sheep.xml", x, y - 4)
end

function spawn_duck(x, y)
  spawn("data/entities/animals/duck.xml", x, y - 4)
end

local BUILDING_ENTITIES = {
  "data/entities/buildings/statue.xml",
  "data/entities/buildings/altar.xml",
  "data/entities/buildings/chest_steel.xml",
  "data/entities/buildings/hpcrystal.xml",
  "data/entities/buildings/snowcrystal.xml",
  "data/entities/buildings/receptacle_water.xml",
  "data/entities/buildings/receptacle_oil.xml",
  "data/entities/buildings/racing_cart.xml",
  "data/entities/buildings/hourglass_music.xml",
}

local BUILDING_PIXEL_SCENES = {
  "data/biome_impl/coalmine/shrine01.png",
  "data/biome_impl/coalmine/shrine02.png",
}

-- The marker sits in the arena scene, but building x positions are randomized
-- over the enlarged surface. SetRandomSeed is deliberately position-dependent,
-- with the current frame mixed in as requested; Noita exposes no world-seed getter.
function spawn_random_buildings(x, y)
  local ok, err = pcall(function()
    SetRandomSeed(x + GameGetFrameNum(), y)
    local count = Random(3, 6)
    print(("[wand_painter] spawning %d random buildings around %d, %d"):format(count, x, y))

    for i = 1, count do
      local bx = x + Random(-1400, 1400)
      local by = -20
      local did_hit, _, surface_y = RaytraceSurfaces(bx, -320, bx, 420)
      if did_hit then
        by = surface_y - 8
      end
      if i == 1 and Random(1, 100) <= 45 then
        local scene = BUILDING_PIXEL_SCENES[Random(1, #BUILDING_PIXEL_SCENES)]
        local loaded = pcall(LoadPixelScene, scene, "", bx, by - 32, "", true, true)
        print(("[wand_painter] building pixel scene %s at %d, %d (ok=%s)"):format(scene, bx, by, tostring(loaded)))
      else
        local file = BUILDING_ENTITIES[Random(1, #BUILDING_ENTITIES)]
        EntityLoad(file, bx, by)
        print(("[wand_painter] building %s at %d, %d"):format(file, bx, by))
      end
    end
  end)
  if not ok then
    print("[wand_painter] random building spawn error: " .. tostring(err))
  end
end
