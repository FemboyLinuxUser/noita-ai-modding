-- 20x12 biome map, every cell is the arena biome (registered in init.lua).
-- biome_offset_y is set to 3 in init.lua, so world (0,0) is map pixel (10,3)
-- and the map spans x = -5120..5120, y = -1536..4608.
local ARENA_BIOME_COLOR = 0xff3d1f5a
local WIDTH, HEIGHT = 20, 12

BiomeMapSetSize(WIDTH, HEIGHT)
for y = 0, HEIGHT - 1 do
  for x = 0, WIDTH - 1 do
    BiomeMapSetPixel(x, y, ARENA_BIOME_COLOR)
  end
end
print("[wand_painter] biome_map.lua: 20x12 arena map generated")
