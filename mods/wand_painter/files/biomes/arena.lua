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
