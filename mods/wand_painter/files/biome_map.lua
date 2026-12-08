-- 10x8 biome map, every cell is the arena biome (registered in init.lua).
-- biome_offset_y is set to 4 in init.lua, so world (0,0) is map pixel (5,4)
-- and the map spans x = -2560..2560, y = -2048..2048.
local ARENA_BIOME_COLOR = 0xff3d1f5a

BiomeMapSetSize(10, 8)
for y = 0, 7 do
  for x = 0, 9 do
    BiomeMapSetPixel(x, y, ARENA_BIOME_COLOR)
  end
end
print("[wand_painter] biome_map.lua: 10x8 arena map generated")
