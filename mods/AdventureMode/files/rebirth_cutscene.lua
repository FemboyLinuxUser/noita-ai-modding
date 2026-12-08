dofile_once("mods/AdventureMode/lib/coroutines.lua")
dofile_once("mods/AdventureMode/files/util.lua")
dofile_once("mods/AdventureMode/files/camera.lua")
dofile_once("data/scripts/lib/utilities.lua")

local function get_player_position()
  local players = EntityGetWithTag("player_unit")
  if #players > 0 then
    return EntityGetTransform(players[1])
  end
end

async(function() 
  -- set_camera_manual(true)
  set_controls_enabled(false)
  local entity_id = GetUpdatedEntityID()
  local x, y = EntityGetTransform(entity_id)
  local px, py = get_player_position()
  local players = EntityGetWithTag("player_unit")

  local interactable_component = EntityGetFirstComponentIncludingDisabled(entity_id, "InteractableComponent")
  EntitySetComponentIsEnabled( entity_id, interactable_component, false )
  
  local sprite_components = EntityGetComponent(players[1], "SpriteComponent") or {}
	for i, sprite_component in ipairs(sprite_components) do
		if ComponentGetValue2(sprite_component, "image_file") == "data/enemies_gfx/player_arm_no_item.xml" then
			ComponentSetValue2(sprite_component, "offset_x", 6)
			ComponentSetValue2(sprite_component, "offset_y", 14)
		end
	end
  wait(60)
  GamePlayAnimation(players[1],"outro_lie_down",1,"intro_sleep",1)
  wait(160)
  
  local particles = EntityLoad("mods/AdventureMode/files/rebirth_particles.xml", px, py)
  
  wait(100)
  
  local fingers = EntityGetWithTag("rebirth_finger")
  
  for i, finger in ipairs(fingers or {}) do
	EntitySetComponentsWithTagEnabled( finger, "particles", true )
  end
  
  wait(120)

	for i, sprite_component in ipairs(sprite_components) do
		if ComponentGetValue2(sprite_component, "image_file") == "data/enemies_gfx/player.xml" then
			ComponentSetValue2(sprite_component, "image_file", "data/enemies_gfx/player_purple.xml")
		end
		if ComponentGetValue2(sprite_component, "image_file") == "data/enemies_gfx/player_arm_no_item.xml" then
			ComponentSetValue2(sprite_component, "image_file", "data/enemies_gfx/player_arm_no_item_purple.xml")
			ComponentSetValue2(sprite_component, "offset_x", 6)
			ComponentSetValue2(sprite_component, "offset_y", 14)
		end
		EntityRefreshSprite( players[1], sprite_component )
	end
	
	GamePlayAnimation(players[1],"intro_sleep",1,"stand",1)

	local player_arm = EntityGetWithName("arm_r")
	if ( player_arm ~= nil ) and ( player_arm > 0 ) then
		local player_arm_sprite_component = EntityGetFirstComponent( player_arm, "SpriteComponent" )
		if ( player_arm_sprite_component ~= nil ) and ( player_arm_sprite_component > 0 ) then
			ComponentSetValue2(player_arm_sprite_component, "image_file", "data/enemies_gfx/player_arm_purple.xml")
			EntityRefreshSprite( player_arm, player_arm_sprite_component )
		end
	end
	
	local cape = EntityGetWithName("cape")
	
	edit_component( cape, "VerletPhysicsComponent", function(comp,vars) 
		vars.cloth_color = 0xFF7F5476
		vars.cloth_color_edge = 0xFF9B6F9A
	end)
  
  wait(120)
  
  for i, finger in ipairs(fingers or {}) do
	EntitySetComponentsWithTagEnabled( finger, "particles", false )
  end
  
  EntityKill(particles)
  
  GamePlaySound( "data/audio/Desktop/misc.bank", "misc/beam_from_sky_hit", x, y )
  
  wait(40)

  GamePlayAnimation(players[1],"intro_stand_up",1,"stand",1)
	
  wait(180)
	-- for i, sprite_component in ipairs(sprite_components) do
		-- if ComponentGetValue2(sprite_component, "image_file") == "data/enemies_gfx/player_purple.xml" then
			-- ComponentSetValue2(sprite_component, "alpha", 0)
		-- end
		-- if ComponentGetValue2(sprite_component, "image_file") == "data/enemies_gfx/player_arm_no_item_purple.xml" then
			-- ComponentSetValue2(sprite_component, "alpha", 0)
		-- end
	-- end
	-- local dx, dy, dr, dsx, dsy = EntityGetTransform( players[1] )
	-- local dummy = EntityLoad( "mods/AdventureMode/files/player_dummy.xml", px, py ) 
	-- EntitySetTransform( dummy, dx, dy, dr, dsx, dsy)

  -- wait(2)
	local controls_component = EntityGetFirstComponentIncludingDisabled(players[1], "ControlsComponent")
	ComponentSetValue2(controls_component, "enabled", true)
  -- wait(15)
  
	for i, sprite_component in ipairs(sprite_components) do
		if ComponentGetValue2(sprite_component, "image_file") == "data/enemies_gfx/player_purple.xml" then
			-- ComponentSetValue2(sprite_component, "alpha", 1)
			ComponentSetValue2(sprite_component, "offset_x", 6)
			ComponentSetValue2(sprite_component, "offset_y", 14)
		end
		if ComponentGetValue2(sprite_component, "image_file") == "data/enemies_gfx/player_arm_no_item_purple.xml" then
			-- ComponentSetValue2(sprite_component, "alpha", 1)
			ComponentSetValue2(sprite_component, "offset_x", 6)
			ComponentSetValue2(sprite_component, "offset_y", 14)
		end
	end
  wait(90)
  
  GlobalsSetValue("AdventureMode_aim_on_portal", "1")
  
  for i, finger in ipairs(fingers or {}) do
	EntitySetComponentsWithTagEnabled( finger, "particles", true )
  end
  
  EntityLoad("mods/AdventureMode/files/ending_portal.xml", x - 1, y - 92)
  
  wait(60)
  
  for i, finger in ipairs(fingers or {}) do
	EntitySetComponentsWithTagEnabled( finger, "particles", false )
  end
  
  EntityKill(entity_id)
end)

