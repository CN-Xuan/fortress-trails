-- Export a local Adventure Mode scene and accept individual native movement actions.
local json = require('json')
local gui = require('gui')
local tile_material = require('tile-material')
local eat_drink_context = 5
local journal_pages = {
    agreements={'A_LOG_AGREEMENTS',1}, events={'A_LOG_EVENTS',0}, sites={'A_LOG_SITES',3},
    people={'A_LOG_PEOPLE',2,'histfig_entry'}, factions={'A_LOG_ENTITIES',4,'entity_entry'},
    regions={'A_LOG_SUBREGIONS',5,'subregion_entry'}, bestiary={'A_LOG_BESTIARY',6,'bestiary_entry'},
    artifacts={'A_LOG_ARTIFACTS',7,'artifact_entry'}, intrigue={'A_LOG_INTRIGUE',8,'actor_entry'},
}
local path = dfhack.getDFPath() .. '/dfhack-config/adventure-3d-'
local keys = {
    N='A_MOVE_N', S='A_MOVE_S', W='A_MOVE_W', E='A_MOVE_E',
    NW='A_MOVE_NW', NE='A_MOVE_NE', SW='A_MOVE_SW', SE='A_MOVE_SE',
    UP='A_MOVE_UP', DOWN='A_MOVE_DOWN',
}

local function context()
    if not dfhack.isMapLoaded() or not dfhack.world.isAdventureMode() then return end
    local screen = dfhack.gui.getCurViewscreen(true)
    if not df.viewscreen_dungeonmodest:is_instance(screen) then return end
    for _, focus in ipairs(dfhack.gui.getCurFocus()) do
        if focus == 'dungeonmode/Default' then
            local unit = dfhack.world.getAdventurer()
            if unit and not dfhack.units.isDead(unit) then return unit, screen end
        end
    end
end

local function publish(state)
    local file = assert(io.open(path .. 'state.json', 'w'))
    file:write(json.encode(state))
    file:close()
end

local function material_key(palette, info)
    if not info or not info.material then return end
    local key = ('%d:%d'):format(info.type,info.index)
    if palette[key] then return key end
    local material = info.material
    local color = df.global.world.raws.descriptors.colors[material.state_color.Solid]
    local family = material.flags.WOOD and 'wood' or material.flags.IS_METAL and 'metal'
        or material.flags.IS_STONE and 'stone' or 'other'
    palette[key] = {
        name=dfhack.df2utf(info:toString()), token=info:getToken(), family=family,
        color=color and {color.red,color.green,color.blue} or nil,
    }
    return key
end

local function scene(pos)
    local tiles, blocks, palette, layers = {}, {}, {}, {}
    for z = pos.z - 3, pos.z + 4 do
        for y = pos.y - 15, pos.y + 15 do
            for x = pos.x - 15, pos.x + 15 do
                local bx, by = x // 16, y // 16
                local id = ('%d,%d,%d'):format(bx, by, z)
                if blocks[id] == nil then
                    blocks[id] = dfhack.maps.getTileBlock(x, y, z) or false
                end
                local block = blocks[id]
                if block then
                    local ix, iy = x % 16, y % 16
                    local flags = block.designation[ix][iy]
                    if not flags.hidden then
                        local attrs = df.tiletype.attrs[block.tiletype[ix][iy]]
                        local shape = df.tiletype_shape[attrs.shape]
                        if shape ~= 'EMPTY' and shape ~= 'NONE' or flags.flow_size > 0 then
                            local category = df.tiletype_material[attrs.material]
                            local key
                            if category == 'CONSTRUCTION' then
                                local construction = df.construction.find(xyz2pos(x,y,z))
                                if construction then key = material_key(palette,dfhack.matinfo.decode(construction)) end
                            elseif category == 'STONE' or category == 'SOIL' then
                                local layer = ('%s:%d:%d'):format(id,flags.biome,flags.geolayer_index)
                                if layers[layer] == nil then
                                    local ok, info = pcall(tile_material.GetLayerMat,x,y,z)
                                    layers[layer] = (ok and material_key(palette,info)) or false
                                end
                                key = layers[layer] or nil
                            elseif category == 'MINERAL' or category == 'LAVA_STONE' or category == 'FEATURE' then
                                local ok, info = pcall(tile_material.GetTileMat,x,y,z)
                                if ok then key = material_key(palette,info) end
                            end
                            tiles[#tiles + 1] = {x, y, z, shape,
                                category, flags.flow_size, flags.liquid_type and 1 or 0, key or '', flags.outside,
                                (shape=='WALL' or shape=='FORTIFICATION') and df.tiletype_special[attrs.special] or ''}
                        end
                    end
                end
            end
        end
    end
    return tiles, blocks, palette
end

local function visible(pos, ox, oy, oz)
    return math.abs(pos.x-ox) <= 15 and math.abs(pos.y-oy) <= 15
        and pos.z >= oz-3 and pos.z <= oz+4 and dfhack.maps.isTileVisible(pos)
end

local senses={
    spoor={BROKEN_VEGETATION='踩断的植被', HFID_COMBINEDCASTE_BP='身体留下的痕迹',
        ITEMT_ITEMST_ORIENT='足迹', MESS='残留痕迹'},
    races={DWARF='矮人',ELF='精灵',HUMAN='人类',GOBLIN='哥布林',KOBOLD='狗头人'},
}

function senses.environment(unit)
    local pos=unit.pos
    local block=dfhack.maps.getTileBlock(pos)
    if not block then return end
    local x,y=pos.x%16,pos.y%16
    local weather=dfhack.maps.getCurrentWeather(pos)
    local temperature=block.temperature_1[x][y]
    local adv=df.global.adventure
    local odor
    if adv.odor_death then
        odor='尸腐气味'
    elseif adv.odor_race>=0 then
        local race=df.creature_raw.find(adv.odor_race)
        if race then odor=senses.races[race.creature_id] or dfhack.df2utf(race.name[0]) end
    end
    local day_ticks=1200
    local rx,ry=dfhack.maps.getTileBiomeRgn(pos)
    local biome=rx and ry and rx>=0 and ry>=0 and dfhack.maps.getRegionBiome(rx,ry)
    local clouds=biome and biome.clouds
    return {
        year=dfhack.world.ReadCurrentYear(),month=dfhack.world.ReadCurrentMonth()+1,day=dfhack.world.ReadCurrentDay(),
        weather=weather and df.weather_type[weather] or nil,outside=block.designation[x][y].outside,
        minute_of_day=(df.global.cur_year_tick % day_ticks) * 1440 // day_ticks,
        clouds=clouds and {cumulus=clouds.cumulus,cirrus=clouds.cirrus,stratus=clouds.stratus} or nil,
        celsius=temperature<=60000 and (temperature-10000)*5/9 or nil,odor=odor,
    }
end

function senses.tracks(pos)
    local a=df.global.adventure
    local m=df.global.world.map
    local count=#a.tracks_x
    local rows,seen={},{}
    -- Start with the game's visible-track window, then require live spoor in the local map.
    for n=1,math.min(a.tracks_visible,count,40) do
        local i=(a.tracks_next_idx-n)%count
        local x,y,z=a.tracks_x[i]-m.region_x*48,a.tracks_y[i]-m.region_y*48,a.tracks_z[i]-m.region_z
        local key=x..':'..y..':'..z
        if not seen[key] and z==pos.z and math.abs(x-pos.x)<=15 and math.abs(y-pos.y)<=15
            and dfhack.maps.isTileVisible(x,y,z) then
            local block=dfhack.maps.getTileBlock(x,y,z)
            if block then
                for _,event in ipairs(block.block_events) do
                    if df.block_square_event_spoorst:is_instance(event) then
                        local lx,ly=x%16,y%16
                        local info=event.info
                        local flags=info.flags[lx][ly]
                        if flags.present then
                            local kind=df.spoor_type[info.type[lx][ly]]
                            rows[#rows+1]={pos={x,y,z},kind=kind,label=senses.spoor[kind] or '痕迹',
                                direction=flags.has_direction and df.spoor_flag_dir[flags.direction] or nil,
                                own=flags.yours,latest=n==1}
                            seen[key]=true
                            break
                        end
                    end
                end
            end
        end
    end
    return rows
end

function senses.sounds(pos)
    local sound=df.global.adventure.sound_indicator
    local count=#sound.indicators
    local rows,seen={},{}
    -- The game supplies the perceived location, which can differ from the source.
    for age=1,count do
        local cue=sound.indicators[(sound.place_sound_num-age)%count]
        if cue.type>=0 and cue.flags.adv_heard and cue.flags.adv_visible then
            local p=cue.disp_pos
            if p.z==pos.z and math.abs(p.x-pos.x)<=15 and math.abs(p.y-pos.y)<=15 then
                local key=p.x..':'..p.y
                if not seen[key] then
                    rows[#rows+1]={pos={p.x,p.y,p.z},kind=df.sound_indicator_type[cue.type],recent=age<=count/3}
                    seen[key]=true
                end
            end
        end
    end
    return rows
end

function senses.fire_flows(pos,blocks)
    local rows={}
    for _,block in pairs(blocks) do
        if block and block.map_pos.z==pos.z then
            for _,flow in ipairs(block.flows) do
                local kind=df.flow_type[flow.type]
                if (kind=='Fire' or kind=='Dragonfire' or kind=='Smoke') and not flow.flags.DEAD and flow.density>0
                    and flow.pos.z==pos.z and visible(flow.pos,pos.x,pos.y,pos.z) then
                    local p=flow.pos
                    rows[#rows+1]={p.x,p.y,p.z,kind,flow.density}
                end
            end
        end
    end
    return rows
end

function senses.arrow_sample(projectile,a,b,kind)
    local sample={projectile.id,a.x,a.y,a.z,b.x,b.y,kind}
    if kind~='ammo' or projectile.bow_id<0 or projectile.flags.struck then return sample end
    local start,finish=projectile.origin_pos,projectile.target_pos
    local dx,dy=finish.x-start.x,finish.y-start.y
    local span=dx*dx+dy*dy
    if span==0 then return sample end
    local function project(pos)
        local along=((pos.x-start.x)*dx+(pos.y-start.y)*dy)/span
        return start.x+along*dx,start.y+along*dy
    end
    sample[2],sample[3]=project(a)
    sample[5],sample[6]=project(b)
    local length=math.sqrt(span)
    sample[8],sample[9]=dx/length,dy/length
    return sample
end

function senses.projectiles()
    local rows={}
    local player=dfhack.isMapLoaded() and dfhack.world.getAdventurer()
    if not player then return rows end
    local link=df.global.world.projectiles.all.next
    local p=player.pos
    while link and #rows<48 do
        local projectile=link.item
        if projectile and not projectile.flags.to_be_deleted then
            local a,b=projectile.cur_pos,projectile.prev_pos
            if a.z==p.z and visible(a,p.x,p.y,p.z) then
                local prior=b.z==a.z and visible(b,p.x,p.y,p.z) and b or a
                local ammo=df.proj_itemst:is_instance(projectile) and projectile.item
                    and projectile.item:getType()==df.item_type.AMMO
                local kind=ammo and 'ammo' or df.proj_magicst:is_instance(projectile) and 'magic'
                    or df.proj_unitst:is_instance(projectile) and 'unit' or 'thrown'
                rows[#rows+1]=senses.arrow_sample(projectile,a,prior,kind)
            end
        end
        link=link.next
    end
    return rows
end

local function ground(item)
    return item and item.flags.on_ground and not item.flags.hidden and not item.flags.removed
end

local function creature(other, player)
    return other and other.id ~= player.id and not dfhack.units.isDead(other)
        and dfhack.units.isVisible(other) and not dfhack.units.isHidden(other)
end

local function item_visual(item, palette)
    local kind = df.item_type[item:getType()]
    local subtype = item:getSubtype()
    local def = subtype >= 0 and dfhack.items.getSubtypeDef(item:getType(),subtype)
    local style=def and def.id or nil
    if kind=='QUIVER' then
        for _,child in ipairs(dfhack.items.getContainedItems(item)) do
            if child:getType()==df.item_type.AMMO and not child.flags.hidden and not child.flags.removed then
                style='Filled'
                break
            end
        end
    end
    return {kind=kind, material=material_key(palette,dfhack.matinfo.decode(item)),
        subtype=style, quantity=item:getStackSize()}
end

local model_parts = {
    HD='头部', NK='颈部', UB='上身', LB='下身',
    LUA='左上臂', RUA='右上臂', LLA='左前臂', RLA='右前臂', LH='左手', RH='右手',
    LUL='左大腿', RUL='右大腿', LLL='左小腿', RLL='右小腿', LF='左脚', RF='右脚',
}

local function visible_body_part(unit,id)
    local part = unit.body.body_plan.body_parts[id]
    local status = unit.body.components.body_part_status[id]
    if part and status and not status.missing and not part.flags.INTERNAL and not part.flags.EMBEDDED then
        return part
    end
end

local function aim_parts(unit,model)
    local parts,missing = {},{}
    for id,part in ipairs(unit.body.body_plan.body_parts) do
        local token = part.token
        if model == 'animal' then
            if part.category == 'HEAD' then token = 'HD'
            elseif part.category == 'BODY' or part.category == 'BODY_UPPER' then token = 'UB'
            else token = nil end
        end
        if model_parts[token] and not parts[token] then
            if visible_body_part(unit,id) then
                parts[token] = {id=id,label=model == 'animal' and token == 'UB' and '躯干' or model_parts[token]}
                missing[token] = nil
            elseif unit.body.components.body_part_status[id] and unit.body.components.body_part_status[id].missing then
                missing[token] = true
            end
        end
    end
    return parts,missing
end

local function holding_hand(unit,entry)
    local part = unit and unit.body.body_plan.body_parts[entry.body_part_id]
    if part and part.flags.GRASP then
        if part.flags.LEFT then return 'left' end
        if part.flags.RIGHT then return 'right' end
    end
    return 'other'
end

local motion_kinds={Attack='attack',Block='block',Parry='parry',Dodge='dodge',Jump='jump'}

local function unit_motion(unit)
    for _,action in ipairs(unit.actions) do
        local kind=motion_kinds[df.unit_action_type[action.type]]
        if kind then
            local motion={id=action.id,kind=kind}
            if kind=='attack' then
                motion.armed=df.item.find(action.data.attack.attack_item_id)~=nil
                local target=df.unit.find(action.data.attack.target_unit_id)
                local p=unit.pos
                if target and target.pos.z==p.z and visible(target.pos,p.x,p.y,p.z) then
                    motion.direction={target.pos.x-p.x,target.pos.y-p.y}
                end
            end
            return motion
        end
    end
end

local function unit_visual(unit, palette, include_held)
    local raw = df.global.world.raws.creatures.all[unit.race]
    local caste = raw and raw.caste[unit.caste]
    local model = caste and not caste.flags.CAN_SPEAK and 'animal' or 'person'
    local gear,held,gloves = {},{},{}
    for _, entry in ipairs(unit.inventory) do
        local carried=entry.mode == df.inv_item_role_type.Weapon or
            (include_held and entry.mode == df.inv_item_role_type.Hauled)
        if entry.item and (entry.mode == df.inv_item_role_type.Worn or carried) then
            local visual = item_visual(entry.item,palette)
            if carried then
                visual.hand=holding_hand(unit,entry)
                if include_held and visual.hand~='other' then
                    visual.id=entry.item.id
                    held[#held+1]=visual
                end
            elseif include_held and visual.kind=='GLOVES' then
                local hand=holding_hand(unit,entry)
                if hand~='other' then gloves[hand]=visual end
            end
            if visual.kind and not gear[visual.kind] then gear[visual.kind] = visual end
        end
    end
    local parts,missing = aim_parts(unit,model)
    return model, {species=raw and raw.creature_id or nil, winged=caste and caste.flags.FLIER or false, gear=gear,
        parts=parts,missing=next(missing) and missing or nil,held=include_held and held or nil,
        gloves=include_held and gloves or nil,motion=unit_motion(unit)}
end

local function has_value(vector,value)
    for _,entry in ipairs(vector) do if entry == value then return true end end
    return false
end

local function conflict_enemies(player)
    local enemies={}
    for _,id in ipairs(player.activities) do
        local activity=df.activity_entry.find(id)
        if activity and activity.type == df.activity_entry_type.Conflict then
            for _,event in ipairs(activity.events) do
                if df.activity_event_conflictst:is_instance(event) then
                    for _,side in ipairs(event.sides) do
                        if has_value(side.unit_ids,player.id) then
                            for _,relation in ipairs(side.enemies) do
                                if relation.conflict_level >= df.conflict_level.Brawl then
                                    for _,opponent in ipairs(event.sides) do
                                        if opponent.id == relation.id then
                                            for _,unit_id in ipairs(opponent.unit_ids) do enemies[unit_id]=true end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return enemies
end

local reaction=df.unit_reaction_type
local hostile_reactions = {
    [reaction.ENEMY_FIGHTER]=true,[reaction.HATED_GROUP]=true,[reaction.LIVING_MUST_BE_KILLED]=true,
    [reaction.EVIL_DEAD]=true,[reaction.ARENA_TARGET]=true,
}

local function hostile_to(other,player,enemies)
    if other.flags1.caged or other.flags2.sparring then return false end
    if enemies[other.id] then return true end
    for _,action in ipairs(other.actions) do
        if action.type == df.unit_action_type.Attack and action.data.attack.target_unit_id == player.id then return true end
    end
    local cache=df.global.world.enemy_status_cache
    local a,b=other.enemy.enemy_status_slot,player.enemy.enemy_status_slot
    if a>=0 and a<#cache.slot_used and b>=0 and b<#cache.slot_used and cache.slot_used[a] and cache.slot_used[b] then
        return hostile_reactions[cache.rel_map[a][b].ur] or hostile_reactions[cache.rel_map[b][a].ur] or false
    end
    return false
end

local furniture = {
    Door='DOOR', Table='TABLE', Chair='CHAIR', Bed='BED', Cabinet='CABINET',
    Slab='SLAB', Statue='STATUE', Coffin='COFFIN', Box='BOX',
    Cage='CAGE', Armorstand='ARMORSTAND', Weaponrack='WEAPONRACK', Hatch='HATCH_COVER',
    GrateWall='GRATE', GrateFloor='GRATE', Floodgate='FLOODGATE',
    Well='WELL', Workshop='WORKSHOP', Furnace='FURNACE', Support='SUPPORT',
    ArcheryTarget='ARCHERY_TARGET', WindowGlass='WINDOW', WindowGem='WINDOW',
    BarsVertical='BARS', BarsFloor='GRATE',
}
local function fixture_model(building)
    local kind=df.building_type[building:getType()]
    if kind=='Trap' and building:getSubtype()==df.trap_type.Lever then return 'LEVER' end
    return furniture[kind]
end
local display_surfaces = {TABLE=true, WEAPONRACK=true, ARMORSTAND=true}
local storage_fixtures = {CABINET=true, BOX=true, WEAPONRACK=true, ARMORSTAND=true}
local storage_items = {BOX=true, BAG=true, BIN=true, BARREL=true, BACKPACK=true}
local function storage_component(building,model)
    if not storage_fixtures[model] then return end
    for _,entry in ipairs(building.contained_items) do
        if entry.use_mode==df.building_item_role_type.PERM and entry.item and dfhack.items.getCapacity(entry.item)>0 then
            return entry.item
        end
    end
end
local function loose_storage(item,kind)
    return storage_items[kind] and dfhack.items.getCapacity(item)>0
end
local furniture_names = {DOOR='门', TABLE='桌子', CHAIR='椅子', BED='床', CABINET='柜子', SLAB='石碑',
    STATUE='雕像', COFFIN='棺材', BOX='箱子', CAGE='笼子', ARMORSTAND='盔甲架', WEAPONRACK='武器架',
    HATCH_COVER='舱门', GRATE='格栅', FLOODGATE='闸门', WELL='水井', WORKSHOP='工坊', FURNACE='炉窑',
    SUPPORT='支撑柱', ARCHERY_TARGET='箭靶', WINDOW='窗户', BARS='栏杆', LEVER='拉杆'}
local fixture_names = {WELL=true, WORKSHOP=true, FURNACE=true, SUPPORT=true, ARCHERY_TARGET=true, BARS=true, LEVER=true}
local function furniture_name(building,model)
    if fixture_names[model] then return furniture_names[model] end
    for _,entry in ipairs(building.contained_items) do
        if entry.use_mode==2 and entry.item then return dfhack.items.getReadableDescription(entry.item) end
    end
    return furniture_names[model] or model
end

local function fixture_style(building,model)
    if model=='SLAB' then
        for _,entry in ipairs(building.contained_items) do
            local item=entry.item
            if item and df.item_slabst:is_instance(item) then
                return df.slab_engraving_type[item.engraving_type]
            end
        end
    elseif model=='WORKSHOP' then
        return df.workshop_type[building:getSubtype()]
    elseif model=='FURNACE' then
        return df.furnace_type[building:getSubtype()]
    end
end

local item_sheet={}

function item_sheet.terms()
    if item_sheet.locale then return item_sheet.locale end
    local data={material={},slab={},noun={}}
    item_sheet.locale=data
    local root=dfhack.getDFPath()..'/'
    local hook=io.open(root..'dfhooks_dfcn.ini','r')
    if not hook then return data end
    local line=hook:read('*l')
    hook:close()
    local folder=line and line:gsub('\\','/'):match('^%s*(.-)/[^/]+%s*$')
    if not folder then return data end
    if not folder:match('^%a:') and not folder:match('^/') then folder=root..folder end
    local rules=folder..'/data/runtime/rulesets/zh-Hans/'
    for key,relative in pairs({material='materials/state.toml',slab='items/slab.toml',noun='positions/language_nouns.toml'}) do
        local source=io.open(rules..relative,'r')
        if source then
            for row in source:lines() do
                local from,to=row:match('^%s*"([^"{}]+)"%s*=%s*"([^"{}]+)"%s*$')
                if from then data[key][from:lower()]=to end
            end
            source:close()
        end
    end
    return data
end

function item_sheet.inscription(text,terms)
    local function phrase(part)
        local noun,of=part:lower():match('^the (.+) of (.+)$')
        if noun and terms.noun[noun] and terms.noun[of] then
            return terms.noun[of]..'之'..terms.noun[noun]
        end
        return terms.material[part:lower()] or part
    end
    local name,goods=text:match('^(.-)%s+/%s+(.+)$')
    return name and (phrase(name)..' / '..phrase(goods)) or phrase(text)
end

function item_sheet.read(item)
    local terms=item_sheet.terms()
    local material=dfhack.matinfo.decode(item)
    local raw_material=material and dfhack.df2utf(material:toString())
    local translated=raw_material and terms.material[raw_material:lower()]
    local title=dfhack.df2utf(dfhack.items.getReadableDescription(item))
    local info={title=title,material=translated or raw_material,quantity=item:getStackSize(),
        kind=df.item_type[item:getType()]}
    if item.flags.weight_computed then
        local mass=item.weight
        local value=mass.fraction==0 and tostring(mass.whole) or
            ('%d.%06d'):format(mass.whole,mass.fraction):gsub('0+$','')
        info.weight=value..' Γ'
    end
    if df.item_slabst:is_instance(item) then
        if translated and title:sub(1,#raw_material+1)==raw_material..' ' then
            local descriptor=terms.slab[title:sub(#raw_material+2):lower()]
            if descriptor then info.title=translated..descriptor end
        end
        if item.description~='' then
            info.inscription=item_sheet.inscription(dfhack.df2utf(item.description),terms)
        end
    end
    local holder=dfhack.items.getHolderBuilding(item)
    local container=dfhack.items.getContainer(item)
    if container then
        info.location='位于'..dfhack.df2utf(dfhack.items.getReadableDescription(container))..'内'
    elseif holder then
        local model=fixture_model(holder)
        if model=='SLAB' then
            local base=dfhack.matinfo.decode(holder.mat_type,holder.mat_index)
            local name=base and dfhack.df2utf(base:toString())
            info.location='位于'..(name and (terms.material[name:lower()] or name..' ') or '')..'石板内'
        elseif model then
            info.location='位于'..dfhack.df2utf(furniture_name(holder,model))..'内'
        end
    elseif item.flags.on_ground then
        info.location='地面'
    end
    local rows={}
    for _,child in ipairs(dfhack.items.getContainedItems(item)) do
        if not child.flags.hidden and not child.flags.removed then
            rows[#rows+1]={label=dfhack.df2utf(dfhack.items.getReadableDescription(child)),instruction=true}
        end
    end
    return info,rows
end
local function door_turn(x,y,z)
    local function wall(a,b)
        local tile = dfhack.maps.getTileType(a,b,z)
        return tile and df.tiletype_shape.attrs[df.tiletype.attrs[tile].shape].basic_shape == df.tiletype_shape_basic.Wall and 1 or 0
    end
    return wall(x,y-1)+wall(x,y+1) > wall(x-1,y)+wall(x+1,y) and 1 or 0
end

local function render_entities(player, blocks, palette)
    local ox, oy, oz = player.pos.x, player.pos.y, player.pos.z
    local entities, seen = {}, {}
    local enemies=conflict_enemies(player)
    local function add(kind, entity, x, y, z, label, model, details)
        entities[#entities+1] = {kind, entity.id, x, y, z, dfhack.df2utf(label), model, details}
    end
    for _, other in ipairs(df.global.world.units.active) do
        local pos = other.pos
        if visible(pos, ox, oy, oz) and creature(other, player) then
            local model, details = unit_visual(other,palette)
            if hostile_to(other,player,enemies) then details.hostile=true end
            add('unit', other, pos.x, pos.y, pos.z, dfhack.units.getReadableName(other), model, details)
        end
    end
    for _, block in pairs(blocks) do
        if block then
            for _, id in ipairs(block.items) do
                local item = df.item.find(id)
                if not seen[id] and ground(item) and visible(item.pos, ox, oy, oz) then
                    local pos = item.pos
                    seen[id] = true
                    local details = item_visual(item,palette)
                    if loose_storage(item,details.kind) then details.storage=true end
                    add('item', item, pos.x, pos.y, pos.z, dfhack.items.getReadableDescription(item),
                        details.kind,details)
                end
            end
        end
    end
    for _, building in ipairs(df.global.world.buildings.all) do
        local x,y,z = building.centerx,building.centery,building.z
        if math.abs(x-ox)<=15 and math.abs(y-oy)<=15 and z>=oz-3 and z<=oz+4 then
            local model = fixture_model(building)
            if model and visible(xyz2pos(x,y,z),ox,oy,oz) and building:getBuildStage()==building:getMaxBuildStage() then
                local details = {kind=model,material=material_key(palette,dfhack.matinfo.decode(building.mat_type,building.mat_index)),
                    subtype=fixture_style(building,model)}
                if model=='WORKSHOP' or model=='FURNACE' then
                    details.footprint={}
                    for fy=math.max(building.y1,oy-15),math.min(building.y2,oy+15) do
                        for fx=math.max(building.x1,ox-15),math.min(building.x2,ox+15) do
                            if visible(xyz2pos(fx,fy,z),ox,oy,oz) and dfhack.buildings.containsTile(building,fx,fy) then
                                details.footprint[#details.footprint+1]={fx,fy}
                            end
                        end
                    end
                end
                if storage_component(building,model) then details.storage=true end
                if model=='DOOR' then
                    details.closed = building.door_flags.closed
                    details.turn = door_turn(x,y,z)
                end
                add('fixture',building,x,y,z,furniture_name(building,model),model,details)
                if display_surfaces[model] then
                    for _, entry in ipairs(building.contained_items) do
                        local item = entry.item
                        if entry.use_mode==0 and item and not seen[item.id] and not item.flags.hidden and not item.flags.removed then
                            local stock = item_visual(item,palette)
                            stock.surface = model
                            add('display',item,x,y,z,dfhack.items.getReadableDescription(item),stock.kind,stock)
                            seen[item.id] = true
                        end
                    end
                end
            end
        end
    end
    table.sort(entities, function(a, b) return a[1] < b[1] or (a[1] == b[1] and a[2] < b[2]) end)
    return entities
end

local function open_reach(x, y, z)
    if not dfhack.maps.isTileVisible(x,y,z) then return false end
    local tile = dfhack.maps.getTileType(x,y,z)
    if not tile or not df.tiletype_shape.attrs[df.tiletype.attrs[tile].shape].passable_high then
        return false
    end
    local building = dfhack.buildings.findAtTile(xyz2pos(x,y,z))
    return not (building and df.building_doorst:is_instance(building) and building.door_flags.closed)
end

local world_object
local function native_tile_menu(screen,pos)
    if df.global.window_z~=pos.z then return false end
    local gps=df.global.gps
    local edge=gps.viewport_zoom_factor//4
    if edge<1 or gps.tile_pixel_x<1 or gps.tile_pixel_y<1 then return false end
    local px=(pos.x-df.global.window_x)*edge+edge//2
    local py=(pos.y-df.global.window_y)*edge+edge//2
    if px<0 or py<0 or px>=gps.screen_pixel_x or py>=gps.screen_pixel_y then return false end
    local x,y,old_px,old_py=gps.mouse_x,gps.mouse_y,gps.precise_mouse_x,gps.precise_mouse_y
    gps.mouse_x,gps.mouse_y=px//gps.tile_pixel_x,py//gps.tile_pixel_y
    gps.precise_mouse_x,gps.precise_mouse_y=px,py
    local mouse=dfhack.gui.getMousePos()
    local valid=mouse and mouse.x==pos.x and mouse.y==pos.y and mouse.z==pos.z
    local ok=true
    if valid then ok=pcall(gui.simulateInput,screen,'_MOUSE_R','_MOUSE_R_DOWN') end
    gps.mouse_x,gps.mouse_y,gps.precise_mouse_x,gps.precise_mouse_y=x,y,old_px,old_py
    local options=df.global.game.main_interface.adventure.option_list
    local actual=options.context_pos
    if options.open and (not valid or not ok or actual.x~=pos.x or actual.y~=pos.y) then
        gui.simulateInput(screen,'LEAVESCREEN')
        return false
    end
    return valid and ok and options.open,actual.z
end

local function object_access(player,task)
    local p,t=player.pos,task.pos
    local dx,dy=math.abs(p.x-t.x),math.abs(p.y-t.y)
    if p.z~=t.z or dx>1 or dy>1 or not dfhack.maps.isTileVisible(t) then return false end
    if dx==1 and dy==1 and not open_reach(p.x,t.y,p.z) and not open_reach(t.x,p.y,p.z) then return false end
    return true
end

local function same_tile(a,b)
    return a.x==b.x and a.y==b.y and a.z==b.z
end

local function resolve_object(action,id)
    if not id then return end
    local building,item,model
    if action=='FIXTURE' then
        building=df.building.find(id)
    else
        item=df.item.find(id)
        if not item or item.flags.hidden or item.flags.removed then return end
        if action=='DISPLAY' then building=dfhack.items.getHolderBuilding(item)
            if not building then return end
        elseif not ground(item) then return end
    end
    if building then
        model=fixture_model(building)
        if not model or building:getBuildStage()~=building:getMaxBuildStage() then return end
        if action=='DISPLAY' then
            if not display_surfaces[model] then return end
            local present=false
            for _,entry in ipairs(building.contained_items) do
                if entry.use_mode==0 and entry.item==item then present=true; break end
            end
            if not present then return end
        end
    elseif not item then return end
    local pos=building and xyz2pos(building.centerx,building.centery,building.z) or item.pos
    local label=item and dfhack.items.getReadableDescription(item) or furniture_name(building,model)
    return {action=action,id=id,model=item and df.item_type[item:getType()] or model,
        building=building and building.id,item=item and item.id,pos=xyz2pos(pos.x,pos.y,pos.z),label=dfhack.df2utf(label)}
end

local function open_world_object(player,screen,action,id)
    local task=resolve_object(action,id)
    if not task then return 'target_gone' end
    if not object_access(player,task) then return 'approach_object' end
    local building=task.building and df.building.find(task.building)
    local item=task.item and df.item.find(task.item)
    if action=='FIXTURE' and task.model=='BED' then
        task.bed=true
    elseif (action=='FIXTURE' and building and storage_component(building,task.model)) or
        (action=='OBJECT' and item and loose_storage(item,task.model)) then
        task.storage=true
    else
        task.native,task.native_z=native_tile_menu(screen,task.pos)
    end
    world_object=task
    return 'menu_action'
end

local function open_object_detail(player,action,id)
    local task=resolve_object(action,id)
    local p=player.pos
    if not task or task.pos.z~=p.z or not visible(task.pos,p.x,p.y,p.z) then return 'target_gone' end
    task.detail='details'
    task.direct_detail=true
    world_object=task
    return 'menu_action'
end

local pickup_choice
local function native_pickup_choice(slot, id)
    local options = df.global.game.main_interface.adventure.option_list
    if not options.open or options.doing_pickup_amount or slot >= #options.option then return end
    local option = options.option[slot]
    if df.adventure_environment_pick_up_ground_itemst:is_instance(option)
        and option.item and option.item.id == id then return option.item end
end

local function adjacent_pickup(screen, player, item)
    local p,t = player.pos,item.pos
    if not open_reach(t.x,t.y,t.z) or
        (p.x ~= t.x and p.y ~= t.y and
            not open_reach(p.x,t.y,p.z) and not open_reach(t.x,p.y,p.z)) then
        return 'pickup_blocked'
    end

    gui.simulateInput(screen,'A_GROUND')
    local options = df.global.game.main_interface.adventure.option_list
    if not options.open then return 'interaction_unavailable' end
    for slot=0,math.min(#options.option-1,19) do
        if native_pickup_choice(slot,item.id) then
            pickup_choice = {id=item.id,slot=slot}
            return 'interaction'
        end
    end
    -- Use the same native option as the ordinary pickup menu. The game owns the entry
    -- after insertion and handles selecting it, stack size, and inventory storage.
    local option = df.adventure_environment_pick_up_ground_itemst:new()
    option.option_list_context = options.context
    option.target_pos:assign(t)
    option.player_pos:assign(p)
    option.item = item
    options.option:insert(0,option)
    pickup_choice = {id=item.id,slot=0}
    return 'interaction'
end

local talk_target
local function interact(player, screen, action, target_id)
    if not target_id then return 'unavailable' end
    local is_item = action == 'PICKUP'
    local entity = is_item and df.item.find(target_id) or (not is_item and df.unit.find(target_id))
    if not entity or not (is_item and ground(entity) or not is_item and creature(entity, player)) then
        return 'target_gone'
    end
    local p, t = player.pos, entity.pos
    local dx, dy = math.abs(t.x-p.x), math.abs(t.y-p.y)
    if t.z ~= p.z or dx > 1 or dy > 1 then
        return is_item and 'approach_item' or 'approach_unit'
    end
    if not dfhack.maps.isTileVisible(t) then return 'target_gone' end
    if is_item and (dx > 0 or dy > 0) then return adjacent_pickup(screen,player,entity) end
    gui.simulateInput(screen, is_item and 'A_GROUND' or 'A_TALK')
    if not is_item and open_reach(t.x,t.y,t.z) then
        local c=df.global.game.main_interface.adventure.conversation
        local race=df.global.world.raws.creatures.all[entity.race]
        local caste=race and race.caste[entity.caste]
        if c.open and c.selecting_conversation and caste and caste.flags.CAN_SPEAK then
            talk_target={id=entity.id,player=player.id,ticks=0}
        end
    end
    if not context() then return 'interaction' end
    if is_item and not ground(df.item.find(target_id)) then return 'picked_up' end
    return 'interaction_unavailable'
end

local function advance_talk(screen,kind)
    local c=df.global.game.main_interface.adventure.conversation
    local task=talk_target
    if kind~='conversation' then return 'interaction_unavailable' end
    if not c.selecting_conversation then return 'interaction' end
    task.ticks=task.ticks+1
    if task.ticks>8 then return 'interaction' end
    local player=dfhack.world.getAdventurer()
    local other=df.unit.find(task.id)
    if not player or player.id~=task.player or not creature(other,player) then return 'target_gone' end
    local p,t=player.pos,other.pos
    if p.z~=t.z or math.abs(p.x-t.x)>1 or math.abs(p.y-t.y)>1 or not open_reach(t.x,t.y,t.z) then
        return 'approach_unit'
    end
    if not task.option then
        local option=df.adventure_option_talk_new_conversationst:new()
        option.unit_id=other.id
        option.hfid=other.hist_figure_id
        c.select_option:insert(0,option)
        c.select_scroll_position=0
        task.option=option
        return
    end
    if #c.select_option>0 and c.select_option[0]==task.option and c.select_scroll_position==0 then
        gui.simulateInput(screen,'OPTION1')
    end
end

local tiles, blocks, terrain_palette, last_x, last_y, last_z, refresh
local menu, menu_signature, menu_revision, menu_ticks = nil, nil, 0, 0
local combat_target, combat_part, combat_report_start, combat_report_until
local trade_report_start, trade_report_until, trade_partner
local travel = {}
local actions = {
    throw_inventory_context=10,
    keys={movement='A_MOVEMENT', craft='A_ACTION', ability='A_ABILITY', perform='A_PERFORM',
        companions='A_COMPANIONS', rest='A_SLEEP', reports='A_ANNOUNCEMENTS',
        hold='A_HOLD', sneak='A_SNEAK', search='A_SEARCH', wait='A_SHORT_WAIT', draw='A_INV_DRAW_WEAPON',
        jump='A_JUMP', toss='A_THROW', item='A_INTERACT', stance='A_STANCE',game_menu='OPTIONS'},
    openers={movement=true,craft=true,ability=true,perform=true,companions=true,rest=true,
        reports=true,jump=true,toss=true,item=true,game_menu=true},
    panels={{'create','制作与加工'},{'abilities','能力'},{'perform','表演与创作'},
        {'movement_options','移动方式'},{'companions','同伴'},{'announcements','冒险消息'},
        {'combat_pref','战术设置'},{'jump','跳跃'},{'aim_projectile','投掷或瞄准'}},
}

function actions.panel(ad)
    for _,def in ipairs(actions.panels) do
        if ad[def[1]].open then return def[1],def[2] end
    end
end

function actions.target(ad)
    if ad.jump.open then return 'jump',ad.jump,'跳跃' end
    if ad.aim_projectile.open and not ad.aim_projectile.shooting and ad.aim_projectile.thrown_it then
        return 'throw',ad.aim_projectile,'投掷',ad.aim_projectile.thrown_it
    end
    if ad.abilities.open and ad.abilities.targeting and not ad.abilities.have_target_list then
        return 'ability',ad.abilities,'能力选点'
    end
end

function actions.open_tile_context(player,screen,args)
    local x,y,z=args:match('^(%d+) (%d+) (%d+)$')
    if not x then return 'tile_context_unavailable' end
    local p=player.pos
    local tile=xyz2pos(tonumber(x),tonumber(y),tonumber(z))
    if tile.z~=p.z or not visible(tile,p.x,p.y,p.z) then return 'target_gone' end
    local opened,altitude=native_tile_menu(screen,tile)
    if not opened then return 'tile_context_unavailable' end
    local options=df.global.game.main_interface.adventure.option_list
    actions.tile_context={pos=xyz2pos(tile.x,tile.y,altitude),context=options.context,player=player.id}
    return 'menu_action'
end

local function menu_context()
    if not dfhack.world.isAdventureMode() then return end
    local screen = dfhack.gui.getCurViewscreen(true)
    if df.viewscreen_adventure_logst:is_instance(screen) then return screen,'journal' end
    if not df.viewscreen_dungeonmodest:is_instance(screen) then return end
    if #df.global.world.status.popups > 0 then return screen, 'popup' end
    local main = df.global.game.main_interface
    if main.options.open then return screen,'game_menu' end
    local interface = main.adventure
    if interface.barter.open then return screen, 'barter' end
    if interface.attack.open then return screen, 'combat' end
    local announcements = df.global.world.status.temp_flag
    if (interface.announcements.open or (announcements.adv_showing_announcements and announcements.adv_have_more))
        and combat_report_until and os.time() <= combat_report_until then
        return screen, 'combat_report'
    end
    if df.global.adventure.menu==df.ui_advmode_menu.Travel then
        if interface.conversation.open then return screen,'conversation' end
        if interface.option_list.open then return screen,'options' end
        return screen,'travel'
    end
    if not dfhack.isMapLoaded() then return end
    if pickup_choice then
        if native_pickup_choice(pickup_choice.slot,pickup_choice.id) then return screen, 'adjacent_pickup' end
        pickup_choice = nil
    end
    if world_object then
        local object=world_object
        if object.bed and (interface.sleep.open or dfhack.gui.matchFocusString('dungeonmode/Default')) then
            return screen,'object_rest'
        end
        if object.sheet and main.view_sheets.open then return screen,'object_detail' end
        local p=interface.option_list.context_pos
        local same=p.x==object.pos.x and p.y==object.pos.y and p.z==object.native_z
        if (object.native and interface.option_list.open and same) or
            (not object.native and not object.sheet and dfhack.gui.matchFocusString('dungeonmode/Default')) then
            if object.storage then return screen,'storage' end
            return screen, object.detail and 'object_detail' or 'world_object'
        end
        world_object=nil
    end
    if main.view_sheets.open and dfhack.gui.matchFocusString('dungeonmode/ViewSheets/ITEM') then
        return screen, 'inventory_detail'
    end
    if main.view_sheets.open and dfhack.gui.matchFocusString('dungeonmode/ViewSheets/UNIT') then
        return screen, 'unit_detail'
    end
    if interface.assume_identity.open then return screen, 'identity' end
    if interface.conversation.open then return screen, 'conversation' end
    if actions.tile_context then
        local options=interface.option_list
        local task=actions.tile_context
        if options.open and not options.doing_pickup_amount and options.context==task.context
            and same_tile(options.context_pos,task.pos) then
            return screen,'tile_options'
        end
        actions.tile_context=nil
    end
    if interface.option_list.open then
        return screen, actions.target(interface)=='throw' and 'throw_options' or 'options'
    end
    if actions.target(interface) then return screen,'world_target' end
    if interface.inventory.open then
        if interface.inventory.context==eat_drink_context then return screen,'survival' end
        return screen, 'inventory'
    end
    if interface.sleep.open then return screen,'field_rest' end
    if actions.panel(interface) then return screen,'native_action' end
    if travel.plan then
        local unit=context()
        if travel.plan.world~=df.global.world.world_data or (unit and unit.id~=travel.plan.id) then
            travel.plan=nil
        elseif unit then
            return screen,'travel_plan'
        end
    end
end

local function menu_state(kind, rows, signature, scrolling, scroll_position)
    if menu_signature ~= signature then
        menu_revision = menu_revision+1
        menu_signature = signature
    end
    return {kind=kind, revision=menu_revision, rows=rows, scrolling=scrolling,
        can_scroll_up=scrolling and scroll_position > 0}
end

local function journal_navigation(unit)
    local world=df.global.world
    local map=world.map
    if not unit or not world.cur_savegame or unit.pos.x<0 or unit.pos.y<0 or map.region_x<0 or map.region_y<0 then return end
    local pos=unit.pos
    -- The loaded site's origin uses 48-tile regions, with 16 regions per world tile.
    return {key=world.cur_savegame.save_dir..':'..unit.id,
        x=(map.region_x*48+pos.x)/768,y=(map.region_y*48+pos.y)/768}
end

function travel.navigation(active)
    local unit=dfhack.world.getAdventurer()
    if not active then return journal_navigation(unit) end
    local adv=df.global.adventure
    local world=df.global.world
    if not world.cur_savegame then return end
    local army=adv.travel_not_moved==0 and df.army.find(adv.player_army_id)
    local x,y=adv.travel_origin_x,adv.travel_origin_y
    if army then x,y=army.pos.x,army.pos.y end
    local id=unit and unit.id or travel.id
    if not id or x<0 or y<0 then return end
    travel.id=id
    -- Native travel positions use 48 army steps per world tile.
    return {key=world.cur_savegame.save_dir..':'..id,x=x/48,y=y/48}
end

travel.biomes={Ocean='~',Lake='~',Glacier='i',Tundra='i',Mountains='^',Hills='h',
    Desert='d',Grassland='g',Forest='f',Swamp='s'}

function travel.terrain(nav)
    local world=df.global.world.world_data
    if not world then return end
    local width,height=world.world_width,world.world_height
    local cache=travel.cache
    if not cache or cache.world~=world or cache.key~=nav.key then
        cache={world=world,key=nav.key,rows={},next_row=0}
        cache.map={width=width,height=height,rows=cache.rows,revision=0}
        travel.cache=cache
        for y=1,height do cache.rows[y]=string.rep(' ',width) end
    end
    local function scan(y,left,right)
        local old=cache.rows[y+1]
        local row={}
        for x=left,right do
            local tile=world.region_map[x]:_displace(y)
            local mark=' '
            if tile.flags.discovered then
                local id=tile.region_id
                local region=id>=0 and id<#world.regions and world.regions[id]
                mark=region and travel.biomes[df.world_region_type[region.type]] or '.'
            end
            row[#row+1]=mark
        end
        local value=old:sub(1,left)..table.concat(row)..old:sub(right+2)
        if old~=value then
            cache.rows[y+1]=value
            cache.map.revision=cache.map.revision+1
        end
    end
    local x,y=math.floor(nav.x),math.floor(nav.y)
    local now=os.time()
    if x~=cache.x or y~=cache.y or now~=cache.time then
        for row=math.max(0,y-9),math.min(height-1,y+9) do
            scan(row,math.max(0,x-9),math.min(width-1,x+9))
        end
        cache.x,cache.y,cache.time=x,y,now
    end
    -- Fill the rest of the world in batches while the map is open.
    for row=cache.next_row,math.min(height-1,cache.next_row+19) do
        scan(row,0,width-1)
        cache.next_row=row+1
    end
    return cache.map
end

function travel.read(kind)
    local active=kind=='travel'
    if active then travel.plan=nil end
    local nav=travel.navigation(active)
    local atlas=nav and travel.terrain(nav)
    local state=menu_state(kind,{},kind,false,0)
    state.title=active and '快速旅行' or '世界地图'
    state.navigation,state.atlas,state.travel_note=nav,atlas,travel.note
    return state
end

function travel.open(unit,screen,kind)
    if kind=='journal' then
        unit=dfhack.world.getAdventurer()
        if not journal_navigation(unit) then return 'travel_unavailable' end
        gui.simulateInput(screen,'LEAVESCREEN')
    elseif not unit then
        return 'travel_unavailable'
    end
    travel.id=unit.id
    travel.plan={id=unit.id,world=df.global.world.world_data}
    if travel.cache then travel.cache.next_row=0 end
    travel.note=nil
    return 'menu_action'
end

function travel.action(screen,kind,action,direction)
    local key
    if kind=='travel_plan' and action=='TRAVELSTART' and context() then
        key='A_TRAVEL'
    elseif kind=='travel' and df.global.adventure.menu==df.ui_advmode_menu.Travel then
        if action=='TRAVELEND' then key='A_END_TRAVEL' end
        if action=='TRAVELMOVE' and direction~='UP' and direction~='DOWN' then key=keys[direction] end
    end
    if not key then return 'unavailable' end
    travel.pending={action=action,nav=travel.navigation(kind=='travel'),
        message=df.global.adventure.message,ticks=0}
    travel.note=nil
    gui.simulateInput(screen,key)
    return 'travel_pending'
end

function travel.advance(kind)
    local task=travel.pending
    local active=df.global.adventure.menu==df.ui_advmode_menu.Travel
    local raw=df.global.adventure.message
    if task.action=='TRAVELSTART' and active then
        travel.plan=nil
        return 'travel_started'
    end
    if not active and task.action~='TRAVELSTART' then
        if kind then return 'travel_interrupted' end
        return task.action=='TRAVELEND' and 'travel_ended' or 'travel_interrupted'
    end
    if kind~='travel' and kind~='travel_plan' then return 'travel_interrupted' end
    if task.action=='TRAVELMOVE' then
        local nav=travel.navigation(true)
        if nav and task.nav and (nav.x~=task.nav.x or nav.y~=task.nav.y) then return 'travel_moved' end
    end
    task.ticks=task.ticks+1
    if task.ticks<6 and (raw=='' or raw==task.message) then return end
    if raw~='' and raw~=task.message then travel.note=utf8.len(raw) and raw or dfhack.df2utf(raw) end
    return task.action=='TRAVELSTART' and 'travel_blocked' or
        task.action=='TRAVELEND' and 'travel_end_blocked' or 'travel_stationary'
end

local function read_journal(screen)
    local rows={}
    local world=df.global.world.world_data
    local page
    for name,definition in pairs(journal_pages) do
        if screen.mode==definition[2] then page=name; break end
    end
    local function utf(value)
        if not value or value=='' then return nil end
        return utf8.len(value) and value or dfhack.df2utf(value)
    end
    local function area(x,y)
        if x>=0 and y>=0 and x<world.world_width and y<world.world_height then return {x,y} end
    end
    local function body(entry)
        local text={}
        for _,line in ipairs(entry.main_text_box.text) do
            local value=utf(line.value)
            if value then text[#text+1]=value end
        end
        return text
    end
    if page=='agreements' then
        for _,entry in ipairs(screen.agreement_entry) do
            local agreement=entry.ag
            local lines=body(entry)
            local year
            if agreement then
                for _,detail in ipairs(agreement.details) do
                    year=year or (detail.year>=0 and detail.year or nil)
                    if detail.type==df.agreement_details_type.OfferService and #lines==0 then
                        local service=detail.data.OfferService
                        local entity=service and df.historical_entity.find(service.served_entity)
                        local name=entity and utf(dfhack.translation.translateName(entity.name,true))
                        if name then lines[#lines+1]='服务对象 · '..name end
                    end
                end
            end
            local label=utf(entry.p_list_name) or utf(entry.list_name)
            if label=='Offer Service' then label='提供服务' end
            if label then rows[#rows+1]={label=label,year=year,body=lines,instruction=true} end
        end
    elseif page=='events' then
        for _,entry in ipairs(screen.adventure_log_event) do
            local label=utf(entry.p_list_name) or utf(entry.summary) or
                utf(entry.list_name:gsub('^%a+/',''):gsub('%+',' · '))
            if label then
                local location=entry.has_recenter_mode[0] and area(entry.ax,entry.ay) or nil
                local lookup=table.concat({entry.type,entry.year,entry.season_count,utf(entry.list_name) or label},':')
                rows[#rows+1]={label=label,year=entry.year>=0 and entry.year or nil,
                    body=body(entry),target=location,track_id=location and 'event:'..lookup or nil,instruction=true}
            end
        end
    elseif page=='sites' then
        for _,entry in ipairs(screen.site_entry) do
            local site=entry.st
            local label=utf(entry.p_list_name) or utf(entry.list_name)
            if site and label then
                local location=area(site.pos.x,site.pos.y)
                rows[#rows+1]={label=label,site_type=df.world_site_type[site.type],body=body(entry),target=location,
                    track_id=location and 'site:'..site.id or nil,instruction=true}
            end
        end
    elseif page then
        local function read_entries(vector,category)
            for _,entry in ipairs(vector) do
                local label=utf(entry.p_list_name) or utf(entry.list_name)
                if label then
                    if page=='bestiary' then label=label:gsub(',%s*\\f%s*$','（雌性）'):gsub(',%s*\\m%s*$','（雄性）') end
                    local lines=category=='图谋' and {} or body(entry)
                    if category=='图谋' and entry.organization_name~='' then
                        lines[1]=utf(entry.organization_name)
                    end
                    rows[#rows+1]={label=label,body=lines,category=category,instruction=true}
                end
            end
        end
        read_entries(screen[journal_pages[page][3]],page=='intrigue' and '人物' or nil)
        if page=='intrigue' then
            read_entries(screen.organization_entry,'组织')
            read_entries(screen.plot_entry,'图谋')
        elseif page=='regions' then
            for _,layer in ipairs(screen.feature_layer) do
                local label=utf(dfhack.translation.translateName(layer.name,true))
                if label then
                    rows[#rows+1]={label=label,category='地下区域',instruction=true}
                end
            end
        end
    end
    local state=menu_state('journal',rows,'journal:'..tostring(page)..':'..json.encode(rows),false,0)
    state.title,state.page='冒险日志',page
    state.navigation=journal_navigation(dfhack.world.getAdventurer())
    return state
end

local function object_menu(kind)
    local task=world_object
    local rows={}
    local function push(label,action,detail,slot)
        rows[#rows+1]={label=label,action=action,detail=detail,slot=slot,instruction=not action}
    end
    local building=task.building and df.building.find(task.building)
    local item=task.item and df.item.find(task.item)
    if kind=='object_detail' and task.sheet and dfhack.gui.matchFocusString('dungeonmode/ViewSheets/ITEM') then
        local sheet=df.global.game.main_interface.view_sheets
        item=df.item.find(sheet.active_id) or item
    end
    local material=item and dfhack.matinfo.decode(item) or building and dfhack.matinfo.decode(building.mat_type,building.mat_index)
    local summary=material and dfhack.df2utf(material:toString()) or furniture_names[task.model] or nil
    local stock_model=building and task.action=='FIXTURE' and display_surfaces[task.model]
    if kind=='object_detail' and task.detail~='stock' then
        local subject=item
        if not subject and task.model=='SLAB' and building then
            for _,entry in ipairs(building.contained_items) do
                if entry.use_mode==df.building_item_role_type.PERM and entry.item and df.item_slabst:is_instance(entry.item) then
                    subject=entry.item
                    break
                end
            end
        end
        if subject then
            local info,contents=item_sheet.read(subject)
            local state=menu_state(kind,contents,kind..':'..subject.id..':'..json.encode({info,contents}),false,0)
            state.title,state.item_detail=info.title,info
            return state
        end
    end
    if kind=='object_detail' then
        if summary then push('材质',nil,summary) end
        if task.model=='DOOR' and building then
            push('门的状态',nil,building.door_flags.closed and '已关闭' or '已打开')
        end
        if task.detail=='stock' and stock_model then
            local stock, order={},{}
            for _,entry in ipairs(building.contained_items) do
                local shown=entry.item
                if entry.use_mode==0 and shown and not shown.flags.hidden and not shown.flags.removed then
                    local label=dfhack.df2utf(dfhack.items.getReadableDescription(shown)):gsub('%s*%[%d+%]$','')
                    if not stock[label] then order[#order+1]=label; stock[label]=0 end
                    stock[label]=stock[label]+shown:getStackSize()
                end
            end
            table.sort(order)
            for _,label in ipairs(order) do push(label,nil,'数量 '..stock[label]) end
            if #order==0 then push('当前没有陈列品') end
        end
        if #rows==0 then push(task.label) end
    elseif kind~='object_rest' then
        local player=dfhack.world.getAdventurer()
        local at_target=player and player.pos.x==task.pos.x and player.pos.y==task.pos.y and player.pos.z==task.pos.z
        if task.model=='DOOR' and task.action=='FIXTURE' and building and not at_target then
            push(building.door_flags.closed and '门已关闭' or '门已打开',nil,'用 WASD 尝试通过')
        end
        if task.action=='OBJECT' then push('拾取','pickup','交给原版拾取菜单') end
        if stock_model then push('查看陈列','stock') end
        if task.model=='SLAB' and task.action=='FIXTURE' then push('阅读碑文','details') end
        local has_view=false
        if task.native then
            local options=df.global.game.main_interface.adventure.option_list
            local component={}
            if building and task.action=='FIXTURE' then
                for _,entry in ipairs(building.contained_items) do
                    if entry.use_mode==2 and entry.item then component[entry.item.id]=true end
                end
            end
            local name=df.new('string')
            for slot,option in ipairs(options.option) do
                local target_item,target_building=option:getItem(),option:getBuilding()
                local linked=target_item and ((item and target_item.id==item.id) or component[target_item.id]) or
                    task.action=='FIXTURE' and building and target_building and target_building.id==building.id
                local code=tostring(option):match('<([^:]+)')
                if linked and code and not code:match('^adventure_movement_') then
                    name.value=''
                    option:getFullListName(name)
                    local title=name.value
                    if title~='' then
                        local view=code=='adventure_option_view_itemst' or title:match('^View ')
                        local is_pickup=code=='adventure_environment_pick_up_ground_itemst' and item and linked
                        if not is_pickup or task.action~='OBJECT' then
                            push(view and linked and '查看详情' or dfhack.df2utf(title),
                                view and 'view' or 'native',view and linked and dfhack.df2utf(title) or nil,slot)
                            has_view=has_view or view and linked
                        end
                    end
                end
            end
            df.delete(name)
        end
        if not has_view and task.model~='SLAB' then push('查看详情','details') end
    end
    local state=menu_state(kind,rows,kind..':'..task.action..':'..task.id..':'..json.encode(rows),false,0)
    state.title=kind=='object_detail' and task.sheet and item
        and dfhack.df2utf(dfhack.items.getReadableDescription(item)) or task.label
    state.summary=summary
    if kind=='object_rest' then
        local player=dfhack.world.getAdventurer()
        state.rest={mode=df.global.adventure.sleep_sleep and 'sleep' or 'wait',
            hours=df.global.adventure.sleep_hours,dawn=df.global.adventure.sleep_until_dawn,
            beside=player and not same_tile(player.pos,task.pos)}
    end
    return state
end

local inventory_actions = {
    adventure_option_view_itemst='查看详情',
    adventure_option_wear_itemst='穿戴',
    adventure_option_remove_itemst='取下',
    adventure_option_drop_itemst='丢到地上',
    adventure_item_interact_give_namest='命名',
}
local inventory_roles = {Worn='已穿戴',Weapon='手持',Hauled='手持',Nocked='已搭箭'}

local function equipped_backpack(unit)
    for _, entry in ipairs(unit.inventory) do
        if entry.item and entry.mode == df.inv_item_role_type.Worn and entry.item:getType() == df.item_type.BACKPACK then
            return entry.item
        end
    end
end

local function furniture_contents(building)
    local contents={}
    for _,entry in ipairs(building.contained_items) do
        if entry.use_mode==df.building_item_role_type.TEMP and entry.item then contents[#contents+1]=entry.item end
    end
    return contents
end

local function storage_snapshot()
    local task=world_object
    local player=dfhack.world.getAdventurer()
    local target=task and task.storage and resolve_object(task.action,task.id)
    if not player or not target or target.pos.x~=task.pos.x or target.pos.y~=task.pos.y or target.pos.z~=task.pos.z
        or not object_access(player,target) or not open_reach(target.pos.x,target.pos.y,target.pos.z) then return end
    local building=target.building and df.building.find(target.building)
    local container=building and storage_component(building,target.model) or target.item and df.item.find(target.item)
    if not container then return end
    local capacity=dfhack.items.getCapacity(container)
    if capacity<=0 then return end
    local pack=equipped_backpack(player)
    local data={player=player, target=target, building=building, container=container, pack=pack,
        left=pack and dfhack.items.getContainedItems(pack) or {},
        right=building and furniture_contents(building) or dfhack.items.getContainedItems(container),
        pack_capacity=pack and dfhack.items.getCapacity(pack) or 0, capacity=capacity}
    local owner=dfhack.items.getOwner(container)
    if container.flags.forbid or container.flags.trader or (owner and owner.id~=player.id) then
        data.restricted=true
    end
    if building then
        for _,zone in ipairs(building.relations) do
            if df.building_civzonest:is_instance(zone) and zone.assigned_unit_id>=0 and zone.assigned_unit_id~=player.id then
                data.restricted=true
                break
            end
        end
    end
    local function volume(contents)
        local used=0
        for _,item in ipairs(contents) do used=used+item:getVolume() end
        return used
    end
    data.used=volume(data.right)
    data.pack_used=volume(data.left)
    return data
end

local function storage_item_locked(item,player)
    local flags=item.flags
    local owner=dfhack.items.getOwner(item)
    if flags.forbid or flags.trader or flags.hidden or flags.removed or flags.encased or flags.in_job
        or flags.garbage_collect or flags.construction or flags.hostile or flags.on_fire
        or (owner and owner.id~=player.id) then return true end
    for _,child in ipairs(dfhack.items.getContainedItems(item)) do
        if storage_item_locked(child,player) then return true end
    end
    return false
end

local wardrobe_types={ARMOR=true,HELM=true,PANTS=true,SHOES=true,GLOVES=true}
local barrel_types={DRINK=true,LIQUID_MISC=true,FOOD=true,MEAT=true,FISH=true,FISH_RAW=true,
    EGG=true,CHEESE=true,PLANT=true,PLANT_GROWTH=true,SEEDS=true,POWDER_MISC=true}
local function storage_denial(data,item,side)
    if data.restricted then return '容器属于他人或处于禁用状态' end
    if not data.pack then return '需要穿戴背包' end
    if storage_item_locked(item,data.player) then return '这件物品受归属或禁用状态限制' end
    if side=='container' then
        if item:getVolume()>data.pack_capacity-data.pack_used then return '背包空间不足' end
        return
    end
    local kind=df.item_type[item:getType()]
    local model=data.target.model
    if model=='CABINET' and (not wardrobe_types[kind] or item.subtype.armorlevel>0) then return '衣柜只收衣物' end
    if model=='ARMORSTAND' and (not wardrobe_types[kind] or item.subtype.armorlevel<=0) then return '盔甲架用于收纳护甲' end
    if model=='WEAPONRACK' and kind~='WEAPON' then return '武器架用于收纳武器' end
    if model=='BARREL' and not barrel_types[kind] then return '桶用于收纳食物与饮品' end
    if item:getVolume()>data.capacity-data.used then return '容器空间不足' end
end

local function read_storage(data)
    data=data or storage_snapshot()
    local rows,palette={},{}
    local function add(contents,side)
        for _,item in ipairs(contents) do
            if not item.flags.hidden and not item.flags.removed then
                local visual=item_visual(item,palette)
                local reason=storage_denial(data,item,side)
                rows[#rows+1]={side=side,label=dfhack.df2utf(dfhack.items.getReadableDescription(item)),
                    detail=reason,instruction=reason~=nil,item={id=item.id,kind=visual.kind,subtype=visual.subtype,
                    material=palette[visual.material],quantity=visual.quantity,quality=item:getQuality(),wear=item:getWear()}}
            end
        end
    end
    local summary
    if data then
        add(data.left,'pack')
        add(data.right,'container')
        summary={pack=data.pack and dfhack.df2utf(dfhack.items.getReadableDescription(data.pack)),
            pack_used=data.pack_used,pack_capacity=data.pack_capacity,used=data.used,capacity=data.capacity,
            restricted=data.restricted,loose=not data.building}
        if not data.building and not data.restricted and not storage_item_locked(data.container,data.player) then
            rows[#rows+1]={action='pickup',label='拾取整个容器'}
            summary.pickup=#rows
        end
    end
    local key=json.encode({rows,summary or false,world_object.id})
    local state=menu_state('storage',rows,'storage:'..key,false,0)
    state.title,state.storage=world_object.label,summary
    return state
end

local function apply_storage(revision,id,direction)
    local data=storage_snapshot()
    if not data then world_object=nil; return 'storage_unavailable' end
    local current=read_storage(data)
    if current.revision~=revision then return 'menu_changed' end
    local side=direction=='STORE' and 'pack' or 'container'
    local item
    for _,entry in ipairs(side=='pack' and data.left or data.right) do
        if entry.id==id then item=entry; break end
    end
    if not item or storage_denial(data,item,side) then return 'storage_unavailable' end
    local moved
    if side=='container' then
        moved=dfhack.items.moveToContainer(item,data.pack)
    elseif data.building then
        moved=dfhack.items.moveToBuilding(item,data.building,df.building_item_role_type.TEMP)
    else
        moved=dfhack.items.moveToContainer(item,data.container)
    end
    return moved and (side=='pack' and 'storage_stored' or 'storage_taken') or 'storage_unavailable'
end

-- Inventory letter shortcuts address the currently rendered native page.
local function screen_shortcuts(left_extent,right_extent,combat,full_height)
    local w,h = dfhack.screen.getWindowSize()
    local left,right = math.max(0,w//2-left_extent),math.min(w-1,w//2+right_extent)
    local labels = {}
    for y=full_height and 0 or math.max(0,h//2-20),h-4 do
        local chars = {}
        for x=left,right do
            local pen = dfhack.screen.readTile(x,y)
            local ch = pen and pen.ch or 0
            if combat and (ch == 249 or ch == 250) then ch = 32 end -- dotted leaders
            chars[#chars+1] = string.char(ch >= 32 and ch <= 255 and ch ~= 127 and ch or 32)
        end
        local letter,label = table.concat(chars):match('^%s*([a-t])%s+(%S.-)%s*$')
        if letter and letter:byte() == 97+#labels then labels[#labels+1] = label end
    end
    return labels
end

actions.translations={
    Scramble='手脚并用', ['Faster Crawl']='快速爬行', ['Fast Crawl']='较快爬行', Crawl='爬行',
    ['Slow Crawl']='缓慢爬行', Creep='匍匐', Walk='步行', Jog='慢跑', Run='跑步', Sprint='冲刺',
    ['Tell a story']='讲故事', ['Give a sermon']='布道', ['Recite a poem']='朗诵诗歌',
    ['Perform music']='演奏音乐', Dance='跳舞', ['Compose a poem']='创作诗歌',
    ['Pet animal']='抚摸动物', Spit='吐唾沫', Butcher='屠宰',
    ['Make sharp rock']='制作尖石', ['Carve bone']='雕刻骨头',
    ['Carve wooden helve from branch']='用树枝雕刻木柄', ['Assemble stone axe']='组装石斧',
    ['Swimming Preference']='切换游泳偏好',
}

function actions.read()
    local ad=df.global.game.main_interface.adventure
    local kind,title=actions.panel(ad)
    local rows={}
    local w,h=dfhack.screen.getWindowSize()
    local left,right=(kind=='create' and w//8 or w//5),math.min(w-1,w*4//5)
    local signatures={'native_action',kind}
    local native=ad[kind]
    local scrolling,offset=false,0
    if kind=='movement_options' then
        scrolling,offset=native.scrolling_gait,native.scroll_gait
    elseif kind=='perform' then
        scrolling,offset=native.scrolling_choice,native.scroll_position_choice
    elseif kind=='abilities' and native.targeting then
        scrolling,offset=native.target_scrolling,native.target_scroll_position
    elseif kind~='combat_pref' and kind~='jump' and kind~='aim_projectile' then
        scrolling,offset=native.scrolling,native.scroll_position
    end
    if kind=='perform' then signatures[#signatures+1]=tostring(native.mode) end
    if kind=='abilities' then
        signatures[#signatures+1]=tostring(native.context)
        signatures[#signatures+1]=tostring(native.targeting)
    end
    local workbench,reagent_code
    if kind=='create' then workbench,reagent_code=actions.read_workbench(native) end
    local craft_heading
    local last,last_y,seen
    seen={}
    for y=2,h-4 do
        local chars={}
        for x=left,right do
            local tile=dfhack.screen.readTile(x,y)
            local ch=tile and tile.ch or 0
            chars[#chars+1]=string.char(ch>=32 and ch<240 and ch~=127 and ch or 32)
        end
        local line=table.concat(chars)
        if workbench then
            if line:find('Items must be in a grasp',1,true) then
                craft_heading='MAIN_LIST'
            elseif line:find('What do you want to butcher?',1,true) then
                craft_heading='CHOOSE_BUTCHER_TARGET'
            elseif line:find('Select a butchery tool.',1,true) then
                craft_heading='CHOOSE_BUTCHER_CUTTER'
            elseif workbench.stage=='CHOOSE_REACTION_REAGENT' then
                local prompt=reagent_code and ': select '..reagent_code:lower()..' (' or ': select '
                if line:lower():find(prompt,1,true) then craft_heading='CHOOSE_REACTION_REAGENT' end
            end
        end
        local key,label=line:match('^%s+([a-tA-T])%s+(%S.-)%s*$')
        if key and not seen[key] then
            local text,detail=label:match('^(.-)%s%s%s+(%S.+)$')
            text=text or label
            local shortcut=key:lower()
            local prefix=shortcut==key and 'OPTION' or 'SEC_OPTION'
            local native_key=prefix..(shortcut:byte()-96)
            if kind=='movement_options' and text=='Swimming Preference' then native_key='A_MOVEMENT_SWIM' end
            if df.interface_key[native_key] then
                last={label=actions.translations[text] or dfhack.df2utf(text),
                    detail=detail and dfhack.df2utf(detail) or nil,key=native_key}
                rows[#rows+1]=last
                seen[key],last_y=true,y
            end
        elseif kind=='create' and last and y==last_y+1 and line:match('^%s+%S') then
            local detail=line:match('^%s*(.-)%s*$')
            if detail:match('^Needs:') or detail:match('^No ') or detail:match('^Make ') then
                last.detail=detail=='No carcass available.' and '当前没有可处理的尸体' or dfhack.df2utf(detail)
                last.instruction=detail:match('^No ')~=nil
            end
        end
    end
    if kind=='companions' and #rows==0 then
        local player=dfhack.world.getAdventurer()
        for _,unit in ipairs(native.companion) do
            if unit and unit~=player then
                rows[#rows+1]={label=dfhack.df2utf(dfhack.units.getReadableName(unit)),instruction=true}
            end
        end
        if #rows==0 then rows[1]={label='当前没有同行者',instruction=true} end
    elseif kind=='announcements' then
        rows={}
        local reports=df.global.world.status.reports
        for i=#reports-1,math.max(0,#reports-40),-1 do
            local report=reports[i]
            if report and report.text~='' then
                local text=report.text
                rows[#rows+1]={label=utf8.len(text) and text or dfhack.df2utf(text),instruction=true}
            end
        end
        scrolling=false
        if #rows==0 then rows[1]={label='暂无冒险消息',instruction=true} end
    end
    if workbench then
        -- A native key can advance the menu state before the new frame has been drawn.
        local stage=workbench.stage
        local art=stage=='SPECIFY_REACTION_IMAGES' or stage=='FINISHED_REACTION_IMAGES'
        if craft_heading~=stage and (not art or craft_heading) then
            rows={}
        end
        signatures[#signatures+1]=json.encode(workbench)
    end
    local target=kind=='jump' or (kind=='abilities' and native.targeting) or kind=='aim_projectile'
    if #rows==0 and not workbench then
        rows[1]={label=target and '在原版选择目标，或在这里返回。' or '等待原版显示可用选项。',instruction=true}
    end
    signatures[#signatures+1]=tostring(offset)
    signatures[#signatures+1]=json.encode(rows)
    local state=menu_state('native_action',rows,table.concat(signatures,':'),scrolling,offset)
    state.title,state.action_panel=title,kind
    state.workbench=workbench
    return state
end

function actions.read_workbench(native)
    local mode=df.adventure_interface_create_mode_type[native.mode]
    local bench={stage=mode or 'NONE'}
    local function item_info(item)
        return {id=item.id,label=dfhack.df2utf(dfhack.items.getReadableDescription(item))}
    end
    if mode=='CHOOSE_BUTCHER_TARGET' then
        bench.available=#native.butcher_target
    elseif mode=='CHOOSE_BUTCHER_CUTTER' then
        bench.available=#native.butcher_cutter
        if native.butcher_object then bench.target=item_info(native.butcher_object) end
    end
    local recipe=native.selected_reaction
    if not recipe or mode=='MAIN_LIST' then return bench end
    local name=recipe.name:gsub('^%l',string.upper)
    bench.recipe=actions.translations[name] or dfhack.df2utf(name)
    bench.selected={}
    for _,item in ipairs(native.current_reagent_list) do
        bench.selected[#bench.selected+1]=item_info(item)
    end
    if mode=='CHOOSE_REACTION_REAGENT' then
        bench.available=#native.valid_item_list
        bench.remaining=native.number_left
        local index=native.reagent_index
        if index>=0 and index<#recipe.reagents then
            local reagent=recipe.reagents[index]
            bench.step=index+1
            bench.steps=#recipe.reagents
            bench.preserve=reagent.flags.PRESERVE_REAGENT
            local names={['tool stone']='待加工的石块',hammerstone='敲击用石块'}
            if reagent.code~='' then bench.ingredient=names[reagent.code] or dfhack.df2utf(reagent.code) end
            return bench,reagent.code~='' and reagent.code or nil
        end
    end
    return bench
end

function actions.read_rest()
    local settings=df.global.adventure
    local native=df.global.game.main_interface.adventure.sleep
    local state=menu_state('field_rest',{},'field_rest',false,0)
    state.title='原地休息'
    state.rest={mode=settings.sleep_sleep and 'sleep' or 'wait',hours=settings.sleep_hours,
        dawn=settings.sleep_until_dawn,no_sky=native.no_sky}
    return state
end

function actions.read_target()
    local mode,native,title,item=actions.target(df.global.game.main_interface.adventure)
    local subject=item and item.id or mode=='ability' and native.context or -1
    local signature=table.concat({'world_target',mode,subject,actions.target_step or 0},':')
    local state=menu_state('world_target',{},signature,false,0)
    state.target_mode,state.title,state.subject_id=mode,title,subject
    if item then state.target_item=dfhack.df2utf(dfhack.items.getReadableDescription(item)) end
    return state
end

function actions.read_throw_choices()
    local adventure=df.global.game.main_interface.adventure
    local list=adventure.option_list
    local rows={}
    local choices=screen_shortcuts(64,64,false,true)
    local count=math.min(#choices,#list.option)
    local offset=math.max(0,math.min(list.scroll_position,#list.option-count))
    for index=1,count do
        rows[index]={label=dfhack.df2utf(choices[index]),shortcut=string.char(96+index)}
    end
    if count==0 then rows[1]={label='等待原版列出投掷选项',instruction=true} end
    local state=menu_state('throw_options',rows,'throw_options:'..offset..':'..json.encode(rows),list.scrolling,offset)
    state.title='确认投掷'
    local item=adventure.aim_projectile.thrown_it
    if item then state.summary=dfhack.df2utf(dfhack.items.getReadableDescription(item)) end
    state.can_scroll_down=count>0 and offset<#list.option-count
    return state
end

function actions.read_tile_context()
    local options=df.global.game.main_interface.adventure.option_list
    local rows={}
    local name=df.new('string')
    for slot,option in ipairs(options.option) do
        local class=tostring(option):match('<([^:]+)')
        if class and not class:match('^adventure_movement_') then
            name.value=''
            option:getFullListName(name)
            if name.value~='' then
                local caption=utf8.len(name.value) and name.value or dfhack.df2utf(name.value)
                if caption=='View yourself' then caption='查看自己' end
                rows[#rows+1]={label=caption,slot=slot,class=class}
            end
        end
    end
    df.delete(name)
    if #rows==0 then rows[1]={label='原版当前没有可用的地格操作',instruction=true} end
    local pos=actions.tile_context.pos
    local signature=('tile_options:%d:%d:%d:%s'):format(pos.x,pos.y,pos.z,json.encode(rows))
    local state=menu_state('tile_options',rows,signature,false,0)
    state.title='原版地格操作'
    return state
end

function actions.rest(screen,revision,mode,duration)
    local native=df.global.game.main_interface.adventure.sleep
    local hours=tonumber(duration)
    if not menu or menu.kind~='field_rest' or menu.revision~=revision or not native.open
        or (mode~='sleep' and mode~='wait')
        or (duration~='dawn' and (not hours or hours<1 or hours>12)) then return 'menu_changed' end
    if dfhack.gui.matchFocusString('dungeonmode/Help') then gui.simulateInput(screen,'LEAVESCREEN') end
    if not native.open or not dfhack.gui.matchFocusString('dungeonmode/Sleep') then return 'rest_unavailable' end
    local settings=df.global.adventure
    settings.sleep_sleep=mode=='sleep'
    settings.sleep_until_dawn=duration=='dawn'
    if hours then settings.sleep_hours=hours end
    gui.simulateInput(screen,'SELECT')
    actions.rest_pending=8
    return 'rest_preparing'
end

local function read_inventory()
    local inventory = df.global.game.main_interface.adventure.inventory
    local options = inventory.option_current
    local displayed = screen_shortcuts(56,24)
    local count = math.min(#displayed,#options)
    local last_offset = math.max(0,#options-count)
    local offset = math.max(0,math.min(inventory.scroll_position,last_offset))
    local grid = inventory.context == 0
    local player = grid and dfhack.world.getAdventurer()
    local title = not grid and inventory.context_item
        and dfhack.df2utf(dfhack.items.getReadableDescription(inventory.context_item)) or nil
    if inventory.context==actions.throw_inventory_context then title='选择投掷物品' end
    local rows,palette = {},{}
    local signatures = {'inventory',tostring(inventory.context),tostring(grid and count or offset),
        tostring(#options),title or ''}
    local first,last = offset,offset+count-1
    if grid and count > 0 then first,last = 0,#options-1 end
    for slot=first,last do
        local option = options[slot]
        local class = tostring(option._type):match('^<type: (.+)>$')
        local label = dfhack.df2utf(displayed[slot-offset+1] or '交互')
        local depth,detail,item_details,hand,side
        if df.adventure_option_inventory_itemst:is_instance(option) and option.item then
            local item = option.item
            label = dfhack.df2utf(dfhack.items.getReadableDescription(item))
            depth = option.depth
            local entry = option.invitem
            local role = entry and df.inv_item_role_type[entry.mode]
            detail = inventory_roles[role] or (depth > 0 and '容器内' or nil)
            if grid then
                side = inventory_roles[role] and 'equip' or 'pack'
                if side == 'equip' and role ~= 'Worn' then hand = holding_hand(player,entry) end
                local visual = item_visual(item,palette)
                local container = dfhack.items.getContainer(item)
                item_details = {id=item.id,kind=visual.kind,subtype=visual.subtype,
                    material=palette[visual.material],quantity=item:getStackSize(),
                    quality=item:getQuality(),wear=item:getWear(),
                    container=container and dfhack.df2utf(dfhack.items.getReadableDescription(container)) or nil}
                signatures[#signatures+1] = table.concat({item.id,item_details.quantity,item_details.quality,
                    item_details.wear,item_details.container or '',detail or '',hand or '',visual.material or ''},':')
            end
        elseif inventory_actions[class] then
            label = inventory_actions[class]
            if class == 'adventure_option_remove_itemst' and not option.invitem then label = '从容器取出' end
        end
        rows[#rows+1] = {label=label,depth=depth,detail=detail,item=item_details,side=side,hand=hand}
        signatures[#signatures+1] = tostring(option)..':'..label
    end
    if #options == 0 then rows[1] = {label='没有可操作的物品',instruction=true} end
    local state = menu_state('inventory',rows,table.concat(signatures,'\n'),
        not grid and count > 0 and count < #options,offset)
    state.can_scroll_down = not grid and count > 0 and offset < last_offset
    state.title = title
    state.layout = grid and 'inventory_grid' or nil
    if grid then
        local bag = player and equipped_backpack(player)
        if bag then
            state.backpack = {id=bag.id,label=dfhack.df2utf(dfhack.items.getReadableDescription(bag))}
        end
    end
    return state,offset,count,last_offset
end

local function survival_status(unit)
    local counters=unit.counters2
    local creature=df.global.world.raws.creatures.all[unit.race]
    local caste=creature and creature.caste[unit.caste]
    local function level(timer,mild,moderate,severe)
        return timer>=severe and 3 or timer>=moderate and 2 or timer>=mild and 1 or 0
    end
    -- Adventure-mode skill thresholds from DFHack Units::getEffectiveSkill.
    local hunger=level(counters.hunger_timer,172800,1209600,2592000)
    local thirst=level(counters.thirst_timer,115200,172800,345600)
    local sleepiness=level(counters.sleepiness_timer,172800,259200,345600)
    local fatigue=level(counters.exhaustion,2000,4000,6000)
    local blood=unit.body.blood_max>0 and math.max(0,math.min(100,math.floor(unit.body.blood_count*100/unit.body.blood_max))) or nil
    return {
        hunger=caste and caste.flags.NO_EAT and -1 or hunger,
        thirst=caste and caste.flags.NO_DRINK and -1 or thirst,
        fatigue=math.max(caste and caste.flags.NO_SLEEP and 0 or sleepiness,fatigue),
        blood=blood,wounds=#unit.body.wounds,
    }
end

local function adventure_burden(unit)
    local whole,fraction=0,0
    local armor=dfhack.units.getEffectiveSkill(unit,df.job_skill.ARMOR)
    for _,entry in ipairs(unit.inventory) do
        local item=entry.item
        if item then
            -- DF computes carried containers with their contents already included.
            if not item.flags.weight_computed then return end
            local w,f=item.weight.whole,item.weight.fraction
            local mode=df.inv_item_role_type[entry.mode]
            if armor>1 and (mode=='Worn' or mode=='WrappedAround') and item:isArmor() then
                local factor=math.max(0,15-armor)
                w,f=w*factor//16,f*factor//16
            end
            whole,fraction=whole+w,fraction+f
        end
    end
    local size=unit.body.size_info.size_cur
    local strength=dfhack.units.getPhysicalAttrValue(unit,df.physical_attribute_type.STRENGTH)
    -- Adventure inventory thresholds use hundredths of a weight unit.
    local limit=math.max(1,size>=300000 and size//1000*strength or size*strength//1000)
    local weight=whole*100+fraction//10000
    local level=weight>limit*3//2 and 2 or weight>limit and 1 or 0
    return {weight=weight,limit=limit,level=level}
end

local health = {
    part_names={NOSE='鼻子', L_EYE='左眼', R_EYE='右眼', MOUTH='口腔', TONGUE='舌头', TEETH='牙齿'},
    tissue_names={SKIN='皮肤', FAT='脂肪', MUSCLE='肌肉', BONE='骨骼', CARTILAGE='软骨',
        NERVE='神经', TENDON='肌腱', LIGAMENT='韧带', HAIR='毛发'},
    damage={{'cut','切伤'},{'smashed','压碎'},{'smashed_apart','挤压变形'},{'broken','断裂'},
        {'compound_fracture','开放性骨折'},{'tendon_bruised','肌腱挫伤'},{'tendon_strained','肌腱拉伤'},
        {'tendon_torn','肌腱撕裂'},{'ligament_bruised','韧带挫伤'},{'ligament_sprained','韧带扭伤'},
        {'ligament_torn','韧带撕裂'},{'motor_nerve_severed','运动神经断裂'},
        {'sensory_nerve_severed','感觉神经断裂'},{'major_artery','大动脉受损'},{'artery','动脉受损'},
        {'scar_cut','切伤疤痕'},{'scar_smashed','挤压疤痕'}},
    wound_flags={{'severed_part','部位断离'},{'infection','感染'},{'stuck_weapon','异物嵌入'},
        {'popped_out','组织脱出'},{'sutured','已缝合'}},
    effects={Bruise='挫伤', Pain='疼痛', Paralysis='麻痹', Numbness='麻木', Swelling='肿胀',
        Bleeding='出血', Necrosis='坏死', Blister='起疱'},
    signs={{'bleeding','出血'},{'pain','疼痛'},{'nausea','恶心'},{'dizziness','眩晕'},
        {'paralysis','麻痹'},{'numbness','麻木'},{'swelling','肿胀'},{'impaired','功能受损'},{'fever','发热'}},
    holds={LatchedOn='咬住', Grab='抓握', JointLock='关节锁定', Choke='扼颈'},
}

function health.part(unit,id)
    local parts=unit and unit.body.body_plan.body_parts
    return parts and id>=0 and id<#parts and parts[id] or nil
end

function health.part_name(part)
    if not part then return end
    local name=#part.name_singular>0 and part.name_singular[0]
    return model_parts[part.token] or health.part_names[part.token] or (name and dfhack.df2utf(name.value))
end

function health.wound(unit,wound)
    local result={id=wound.id,parts={},effects={}}
    local affected,seen_effects={},{}
    local bleeding=false
    local function effect(name)
        if name and not seen_effects[name] then
            result.effects[#result.effects+1]=name
            seen_effects[name]=true
        end
    end
    for _,entry in ipairs(health.wound_flags) do
        if wound.flags[entry[1]] then effect(entry[2]) end
    end
    for _,entry in ipairs({{wound.pain,'疼痛'},{wound.nausea,'恶心'},{wound.dizziness,'眩晕'},
        {wound.paralysis,'麻痹'},{wound.numbness,'麻木'},{wound.fever,'发热'}}) do
        if entry[1]>0 then effect(entry[2]) end
    end
    for _,layer in ipairs(wound.parts) do
        local id=layer.body_part_id
        local part=health.part(unit,id)
        local entry=affected[id]
        if not entry then
            local status=part and unit.body.components.body_part_status[id]
            entry={name=health.part_name(part) or '未知部位',layers={},missing=status and status.missing or false}
            affected[id]=entry
            result.parts[#result.parts+1]=entry
        end
        local tissue=part and layer.layer_idx>=0 and layer.layer_idx<#part.layers and part.layers[layer.layer_idx]
        local tissue_name=tissue and tissue.layer_name
        local info={tissue=tissue_name and (health.tissue_names[tissue_name] or dfhack.df2utf(tissue_name)),effects={}}
        local known={}
        local function sign(label)
            if label and not known[label] then
                info.effects[#info.effects+1]=label
                known[label]=true
            end
        end
        for _,flag in ipairs(health.damage) do
            if layer.flags1[flag[1]] then sign(flag[2]) end
        end
        for _,effect_id in ipairs(layer.effect_type) do
            local key=df.wound_effect_type[effect_id]
            sign(key and (health.effects[key] or key))
        end
        for _,field in ipairs(health.signs) do
            if field[1]~='fever' and (layer[field[1]] or 0)>0 then sign(field[2]) end
        end
        if layer.bleeding>0 then bleeding=true end
        entry.layers[#entry.layers+1]=info
    end
    if bleeding then effect('出血') end
    return result,bleeding
end

function health.hold(unit,entry)
    local other=df.unit.find(entry.unit)
    local self_part=health.part_name(health.part(unit,entry.self_bp))
    local other_part=health.part_name(health.part(other,entry.other_bp))
    local self_item=entry.item1>=0 and df.item.find(entry.item1)
    local other_item=entry.item2>=0 and df.item.find(entry.item2)
    local state=df.wrestle_state_type[entry.state]
    return {
        partner=other and dfhack.df2utf(dfhack.units.getReadableName(other)) or '未知对象',
        self_part=self_item and dfhack.df2utf(dfhack.items.getReadableDescription(self_item)) or self_part,
        other_part=other_item and dfhack.df2utf(dfhack.items.getReadableDescription(other_item)) or other_part,
        state=health.holds[state] or '擒抱',
        direction=entry.advantage>0 and 'outgoing' or entry.advantage<0 and 'incoming' or 'mutual',
    }
end

function health.read(unit)
    local status=unit.status2
    local counters,counters2=unit.counters,unit.counters2
    local result={grounded=unit.flags1.on_ground,wounds={},holds={},conditions={},
        stance={count=status.limbs_stand_count,max=status.limbs_stand_max},
        grasp={count=status.limbs_grasp_count,max=status.limbs_grasp_max}}
    for _,wound in ipairs(unit.body.wounds) do
        local row,bleeding=health.wound(unit,wound)
        result.wounds[#result.wounds+1]=row
        if bleeding then result.bleeding=true end
    end
    for _,entry in ipairs(unit.status.wrestle_items) do
        if entry then result.holds[#result.holds+1]=health.hold(unit,entry) end
    end
    local conditions={{result.bleeding,'正在出血'},{counters.stunned>0,'眩晕'},
        {counters.unconscious>0,'昏迷'},{counters.winded>0,'喘不过气'},{counters.suffocation>0,'窒息'},
        {counters.webbed>0,'蛛网束缚'},{counters.pain>0,'疼痛'},{counters.nausea>0,'恶心'},
        {counters.dizziness>0,'头晕'},{counters2.paralysis>0,'麻痹'},{counters2.numbness>0,'麻木'},
        {counters2.fever>0,'发热'}}
    for _,entry in ipairs(conditions) do
        if entry[1] then result.conditions[#result.conditions+1]=entry[2] end
    end
    return result
end

local function profile_status(unit)
    local soul=unit.status.current_soul
    local profile={name=dfhack.df2utf(dfhack.units.getReadableName(unit)),
        race=dfhack.units.getRaceName(unit),age=math.floor(dfhack.units.getAge(unit)),
        physical={},mental={},skills={},health=health.read(unit)}
    for id,name in ipairs(df.physical_attribute_type) do
        if id>=0 then profile.physical[name]=dfhack.units.getPhysicalAttrValue(unit,id) end
    end
    if soul then
        for id,name in ipairs(df.mental_attribute_type) do
            if id>=0 then profile.mental[name]=dfhack.units.getMentalAttrValue(unit,id) end
        end
        for _,skill in ipairs(soul.skills) do
            if skill.id>=0 and (skill.rating>0 or skill.experience>0) then
                local name=df.job_skill[skill.id]
                local attrs=df.job_skill.attrs[skill.id]
                local rank=df.skill_rating.attrs[skill.rating]
                if name then
                    profile.skills[#profile.skills+1]={key=name,label=attrs and attrs.caption or name,
                        rating=skill.rating,rank=rank and rank.caption or nil,experience=skill.experience,
                        effective=dfhack.units.getEffectiveSkill(unit,skill.id)}
                end
            end
        end
        table.sort(profile.skills,function(a,b)
            if a.rating~=b.rating then return a.rating>b.rating end
            if a.experience~=b.experience then return a.experience>b.experience end
            return a.key<b.key
        end)
    end
    return profile
end

local food_types={FOOD=true,MEAT=true,FISH=true,FISH_RAW=true,CHEESE=true,EGG=true,
    PLANT_GROWTH=true,PLANT=true,SEEDS=true,GLOB=true}
local function read_survival()
    local inventory=df.global.game.main_interface.adventure.inventory
    local rows,palette={},{}
    for slot,option in ipairs(inventory.option_current) do
        if df.adventure_option_eat_drink_itemst:is_instance(option) and option.item then
            local item=option.item
            local visual=item_visual(item,palette)
            local kind=visual.kind
            local action=(kind=='DRINK' or kind=='LIQUID_MISC') and 'drink' or food_types[kind] and 'eat'
            if action and not item.flags.hidden and not item.flags.removed then
                local container=dfhack.items.getContainer(item)
                rows[#rows+1]={action=action,slot=slot,label=dfhack.df2utf(dfhack.items.getReadableDescription(item)),
                    detail=item.flags.rotten and '已腐败' or nil,
                    instruction=item.flags.rotten, item={id=item.id,kind=kind,subtype=visual.subtype,
                    material=palette[visual.material],quantity=visual.quantity,quality=item:getQuality(),wear=item:getWear(),
                    container=container and dfhack.df2utf(dfhack.items.getReadableDescription(container)) or nil}}
            end
        end
    end
    local player=dfhack.world.getAdventurer()
    local state=menu_state('survival',rows,'survival:'..json.encode(rows),false,0)
    state.title='生存补给'
    if player then state.needs=survival_status(player) end
    return state
end

local function read_inventory_detail()
    local sheet = df.global.game.main_interface.view_sheets
    local item = df.item.find(sheet.active_id)
    local info,rows
    if item then
        info,rows=item_sheet.read(item)
    end
    rows=rows or {}
    local state = menu_state('inventory_detail',rows,
        'inventory_detail:'..sheet.active_id..':'..json.encode({info or {},rows}),false,0)
    if info then state.title,state.item_detail=info.title,info end
    return state
end

function actions.read_unit_detail()
    local id=df.global.game.main_interface.view_sheets.active_id
    local unit=df.unit.find(id)
    local player=dfhack.world.getAdventurer()
    local rows={}
    if unit then
        local race=dfhack.units.getRaceName(unit)
        rows[1]={label='种族', detail=senses.races[race:upper()] or race, instruction=true}
        if unit.flags1.on_ground then rows[2]={label='当前姿态',detail='倒地',instruction=true} end
    end
    local state=menu_state('unit_detail',rows,'unit_detail:'..id..':'..json.encode(rows),false,0)
    state.title=unit and dfhack.df2utf(dfhack.units.getReadableName(unit)) or '生物详情'
    if unit and unit==player then
        state.profile=profile_status(unit)
        state.needs=survival_status(unit)
    end
    return state
end

local trade_replies = {
    Trade='交易完成',
    ICannotAfford='对方付不起这笔报价',YouCannotAfford='你的报价不足以完成交易',
    NoGoods='暂无可交易物品',NoMoreTradeHaggleFailure='对方拒绝继续议价',
    CounterOffer='对方提出了还价',Haggle='对方希望议价'
}

local function read_barter()
    local native=df.global.game.main_interface.adventure.barter
    local merchant=native.merchant
    local title=merchant and dfhack.df2utf(dfhack.units.getReadableName(merchant)) or '交易'
    local rows,palette={},{}
    local talk=df.talk_line_type[native.talkline]
    local signature={'barter',merchant and merchant.id or -1,tostring(native.personal),tostring(native.demand_only),talk or ''}
    local has_offer=false
    for side=0,1 do
        local flags_by_slot,amounts=native.goodflag[side],native.good_amount[side]
        for slot,item in ipairs(native.good[side]) do
            local flags=slot<#flags_by_slot and flags_by_slot[slot]
            if item and flags then
                local visual=item_visual(item,palette)
                local container=dfhack.items.getContainer(item)
                local maximum=item:getStackSize()
                local amount=slot<#amounts and amounts[slot] or 0
                local selected=flags.selected and (amount>0 and amount or maximum) or 0
                local label=dfhack.df2utf(dfhack.items.getReadableDescription(item))
                if maximum>1 then label=label:gsub('%s*%[%d+%]$','') end
                local detail=container and dfhack.df2utf(dfhack.items.getReadableDescription(container)) or nil
                rows[#rows+1]={action='item',side=side,slot=slot,amount=selected,max=maximum,
                    label=label,detail=detail,item={id=item.id,kind=visual.kind,subtype=visual.subtype,
                        quantity=maximum,quality=item:getQuality(),wear=item:getWear(),container=detail,
                        material=palette[visual.material]}}
                signature[#signature+1]=table.concat({side,slot,item.id,maximum,selected,label,detail or '',
                    item:getQuality(),item:getWear(),visual.material or ''},':')
                has_offer=has_offer or selected>0
            end
        end
        local maximum=native.max_currency[side]
        local amount=native.currency_trade[side]
        if maximum>0 or amount>0 then
            rows[#rows+1]={action='currency',side=side,amount=amount,max=maximum,
                label=side==0 and '希望收取货币' or '愿意支付货币'}
            has_offer=has_offer or amount>0
            signature[#signature+1]=table.concat({'currency',side,maximum,amount},':')
        end
    end
    rows[#rows+1]={action='submit',label='提交报价',instruction=not has_offer or native.buildlists~=0}
    signature[#signature+1]=tostring(native.buildlists)
    local state=menu_state('barter',rows,table.concat(signature,'\n'),false,0)
    state.title=title
    state.personal=native.personal
    state.demand_only=native.demand_only
    state.reply=trade_replies[talk]
    return state
end

local combat_phases = {
    UNIT_CHOICE={'选择目标','scroll_position_unit_choice'},
    CONFIRM={'确认目标'},
    MOVE_CHOICE={'选择战斗动作','scroll_position_move_choice'},
    AIM_TARGET={'瞄准部位','scroll_position_aim_target'},
    AIM_ATTACK={'选择出手方式','scroll_position_aim_attack',true},
    PARRY_CHOICE={'选择招架','scroll_position_cl',true},
    BLOCK_CHOICE={'选择格挡','scroll_position_cl',true},
    DODGE_CHOICE={'选择闪避方向','scroll_position_cl',true},
    WRESTLE_GRASP={'选择擒抱部位','scroll_position_wrestle'},
    WRESTLE_MOVE={'选择擒抱动作','scroll_position_cl',true}
}
local combat_moves = {
    STRIKE={'攻击','选择命中部位和出手方式'},WRESTLE={'擒抱','选择抓握或摔技'},
    PARRY={'招架','用武器招架来袭动作'},BLOCK={'格挡','选择用于格挡的装备'},
    DODGE_AWAY={'闪避','选择闪避方向'}
}
local combat_parts = {
    ['head']='头部',['neck']='颈部',['upper body']='上身',['lower body']='下身',
    ['left upper arm']='左上臂',['right upper arm']='右上臂',['left lower arm']='左前臂',
    ['right lower arm']='右前臂',['left hand']='左手',['right hand']='右手',
    ['left upper leg']='左大腿',['right upper leg']='右大腿',['left lower leg']='左小腿',
    ['right lower leg']='右小腿',['left foot']='左脚',['right foot']='右脚'
}
local shot_difficulty = {
    ['easier shot']='easy',['easy shot']='easy',['normal shot']='normal',
    ['tricky shot']='hard',['difficult shot']='hard',['impossible shot']='impossible',
}

local function body_options(unit,model)
    local by_name, labels = {}, {}
    for _,part in pairs(aim_parts(unit,model)) do
        local raw = unit.body.body_plan.body_parts[part.id]
        if #raw.name_singular > 0 then
            by_name[raw.name_singular[0].value:lower()] = part.id
            by_name[part.label] = part.id
            labels[part.id] = part.label
        end
    end
    return by_name,labels
end

local function on_body_page(task,is_shot)
    local page = screen_shortcuts(75,85,true,is_shot)
    for index,text in ipairs(page) do
        local label, detail = text:match('^(.-)%s%s%s+(.+)$')
        local id = task.by_name[(label or text):lower()]
        if id then
            if task.part == id then return index, page end
            if is_shot then
                local difficulty = detail and shot_difficulty[detail:lower():match('^%a+ shot')]
                task.difficulties[tostring(id)] = difficulty or 'unknown'
            end
        end
    end
    return nil,page
end

local function next_body_page(task,page,interface)
    if #page == 0 then return false end
    local signature = table.concat(page,'\n')
    if signature == task.page then return false end
    task.page = signature
    interface.scroll_position_aim_target = interface.scroll_position_aim_target+#page
    return true
end
local combat_modifiers = {
    {'quick','QUICK_ATTACK','快速','加快出手和恢复，降低威力'},
    {'heavy','HEAVY_ATTACK','重击','出手和恢复更慢，威力更高'},
    {'wild','WILD_ATTACK','猛攻','快速出手，恢复慢且更难命中'},
    {'precise','PRECISE_ATTACK','精准','出手更慢，准确度更高'},
    {'charge','CHARGE_ATTACK','冲锋','朝目标移动并攻击'},
    {'multi','MULTI_ATTACK','连击','继续选择另一项同时行动'}
}
local combat_verbs = {
    hack='劈砍',slash='挥砍',stab='刺击',strike='打击',slap='拍击',punch='拳击',kick='踢击',
    bite='撕咬',scratch='抓挠',gore='顶撞',flat='刀面',pommel='剑柄'
}
local combat_descriptions = {
    ['Normal strike']='常规命中难度',['Tricky strike']='较难命中',['Difficult strike']='难命中',
    ['Easy strike']='容易命中',['Easier strike']='较易命中',['fairly solid']='命中较扎实',
    ['Tricky Slow']='出手慢，较难命中',
    ['square']='正面命中',['very square']='命中很扎实',
    ["can't quite connect"]='难以接触',["can't land squarely"]='难以正面命中'
}

local function combat_detail(detail)
    if not detail then return end
    local difficulty,contact = detail:match('^(.-), (.+)$')
    if not difficulty then return detail end
    return (combat_descriptions[difficulty] or difficulty)..' · '..(combat_descriptions[contact] or contact)
end

local function recent_combat_reports()
    local messages = {}
    if not combat_report_until or os.time() > combat_report_until or not dfhack.isMapLoaded() then return messages end
    local reports = df.global.world.status.reports
    for index=math.max(0,#reports-5),#reports-1 do
        local entry = reports[index]
        if entry.id > combat_report_start and entry.text ~= '' then
            messages[#messages+1] = {id=entry.id,text=dfhack.df2utf(entry.text)}
        end
    end
    return messages
end

local function combat_opponent(attack,mode)
    if mode == 'CONFIRM' then return attack.confirm_unit end
    if mode ~= 'UNIT_CHOICE' and mode ~= 'NONE' then return attack.attack_unit end
end

local function ranged_weapon(unit)
    for _,entry in ipairs(unit.inventory) do
        local item=entry.item
        if entry.mode == df.inv_item_role_type.Weapon and item and item:getType() == df.item_type.WEAPON then
            local def=dfhack.items.getSubtypeDef(item:getType(),item:getSubtype())
            if def and def.ranged_ammo ~= '' then return item,def.ranged_ammo,entry.body_part_id end
        end
    end
end

local function compatible_ammo(item,ammo_class)
    if item and item:getType() == df.item_type.AMMO then
        local def=dfhack.items.getSubtypeDef(item:getType(),item:getSubtype())
        return def and def.ammo_class == ammo_class
    end
end

local function ranged_action(unit,weapon_id,shooting)
    for _,action in ipairs(unit.actions) do
        if action.type == df.unit_action_type.LoadRangedWeapon then
            local ranged=action.data.loadrangedweapon
            if ranged.shooter_itid == weapon_id and ranged.flags.then_shoot == shooting then return ranged end
        end
    end
end

local function shot_pending(unit,weapon_id)
    if ranged_action(unit,weapon_id,true) then return true end
    for _,action in ipairs(unit.actions) do
        if action.type==df.unit_action_type.ShootRangedWeapon
            and action.data.shootrangedweapon.shooter_itid==weapon_id then return true end
    end
    return false
end

local reload_task, shot_task, ranged_preview
local function ranged_status(unit)
    local weapon,ammo_class=ranged_weapon(unit)
    if not weapon then return end
    local result={id=weapon.id,name=dfhack.df2utf(dfhack.items.getReadableDescription(weapon)),reserve=0,loaded=false}
    for _,ammo in ipairs(dfhack.items.getContainedItems(weapon)) do
        if compatible_ammo(ammo,ammo_class) then result.loaded=true; break end
    end
    local function count_reserve(item)
        if compatible_ammo(item,ammo_class) then return item:getStackSize() end
        local count=0
        for _,child in ipairs(dfhack.items.getContainedItems(item)) do count=count+count_reserve(child) end
        return count
    end
    for _,entry in ipairs(unit.inventory) do
        local item=entry.item
        if entry.mode == df.inv_item_role_type.Nocked and compatible_ammo(item,ammo_class) then
            result.loaded=true
        elseif item and item.id ~= weapon.id then
            result.reserve=result.reserve+count_reserve(item)
        end
    end
    local load=ranged_action(unit,weapon.id,false)
    result.loading=load ~= nil
    result.shooting=shot_pending(unit,weapon.id)
    result.auto_reload=reload_task~=nil and reload_task.unit==unit.id and reload_task.weapon==weapon.id
    if load and result.auto_reload then
        local remaining=math.max(0,load.movewait)
        reload_task.total=math.max(reload_task.total or 1,remaining)
        result.reload_progress=math.max(0,math.min(1,1-remaining/reload_task.total))
    end
    return result,weapon
end

local function reload_ranged(unit)
    local status,weapon=ranged_status(unit)
    if not weapon then return 'ranged_no_weapon' end
    if status.loaded and not status.shooting then return 'ranged_loaded' end
    if status.auto_reload then return 'ranged_loading' end
    if not status.loading and not status.shooting and status.reserve==0 then return 'ranged_no_ammo' end
    reload_task={unit=unit.id,weapon=weapon.id,until_time=os.time()+25,
        attempts=0,next_attempt=0,seen=status.loading}
    return 'ranged_loading'
end

local function advance_reload(unit,screen,kind)
    if not reload_task then return end
    if os.time() > reload_task.until_time or (kind and kind ~= 'options' and kind ~= 'combat_report') then
        reload_task=nil
        return 'ranged_reload_paused'
    end
    if not unit or not screen then return end
    local weapon,_,hand_id=ranged_weapon(unit)
    if unit.id ~= reload_task.unit or not weapon or weapon.id ~= reload_task.weapon then
        reload_task=nil
        return 'ranged_reload_paused'
    end
    local load=ranged_action(unit,weapon.id,false)
    local taking_input=df.global.adventure.player_control_state == df.adventure_game_loop_type.TAKING_INPUT
    local announcements=df.global.world.status.temp_flag
    if not load then
        local status=ranged_status(unit)
        if status.loaded and not status.shooting then
            reload_task=nil
            return 'ranged_loaded'
        end
        if not taking_input then return end
        if status.shooting then
            gui.simulateInput(screen,'A_SHORT_WAIT')
            return
        end
        if status.reserve==0 then
            reload_task=nil
            return 'ranged_no_ammo'
        end
        if reload_task.seen then
            reload_task=nil
            return 'ranged_reload_unavailable'
        end
        if announcements.adv_showing_announcements and not announcements.adv_have_more and not reload_task.dismissed_report then
            reload_task.dismissed_report=true
            gui.simulateInput(screen,'SELECT')
            return
        end
        local now=dfhack.getTickCount()
        if now < reload_task.next_attempt then return end
        if reload_task.attempts >= 6 then
            reload_task=nil
            for _,entry in ipairs(unit.inventory) do
                if hand_id >= 0 and entry.body_part_id == hand_id and entry.mode == df.inv_item_role_type.Weapon
                    and entry.item and entry.item.id ~= weapon.id and entry.item:getType() == df.item_type.WEAPON then
                    return 'ranged_reload_shared_hand'
                end
            end
            return 'ranged_reload_unavailable'
        end
        reload_task.attempts=reload_task.attempts+1
        reload_task.next_attempt=now+250
        gui.simulateInput(screen,'A_NOCK')
        return
    end
    reload_task.seen=true
    reload_task.total=math.max(reload_task.total or 1,load.movewait)
    if taking_input then
        gui.simulateInput(screen,'A_SHORT_WAIT')
    end
end

local function can_aim_at(unit,pos,target_id,allow_self)
    local p=unit.pos
    if math.abs(pos.x-p.x)>15 or math.abs(pos.y-p.y)>15 or pos.z<p.z-3 or pos.z>p.z+4
        or (not allow_self and pos.x == p.x and pos.y == p.y and pos.z == p.z)
        or not dfhack.maps.isTileVisible(pos) then return false end
    if not target_id then return true end
    local target=df.unit.find(target_id)
    return creature(target,unit) and pos.x == target.pos.x and pos.y == target.pos.y and pos.z == target.pos.z
end

function actions.begin_target(revision,mode,pos,target_id)
    local ad=df.global.game.main_interface.adventure
    local actual,native,_,item=actions.target(ad)
    local player=dfhack.world.getAdventurer()
    local ability_context=actual=='ability' and native.context or -1
    if not player or mode~=actual or not menu or menu.kind~='world_target' or menu.revision~=revision
        or menu.subject_id~=(item and item.id or ability_context)
        or not can_aim_at(player,pos,target_id,mode=='ability') then return 'target_unavailable' end
    actions.target_pending={mode=mode,pos=pos,target=target_id,item=item and item.id,
        unit=player.id,turn=df.global.adventure.total_move,context=ability_context}
    native.cursor:assign(pos)
    return 'target_pending'
end

function actions.confirm_target(screen,kind)
    local task=actions.target_pending
    actions.target_pending=nil
    local ad=df.global.game.main_interface.adventure
    local mode,native,_,item=actions.target(ad)
    local player=dfhack.world.getAdventurer()
    if kind~='world_target' or not player or player.id~=task.unit or task.mode~=mode
        or (item and item.id)~=task.item or (mode=='ability' and native.context or -1)~=task.context
        or df.global.adventure.total_move~=task.turn
        or not can_aim_at(player,task.pos,task.target,mode=='ability') then return 'target_unavailable' end
    native.cursor:assign(task.pos)
    if mode=='throw' then
        native.target_unit=nil
        for _,candidate in ipairs(native.projectile_target_list) do
            if candidate.unit_id==task.target then
                native.target_unit=df.unit.find(task.target)
                break
            end
        end
    end
    gui.simulateInput(screen,'SELECT')
    actions.target_step=(actions.target_step or 0)+1
    return 'target_selected'
end

local function open_shot(unit,screen,args,preview)
    local x,y,z,target,part=args:match('^(%d+) (%d+) (%d+) (%d+) (%d+)$')
    if not x then x,y,z,target=args:match('^(%d+) (%d+) (%d+) (%d+)$') end
    if not x then x,y,z=args:match('^(%d+) (%d+) (%d+)$') end
    if not x then return 'ranged_target_gone' end
    local pos=xyz2pos(tonumber(x),tonumber(y),tonumber(z))
    target,part=tonumber(target),tonumber(part)
    if not can_aim_at(unit,pos,target) then return 'ranged_target_gone' end
    local status,weapon=ranged_status(unit)
    if not weapon then return 'ranged_no_weapon' end
    if not status.loaded then return 'ranged_not_loaded' end
    local by_name,labels
    if part or preview then
        local other=target and df.unit.find(target)
        if not other then return 'ranged_target_gone' end
        local raw=df.global.world.raws.creatures.all[other.race]
        local caste=raw and raw.caste[other.caste]
        by_name,labels=body_options(other,caste and not caste.flags.CAN_SPEAK and 'animal' or 'person')
        if part and not labels[part] then return 'ranged_part_unavailable' end
    end
    gui.simulateInput(screen,'A_SHOOT')
    local aim=df.global.game.main_interface.adventure.aim_projectile
    if not aim.open then return 'ranged_unavailable' end
    shot_task={unit=unit.id,weapon=weapon.id,pos=pos,target=target,ticks=0,part=part,preview=preview,
        by_name=by_name,labels=labels,difficulties={},origin={unit.pos.x,unit.pos.y,unit.pos.z},
        turn=df.global.adventure.total_move}
    return 'ranged_shooting'
end

local function shot_result(result)
    local reports=df.global.world.status.reports
    combat_report_start=#reports>0 and reports[#reports-1].id or -1
    combat_report_until=os.time()+9
    return result
end

local function remember_ranged_options(task)
    ranged_preview={target=task.target,weapon=task.weapon,turn=task.turn,origin=task.origin,
        pos={task.pos.x,task.pos.y,task.pos.z},parts=task.difficulties, fallback=task.fallback or 'unavailable'}
end

local function advance_shot()
    local adventure=df.global.game.main_interface.adventure
    local aim,options=adventure.aim_projectile,adventure.option_list
    local screen=dfhack.gui.getCurViewscreen(true)
    local task=shot_task
    if not aim.open or not df.viewscreen_dungeonmodest:is_instance(screen) or #df.global.world.status.popups>0 then
        return 'ranged_unavailable'
    end
    local function abandon(result)
        if task.preview or (task.target and (result=='ranged_part_unavailable' or result=='ranged_target_unavailable')) then
            remember_ranged_options(task)
            if task.preview then result='ranged_previewed' end
        end
        for _=1,3 do if aim.open then gui.simulateInput(screen,'LEAVESCREEN') end end
        return result
    end
    local unit=dfhack.world.getAdventurer()
    if not unit or unit.id~=task.unit or not can_aim_at(unit,task.pos,task.target) then
        return abandon('ranged_target_gone')
    end
    if aim.show_no_prepped_ammo_warning or not aim.shooter_it or aim.shooter_it.id~=task.weapon then
        return abandon('ranged_not_loaded')
    end
    task.ticks=task.ticks+1
    if task.ticks>20 then return abandon(task.part and 'ranged_part_unavailable' or 'ranged_unavailable') end
    if not task.cursor_set then
        aim.target_unit=nil
        for _,candidate in ipairs(aim.projectile_target_list) do
            if candidate.unit_id == task.target then
                aim.target_unit=df.unit.find(task.target)
                break
            end
        end
        aim.cursor:assign(task.pos)
        task.cursor_set=true
        return
    end
    if task.careful then
        if not aim.aiming_carefully or not aim.target_unit or aim.target_unit.id~=task.target then
            return abandon('ranged_part_unavailable')
        end
        local index,page=on_body_page(task,true)
        if #page==0 then return end
        if index then
            local result=shot_result('ranged_part_fired')
            gui.simulateInput(screen,'OPTION'..index)
            if aim.open then return abandon('ranged_part_unavailable') end
            return result
        end
        local complete=task.preview
        if complete then
            for id in pairs(task.labels) do
                if not task.difficulties[tostring(id)] then complete=false; break end
            end
        end
        if complete or not next_body_page(task,page,aim) then return abandon('ranged_part_unavailable') end
        return
    end
    if not options.open then
        if task.ticks>6 then return abandon('ranged_unavailable') end
        gui.simulateInput(screen,'SELECT')
        return
    end
    local careful,normal,tile
    for slot=0,#options.option-1 do
        local option=options.option[slot]
        local is_tile=df.adventure_movement_shoot_tilest:is_instance(option)
        local is_unit=df.adventure_movement_shoot_creaturest:is_instance(option)
        if (is_tile or is_unit) and option.weapon and option.weapon.id==task.weapon
            and option.dest.x==task.pos.x and option.dest.y==task.pos.y and option.dest.z==task.pos.z then
            if is_unit and option.target==task.target then
                if option.aim_carefully then careful=slot else normal=slot end
            end
            if is_tile then tile=slot end
        end
    end
    task.fallback=normal and 'normal' or tile and 'tile' or 'unavailable'
    local use_careful=(task.part or task.preview) and careful
    if task.preview and not use_careful then return abandon('ranged_previewed') end
    local slot=use_careful or (task.target and normal) or (not task.target and tile)
    if not slot then return abandon(task.target and 'ranged_target_unavailable' or 'ranged_unavailable') end
    local count=math.min(#screen_shortcuts(64,64),#options.option)
    if count==0 then return end
    local offset=math.min(slot,#options.option-count)
    options.scroll_position=offset
    local key='OPTION'..(slot-offset+1)
    if use_careful then
        gui.simulateInput(screen,key)
        task.careful=true
        return
    end
    local result=shot_result(task.part and 'ranged_normal_fired' or 'ranged_fired')
    gui.simulateInput(screen,key)
    if aim.open then return abandon('ranged_unavailable') end
    return result
end

local function read_combat()
    local attack = df.global.game.main_interface.adventure.attack
    local mode = df.adventure_interface_attack_mode_type[attack.mode] or 'NONE'
    local phase = combat_phases[mode] or {'战斗'}
    local opponent = combat_opponent(attack,mode)
    local name = opponent and dfhack.df2utf(dfhack.units.getReadableName(opponent)) or '近身战斗'
    local rows,signatures = {},{'combat',mode,name,opponent and opponent.id or -1}
    local window = screen_shortcuts(64,64,true)
    local offset = phase[2] and attack[phase[2]] or 0
    if mode == 'CONFIRM' then
        rows[1] = {label='继续选择动作',detail='游戏要求确认目标。',key='A_ATTACK_CONFIRM'}
    else
        local choices = mode == 'UNIT_CHOICE' and attack.unit_choice or mode == 'MOVE_CHOICE' and attack.move_choice
        if choices then offset = math.max(0,math.min(offset,#choices-#window)) end
        for index,text in ipairs(window) do
            if choices and offset+index > #choices then break end
            local label,detail = text:match('^(.-)%s%s%s+(.+)$')
            label,detail = label or text, detail and detail:gsub('%s+[+-]$','') or nil
            local slot = offset+index-1
            if mode == 'UNIT_CHOICE' then
                label = dfhack.units.getReadableName(choices[slot])
            elseif mode == 'MOVE_CHOICE' then
                local action = combat_moves[df.attack_move_choice_type[choices[slot]]]
                if action then label,detail = action[1],action[2] end
            elseif mode == 'AIM_TARGET' then
                label = combat_parts[label:lower()] or label
                detail = combat_detail(detail)
            elseif mode == 'AIM_ATTACK' then
                label = label:gsub('([^/]+)',function(part) return combat_verbs[part] or combat_parts[part] or part end)
                    :gsub('/', ' · ')
                detail = combat_detail(detail)
            end
            local row = {label=utf8.len(label) and label or dfhack.df2utf(label),key='OPTION'..index,
                detail=detail and (utf8.len(detail) and detail or dfhack.df2utf(detail)),confirm=phase[3]}
            rows[#rows+1] = row
            signatures[#signatures+1] = tostring(slot)..':'..row.label..':'..(row.detail or '')
        end
    end
    if mode == 'AIM_ATTACK' and #rows > 0 then
        for _,mod in ipairs(combat_modifiers) do
            local active = attack.aim_attack_flag[mod[1]]
            rows[#rows+1] = {key=mod[2],label=mod[3],detail=mod[4],modifier=true,active=active}
            signatures[#signatures+1] = mod[1]..':'..tostring(active)
        end
    end
    local subtitle = phase[1]
    if combat_part and not combat_part.selecting and opponent and opponent.id == combat_part.target
        and (mode == 'CONFIRM' or mode == 'MOVE_CHOICE') then
        subtitle=subtitle..' · 预选'..combat_part.labels[combat_part.part]
    end
    if mode == 'AIM_ATTACK' and opponent and #attack.custom_combat.aim_mod > 0 then
        local target_bp = attack.custom_combat.aim_mod[0].target_bp
        local parts = opponent.body.body_plan.body_parts
        if target_bp >= 0 and target_bp < #parts and #parts[target_bp].name_singular > 0 then
            local part = parts[target_bp].name_singular[0].value
            subtitle = subtitle..' · '..(combat_parts[part:lower()] or dfhack.df2utf(part))
        end
    end
    signatures[#signatures+1] = subtitle
    local paged = phase[2] and (mode == 'AIM_TARGET' or #window >= 10 or offset > 0)
    local state = menu_state('combat',rows,table.concat(signatures,'\n'),paged and #window > 0,offset)
    state.title,state.phase,state.mode = name,subtitle,mode
    return state,offset,#window
end

local function read_menu(kind,screen)
    if kind=='game_menu' then
        local options=df.global.game.main_interface.options
        local names={SAVE_AND_QUIT='保存并退出',SAVE_AND_CONTINUE='保存并继续',RETIRE_ADVENTURER='退休冒险者',
            QUIT_WITHOUT_SAVING='退出且不保存',SETTINGS='游戏设置'}
        local rows={}
        for _,key in ipairs(options.option) do
            local label=names[df.main_menu_option_type[key]]
            if label then rows[#rows+1]={label=label,instruction=true} end
        end
        local state=menu_state(kind,rows,'game_menu:'..options.context..':'..json.encode(rows),false,0)
        state.title='暂停'
        return state
    end
    if kind=='world_target' then return actions.read_target() end
    if kind=='throw_options' then return actions.read_throw_choices() end
    if kind=='tile_options' then return actions.read_tile_context() end
    if kind=='native_action' then return actions.read() end
    if kind=='field_rest' then return actions.read_rest() end
    if kind=='travel' or kind=='travel_plan' then return travel.read(kind) end
    if kind=='journal' then return read_journal(screen) end
    if kind=='survival' then return read_survival() end
    if kind=='storage' then return read_storage() end
    if kind=='world_object' or kind=='object_detail' or kind=='object_rest' then return object_menu(kind) end
    if kind == 'barter' then return read_barter() end
    if kind == 'inventory' then return read_inventory() end
    if kind == 'inventory_detail' then return read_inventory_detail() end
    if kind == 'unit_detail' then return actions.read_unit_detail() end
    if kind == 'combat' then return read_combat() end
    if kind == 'combat_report' then
        local rows,signatures = {},{'combat_report'}
        for _,entry in ipairs(recent_combat_reports()) do
            rows[#rows+1] = {label=entry.text,instruction=true}
            signatures[#signatures+1] = tostring(entry.id)
        end
        return menu_state(kind,rows,table.concat(signatures,':'),false,0)
    end
    if kind == 'adjacent_pickup' then
        local item = native_pickup_choice(pickup_choice.slot,pickup_choice.id)
        local label = dfhack.df2utf(dfhack.items.getReadableDescription(item))
        return menu_state(kind,{{label=label}},kind..':'..pickup_choice.id..':'..label,false,0)
    end
    if kind == 'popup' then
        local popup = df.global.world.status.popups[0]
        local text = popup.text:gsub('%[P%]', '\n\n'):gsub('%[B%]', '\n')
            :gsub('%[C:%d+:%d+:%d+%]', '')
        local label = utf8.len(text) and text or dfhack.df2utf(text)
        return menu_state(kind, {{label=label,instruction=true}}, tostring(popup)..':'..text, false, 0)
    end
    local w,h = dfhack.screen.getWindowSize()
    local left,right = w//5, math.min(w-1,w*4//5)
    local top = kind == 'conversation' and h//2 or 1
    local interface = df.global.game.main_interface.adventure
    local scrolling, scroll_position
    if kind == 'conversation' then
        local c = interface.conversation
        if c.selecting_conversation then
            scrolling, scroll_position = c.select_scrolling, c.select_scroll_position
        elseif c.selecting_tact then
            scrolling, scroll_position = c.tact_scrolling, c.tact_scroll_position
        else
            scrolling, scroll_position = c.choice_scrolling, c.choice_scroll_position
        end
    else
        local list = kind == 'identity' and interface.assume_identity or interface.option_list
        scrolling, scroll_position = list.scrolling, list.scroll_position
    end
    local rows, signatures = {}, {kind,tostring(scrolling),tostring(scroll_position)}
    for y=top,h-3 do
        local chars = {}
        for x=left,right do
            local tile = dfhack.screen.readTile(x,y)
            local ch = tile and tile.ch or 0
            chars[#chars+1] = string.char(ch >= 32 and ch ~= 127 and ch or 32)
        end
        local text = table.concat(chars)
        local offset = text:find('%S')
        while offset do
            local next_gap = text:find('   +',offset)
            local label = text:sub(offset,(next_gap or #text+1)-1):gsub('%s+$','')
            if label:find('%w%w%w') and not label:match('^FPS:')
                and not label:match('^%d+%s*%(%d+%)$')
                and label ~= 'Cancel' and label ~= 'Enter' then
                local shortcut = label:match('^([a-tA-T])[%s.)]+%S')
                local instruction = kind == 'conversation' and label:match('^Click a creature') ~= nil
                local x = left+offset-1
                local translated
                if kind == 'conversation' and shortcut then
                    local action=label:gsub('^[a-tA-T][%s.)]+','')
                    if action=='Trade' or action:match("^Let's trade[.!]?$") then translated='商店交易' end
                    if action:match('^Exchange, give, take or show personal items') then translated='交换个人物品' end
                    if action=='Greet listener' then translated='打招呼' end
                    if action:match('^Bypass greeting') then translated='跳过问候' end
                end
                if kind~='conversation' or interface.conversation.selecting_conversation or shortcut or instruction then
                    rows[#rows+1] = {label=translated or dfhack.df2utf(label), x=x, y=y, shortcut=shortcut, instruction=instruction}
                    signatures[#signatures+1] = kind=='conversation' and shortcut and (shortcut..':'..label) or
                        ('%d:%d:%s'):format(x,y,label)
                end
            end
            offset = next_gap and text:find('%S',next_gap)
        end
    end
    local signature = table.concat(signatures,'\n')
    return menu_state(kind,rows,signature,scrolling,scroll_position)
end

local function click_native(screen, x, y, precise)
    local gps = df.global.gps
    local old_x,old_y = gps.mouse_x,gps.mouse_y
    local old_pixel_x,old_pixel_y=gps.precise_mouse_x,gps.precise_mouse_y
    gps.mouse_x,gps.mouse_y = x,y
    if precise then
        gps.precise_mouse_x=x*gps.tile_pixel_x+gps.tile_pixel_x//2
        gps.precise_mouse_y=y*gps.tile_pixel_y+gps.tile_pixel_y//2
    end
    local ok, err
    if precise then ok,err=pcall(gui.simulateInput,screen,'_MOUSE_L','_MOUSE_L_DOWN')
    else ok,err=pcall(gui.simulateInput,screen,'_MOUSE_L') end
    gps.mouse_x,gps.mouse_y = old_x,old_y
    if precise then gps.precise_mouse_x,gps.precise_mouse_y=old_pixel_x,old_pixel_y end
    if not ok then error(err) end
end

local function trade_button()
    local w,h=dfhack.screen.getWindowSize()
    for y=h-3,h*3//4,-1 do
        local chars={}
        for x=0,w-1 do
            local tile=dfhack.screen.readTile(x,y)
            local ch=tile and tile.ch or 0
            chars[#chars+1]=string.char(ch>=32 and ch<=126 and ch or 32)
        end
        local line=table.concat(chars)
        for _,label in ipairs({'Trade','Demand'}) do
            local x=line:find('%f[%a]'..label..'%f[^%a]',w//3)
            if x and x<w*3//4 then return x-1,y end
        end
    end
end

local function recent_trade_reports()
    local result={}
    if not trade_report_until or os.time()>trade_report_until or not dfhack.isMapLoaded() then return result end
    local reports=df.global.world.status.reports
    for slot=math.max(0,#reports-12),#reports-1 do
        local report=reports[slot]
        if report.id>trade_report_start and (report.text:match('^You:') or
            trade_partner and report.text:find(trade_partner,1,true)) then
            result[#result+1]={id=report.id,text=dfhack.df2utf(report.text)}
        end
    end
    return result
end

local function visible_speech()
    if not dfhack.isMapLoaded() then return end
    local world=df.global.world.status
    local conversation=df.global.game.main_interface.adventure.conversation
    local report, text
    local function scan(announcements)
        for _,line in ipairs(announcements) do
            local parent=line.parent
            if parent and parent.type==df.announcement_type.REGULAR_CONVERSATION
                and (not report or parent.id>report.id) then
                report=parent
                text=line.str~='' and line.str or parent.text
            end
        end
    end
    if world.temp_flag.adv_showing_announcements then scan(world.adv_announcement) end
    if conversation.open then scan(conversation.adv_announcement) end
    if not text or text=='' then return end
    text=text:gsub('%[P%]', '\n\n'):gsub('%[B%]', '\n'):gsub('%[C:%d+:%d+:%d+%]', '')
    text=utf8.len(text) and text or dfhack.df2utf(text)
    local unit=df.unit.find(report.speaker_id)
    local player=dfhack.world.getAdventurer()
    local prefix,body=text:match('^([^:\n]+):%s*(.+)$')
    local own=unit~=nil and player~=nil and unit.id==player.id or prefix=='You'
    local name=own and '你' or prefix or (unit and dfhack.df2utf(dfhack.units.getReadableName(unit))) or '交谈'
    return {id=report.id,activity=report.activity_id,speaker=name,text=body or text,own=own}
end

local function contained_in(item,container)
    local parent=dfhack.items.getContainer(item)
    for _=1,32 do
        if not parent then return false end
        if parent==container then return true end
        parent=dfhack.items.getContainer(parent)
    end
    return false
end

local function apply_barter(screen,revision,index,amount)
    local current=read_barter()
    if current.revision~=revision or not index then return 'menu_changed' end
    if index==0 and not amount then
        gui.simulateInput(screen,'LEAVESCREEN')
        return 'menu_action'
    end
    local row=current.rows[index]
    if not row or row.instruction then return 'menu_changed' end
    local native=df.global.game.main_interface.adventure.barter
    if row.action=='submit' and not amount then
        local x,y=trade_button()
        if not x then return 'trade_submit_unavailable' end
        local reports=df.global.world.status.reports
        trade_report_start=#reports>0 and reports[#reports-1].id or -1
        trade_report_until=os.time()+22
        trade_partner=native.merchant and native.merchant.name.first_name
        if trade_partner=='' then trade_partner=nil end
        click_native(screen,x,y,true)
        return 'trade_submitted'
    end
    if row.action=='currency' then
        if not amount or amount<0 or amount>row.max then return 'menu_changed' end
        native.currency_trade[row.side]=amount
        return 'trade_updated'
    end
    if row.action~='item' then return 'menu_changed' end
    local items,flags,amounts=native.good[row.side],native.goodflag[row.side],native.good_amount[row.side]
    if row.slot>=#items or #items~=#flags or #items~=#amounts then return 'menu_changed' end
    local item=items[row.slot]
    if not item or item.id~=row.item.id or not flags[row.slot] then return 'menu_changed' end
    amount=amount or (row.amount>0 and 0 or row.max)
    if amount<0 or amount>row.max then return 'menu_changed' end
    if amount>0 then
        for slot,other in ipairs(items) do
            if slot~=row.slot and flags[slot].selected and (contained_in(other,item) or contained_in(item,other)) then
                flags[slot].selected=false
                amounts[slot]=0
            end
        end
    end
    flags[row.slot].selected=amount>0
    amounts[row.slot]=amount<row.max and amount or 0
    return 'trade_updated'
end

local function confirm_popup(screen)
    local w,h = dfhack.screen.getWindowSize()
    local left,right = w//3,w*2//3
    for y=h-2,h//3,-1 do
        local chars = {}
        for x=left,right do
            local tile = dfhack.screen.readTile(x,y)
            local ch = tile and tile.ch or 0
            chars[#chars+1] = string.char(ch >= 32 and ch < 127 and ch or 32)
        end
        local text = table.concat(chars)
        local index = text:match('^%s*()Okay%s*$') or text:match('^%s*()OK%s*$')
        if index then
            local popups = df.global.world.status.popups
            local before = #popups
            click_native(screen,left+index,y)
            if #popups < before then return 'menu_action' end
        end
    end
    return 'popup_confirm_unavailable'
end

local function select_inventory_slot(screen, slot, offset, count, last_offset)
    if count < 1 then return false end
    if slot < offset or slot >= offset+count then
        offset = math.min(slot,last_offset)
        df.global.game.main_interface.adventure.inventory.scroll_position = offset
    end
    gui.simulateInput(screen,'OPTION'..(slot-offset+1))
    return true
end

local consumption
local function choose_survival(screen,current,index)
    if index==0 then
        gui.simulateInput(screen,'LEAVESCREEN')
        return 'menu_action'
    end
    local row=current.rows[index]
    local player=dfhack.world.getAdventurer()
    local list=df.global.game.main_interface.adventure.inventory
    if not row or row.instruction or not player or list.context~=eat_drink_context then return 'menu_changed' end
    local option=list.option_current[row.slot]
    if not option or not df.adventure_option_eat_drink_itemst:is_instance(option)
        or not option.item or option.item.id~=row.item.id then return 'menu_changed' end
    local count=math.min(#list.option_current,#screen_shortcuts(56,24))
    if count==0 then count=math.min(#list.option_current,20) end
    local field=row.action=='drink' and 'thirst_timer' or 'hunger_timer'
    consumption={item=row.item.id,quantity=option.item:getStackSize(),player=player.id,field=field,
        before=player.counters2[field],action=row.action,ticks=0,view=current}
    if not select_inventory_slot(screen,row.slot,list.scroll_position,count,#list.option_current-count) then
        consumption=nil
        return 'survival_unavailable'
    end
    return 'survival_consuming'
end

local function check_consumption()
    local task=consumption
    local player=dfhack.world.getAdventurer()
    if not player or task.player~=player.id then return 'survival_unavailable' end
    local item=df.item.find(task.item)
    if not item or item.flags.removed or item:getStackSize()<task.quantity or player.counters2[task.field]<task.before then
        return task.action=='drink' and 'survival_drank' or 'survival_ate'
    end
    local ad=df.global.game.main_interface.adventure
    if #df.global.world.status.popups>0 or ad.option_list.open or (ad.inventory.open and ad.inventory.context~=eat_drink_context) then
        return 'menu_action'
    end
    task.ticks=task.ticks+1
    if task.ticks>=18 then return 'survival_unavailable' end
end

local function open_combat(player,screen,id,part)
    local target = id and df.unit.find(id)
    if not creature(target,player) then return 'combat_target_gone' end
    local p,t = player.pos,target.pos
    if p.z ~= t.z or math.abs(p.x-t.x)>1 or math.abs(p.y-t.y)>1 then return 'combat_too_far' end
    if not dfhack.maps.isTileVisible(t) or not open_reach(t.x,t.y,t.z) then return 'combat_target_gone' end
    gui.simulateInput(screen,'A_ATTACK')
    if not df.global.game.main_interface.adventure.attack.open then return 'combat_unavailable' end
    combat_part=nil
    if part then
        local raw=df.global.world.raws.creatures.all[target.race]
        local caste=raw and raw.caste[target.caste]
        local by_name,labels=body_options(target,caste and not caste.flags.CAN_SPEAK and 'animal' or 'person')
        if labels[part] then combat_part={target=id,part=part,by_name=by_name,labels=labels,ticks=0} end
    end
    combat_target = {id=id,ticks=0}
    return 'combat_opening'
end

local function select_combat_target(screen, kind)
    if kind ~= 'combat' then return 'combat_unavailable' end
    local attack = df.global.game.main_interface.adventure.attack
    local mode = df.adventure_interface_attack_mode_type[attack.mode] or 'NONE'
    local target = combat_opponent(attack,mode)
    if target and target.id == combat_target.id then
        return 'combat_opened'
    end
    combat_target.ticks = combat_target.ticks+1
    if mode == 'UNIT_CHOICE' and combat_target.ticks <= 8 then
        local count = math.min(#screen_shortcuts(64,64,true),#attack.unit_choice)
        if count == 0 then return end
        if not combat_target.selected then
            for slot=0,#attack.unit_choice-1 do
                if attack.unit_choice[slot].id == combat_target.id then
                    local offset = math.min(slot,#attack.unit_choice-count)
                    attack.scroll_position_unit_choice = offset
                    combat_target.selected = true
                    gui.simulateInput(screen,'OPTION'..(slot-offset+1))
                    return
                end
            end
        else
            return
        end
    end
    gui.simulateInput(screen,'LEAVESCREEN')
    return 'combat_unavailable'
end

local function select_combat_part(screen,kind)
    local task=combat_part
    local attack=df.global.game.main_interface.adventure.attack
    if kind ~= 'combat' or attack.mode ~= df.adventure_interface_attack_mode_type.AIM_TARGET
        or not attack.attack_unit or attack.attack_unit.id ~= task.target then return 'combat_part_unavailable' end
    task.ticks=task.ticks+1
    if task.ticks>12 then return 'combat_part_unavailable' end
    local index,page=on_body_page(task,false)
    if #page == 0 then return end
    if index then
        gui.simulateInput(screen,'OPTION'..index)
        if attack.mode == df.adventure_interface_attack_mode_type.AIM_ATTACK then return 'combat_part_selected' end
        return 'combat_part_unavailable'
    end
    if not next_body_page(task,page,attack) then
        attack.scroll_position_aim_target=0
        return 'combat_part_unavailable'
    end
end

local function apply_combat(screen, current, count, offset, index)
    if index == 0 then
        combat_part=nil
        gui.simulateInput(screen,'LEAVESCREEN')
        return 'menu_action'
    end
    local attack = df.global.game.main_interface.adventure.attack
    if (index == -1 or index == -2) and current.scrolling then
        local scroll = combat_phases[current.mode][2]
        local step = math.max(1,count-1)
        attack[scroll] = math.max(0,offset+(index == -1 and -step or step))
        return 'menu_action'
    end
    local row = current.rows[index]
    if not row or not row.key then return 'menu_changed' end
    if row.confirm then
        local reports = df.global.world.status.reports
        combat_report_start = #reports > 0 and reports[#reports-1].id or -1
        combat_report_until = os.time()+9
    end
    gui.simulateInput(screen,row.key)
    if combat_part and current.mode == 'MOVE_CHOICE' then
        if attack.mode == df.adventure_interface_attack_mode_type.AIM_TARGET then
            combat_part.selecting=true
        else
            combat_part=nil
        end
    end
    return row.confirm and 'combat_committed' or 'menu_action'
end

local function complete_object_action(player,screen,task,action)
    world_object=nil
    if action=='pickup' then return interact(player,screen,'PICKUP',task.id) end
    return 'interaction_unavailable'
end

local function bed_usable(player,target)
    if not object_access(player,target) or not open_reach(target.pos.x,target.pos.y,target.pos.z) then return false end
    if same_tile(player.pos,target.pos) then return true end
    local pos=target.pos
    local block=dfhack.maps.getTileBlock(pos)
    if not block then return false end
    local occupancy=block.occupancy[pos.x%16][pos.y%16]
    return not occupancy.unit and not occupancy.unit_grounded
end

local function apply_rest(screen,revision,mode,duration)
    local task=world_object
    local player=dfhack.world.getAdventurer()
    local target=task and task.bed and resolve_object(task.action,task.id)
    if not player or not target or target.model~='BED' or not same_tile(target.pos,task.pos) or task.rest_request
        or object_menu('object_rest').revision~=revision then return 'menu_changed' end
    local hours=tonumber(duration)
    if (mode~='sleep' and mode~='wait') or (duration~='dawn' and (not hours or hours<1 or hours>12)) then
        return 'menu_changed'
    end
    local native=df.global.game.main_interface.adventure.sleep
    local phase=native.open and 'setup' or 'open'
    if not bed_usable(player,target) then return 'rest_blocked' end
    local p,t=player.pos,target.pos
    local origin=xyz2pos(p.x,p.y,p.z)
    if not same_tile(p,t) then
        if native.open or not context() then return 'rest_unavailable' end
        local direction=(t.y<p.y and 'N' or t.y>p.y and 'S' or '')..(t.x<p.x and 'W' or t.x>p.x and 'E' or '')
        task.rest_request={phase='approach',ticks=0,origin=origin,player=player.id,mode=mode,hours=hours,dawn=duration=='dawn'}
        gui.simulateInput(screen,keys[direction])
    else
        task.rest_request={phase=phase,ticks=0,origin=origin,player=player.id,mode=mode,hours=hours,dawn=duration=='dawn'}
    end
    return 'menu_action'
end

local function advance_rest(task)
    local request=task.rest_request
    local player=dfhack.world.getAdventurer()
    local screen=dfhack.gui.getCurViewscreen(true)
    local target=resolve_object(task.action,task.id)
    if not player or player.id~=request.player or not target or target.model~='BED' or not same_tile(task.pos,target.pos)
        or not df.viewscreen_dungeonmodest:is_instance(screen) then return 'rest_unavailable' end
    local native=df.global.game.main_interface.adventure.sleep
    local function phase(next_phase)
        request.phase,request.ticks=next_phase,0
    end
    request.ticks=request.ticks+1
    if request.phase=='approach' then
        if same_tile(player.pos,target.pos) then
            phase('open')
        elseif not same_tile(player.pos,request.origin) or request.ticks>16 then
            return 'rest_blocked'
        end
        return
    end
    if not same_tile(player.pos,target.pos) then return 'rest_blocked' end
    if request.phase=='open' then
        if native.open then
            phase('setup')
        elseif request.ticks>25 then
            return 'rest_unavailable'
        elseif request.ticks%5==0 and context() then
            gui.simulateInput(screen,'A_SLEEP')
        end
        return
    end
    if request.phase=='setup' then
        if native.open and dfhack.gui.matchFocusString('dungeonmode/Help') and not request.dismissed_help then
            request.dismissed_help=true
            gui.simulateInput(screen,'LEAVESCREEN')
        elseif native.open and dfhack.gui.matchFocusString('dungeonmode/Sleep') then
            local settings=df.global.adventure
            settings.sleep_sleep=request.mode=='sleep'
            settings.sleep_until_dawn=request.dawn
            if request.hours then settings.sleep_hours=request.hours end
            gui.simulateInput(screen,'SELECT')
            phase('confirm')
            return
        end
        if request.ticks>8 then return 'rest_unavailable' end
        return
    end
    if not native.open then return 'rest_started' end
    if request.ticks>8 then return 'rest_unavailable' end
end

local function apply_menu(screen, kind, revision, index)
    if not screen then return 'menu_changed' end
    if kind=='travel_plan' then
        if index~=0 or not menu or menu.kind~=kind or menu.revision~=revision then return 'menu_changed' end
        travel.plan,travel.note=nil,nil
        return 'menu_action'
    end
    if kind=='travel' then return 'unavailable' end
    if kind == 'barter' then return apply_barter(screen,revision,index) end
    if kind=='journal' then
        if index~=0 or not menu or menu.kind~=kind or menu.revision~=revision then return 'menu_changed' end
        gui.simulateInput(screen,'LEAVESCREEN')
        return 'menu_action'
    end
    if (kind == 'inventory' or kind == 'inventory_detail') and index == 0
        and menu and menu.kind == kind and menu.revision == revision then
        gui.simulateInput(screen,'LEAVESCREEN')
        return 'menu_action'
    end
    local current,offset,count,last_offset = read_menu(kind,screen)
    if current.revision ~= revision then return 'menu_changed' end
    if kind=='world_target' then
        if index~=0 then return 'menu_changed' end
        gui.simulateInput(screen,'LEAVESCREEN')
        return 'menu_action'
    end
    if kind=='tile_options' then
        if index==0 then
            actions.tile_context=nil
            gui.simulateInput(screen,'LEAVESCREEN')
            return 'menu_action'
        end
        local row=current.rows[index]
        local player=dfhack.world.getAdventurer()
        if not row or row.instruction or not player or player.id~=actions.tile_context.player then return 'menu_changed' end
        local options=df.global.game.main_interface.adventure.option_list
        local page=math.max(0,row.slot-7)
        actions.tile_context=nil
        options.scroll_position=page
        gui.simulateInput(screen,'OPTION'..(row.slot-page+1))
        return 'menu_action'
    end
    if kind=='field_rest' or kind=='native_action' then
        if index==0 then
            gui.simulateInput(screen,'LEAVESCREEN')
        elseif kind=='native_action' and (index==-1 or index==-2) and current.scrolling then
            gui.simulateInput(screen,index==-1 and 'STANDARDSCROLL_PAGEUP' or 'STANDARDSCROLL_PAGEDOWN')
        elseif kind=='native_action' and current.rows[index] and current.rows[index].key and not current.rows[index].instruction then
            gui.simulateInput(screen,current.rows[index].key)
        else
            return 'menu_changed'
        end
        return 'menu_action'
    end
    if kind=='survival' then return choose_survival(screen,current,index) end
    if kind=='storage' then
        if index~=0 then
            local data=storage_snapshot()
            if not data or not current.storage or current.storage.pickup~=index then return 'menu_changed' end
            world_object=nil
            return interact(data.player,screen,'PICKUP',data.container.id)
        end
        world_object=nil
        return 'menu_action'
    end
    if kind=='world_object' or kind=='object_detail' or kind=='object_rest' then
        local task=world_object
        local ad=df.global.game.main_interface.adventure
        if index==0 then
            if kind=='object_detail' and task.detail and not task.direct_detail then
                task.detail=nil
                return 'menu_action'
            end
            if task.native or task.sheet or (task.bed and ad.sleep.open) then gui.simulateInput(screen,'LEAVESCREEN') end
            world_object=nil
            return 'menu_action'
        end
        local row=current.rows[index]
        local player=dfhack.world.getAdventurer()
        local fresh=resolve_object(task.action,task.id)
        if not row or not row.action or not player or not fresh or fresh.pos.x~=task.pos.x or fresh.pos.y~=task.pos.y
            or fresh.pos.z~=task.pos.z or not object_access(player,fresh) then return 'menu_changed' end
        local action=row.action
        if action=='details' or action=='stock' then
            task.detail=action
        elseif action=='view' or action=='native' then
            local options=ad.option_list
            if not task.native or not options.open or not row.slot or row.slot>=#options.option then return 'menu_changed' end
            local page=math.max(0,row.slot-7)
            options.scroll_position=page
            gui.simulateInput(screen,'OPTION'..(row.slot-page+1))
            task.sheet=action=='view' and df.global.game.main_interface.view_sheets.open
        elseif kind=='object_rest' then
            return 'menu_changed'
        else
            if task.native and ad.option_list.open then
                task.pending,task.wait=action,0
                gui.simulateInput(screen,'LEAVESCREEN')
                return 'menu_action'
            end
            return complete_object_action(player,screen,task,action)
        end
        return 'menu_action'
    end
    if kind == 'combat' then return apply_combat(screen,current,count,offset,index) end
    if kind == 'combat_report' then
        if index ~= 0 then return 'menu_changed' end
        gui.simulateInput(screen,'SELECT')
        return 'menu_action'
    end
    if kind == 'inventory' then
        if index == 0 then
            gui.simulateInput(screen,'LEAVESCREEN')
        elseif (index == -1 and current.can_scroll_up) or (index == -2 and current.can_scroll_down) then
            local step = math.max(1,count-1)
            local next_offset = offset + (index == -1 and -step or step)
            df.global.game.main_interface.adventure.inventory.scroll_position = math.max(0,math.min(next_offset,last_offset))
        elseif current.layout == 'inventory_grid' and count > 0 and index and index > 0
            and current.rows[index] and not current.rows[index].instruction then
            select_inventory_slot(screen,index-1,offset,count,last_offset)
        elseif current.layout ~= 'inventory_grid' and index and index > 0 and index <= count then
            gui.simulateInput(screen,'OPTION'..index)
        else
            return 'menu_changed'
        end
        return 'menu_action'
    end
    if kind == 'popup' then
        if index ~= 0 then return 'menu_changed' end
        return confirm_popup(screen)
    end
    if kind == 'adjacent_pickup' then
        local choice = pickup_choice
        if index == 0 then
            pickup_choice = nil
            gui.simulateInput(screen,'LEAVESCREEN')
            return 'menu_action'
        end
        if index ~= 1 then return 'menu_changed' end
        pickup_choice = nil
        gui.simulateInput(screen,'OPTION'..(choice.slot+1))
        return not ground(df.item.find(choice.id)) and 'picked_up' or 'menu_action'
    end
    if index == 0 then
        gui.simulateInput(screen, 'LEAVESCREEN')
    elseif (index == -1 or index == -2) and current.scrolling then
        gui.simulateInput(screen, index == -1 and 'STANDARDSCROLL_PAGEUP' or 'STANDARDSCROLL_PAGEDOWN')
    else
        local row = current.rows[index]
        if not row or row.instruction then return 'menu_changed' end
        if row.shortcut and kind ~= 'identity' then
            local lower = row.shortcut:lower()
            local prefix = lower == row.shortcut and 'OPTION' or 'SEC_OPTION'
            gui.simulateInput(screen, prefix .. (lower:byte()-96))
        else
            click_native(screen,row.x+2,row.y)
        end
    end
    return 'menu_action'
end

local transfer
local function start_transfer(screen, kind, revision, id, destination)
    if not screen or kind ~= 'inventory' or not menu or menu.revision ~= revision then return 'menu_changed' end
    local current = read_inventory()
    if current.revision ~= revision or current.layout ~= 'inventory_grid' then return 'menu_changed' end
    local player = dfhack.world.getAdventurer()
    if not player then return 'inventory_transfer_blocked' end
    for _,row in ipairs(current.rows) do
        if row.item and row.item.id == id and row.side ~= destination then
            local bag = current.backpack
            if destination == 'pack' and not bag then return 'inventory_no_backpack' end
            if bag and bag.id == id then return 'inventory_transfer_blocked' end
            transfer = {id=id,destination=destination,backpack=bag and bag.id,unit=player.id,
                view=current,ticks=0}
            return 'inventory_transferring'
        end
    end
    return 'menu_changed'
end

local function direct_role(unit,id)
    for _,entry in ipairs(unit.inventory) do
        if entry.item and entry.item.id == id then return df.inv_item_role_type[entry.mode] end
    end
end

local function transfer_failure()
    return transfer.removed and 'inventory_transfer_partial' or 'inventory_transfer_blocked'
end

local function advance_transfer(screen, kind)
    local task = transfer
    task.ticks = task.ticks+1
    if kind and kind ~= 'inventory' then return 'inventory_transfer_prompt' end
    local unit = dfhack.world.getAdventurer()
    if not unit or unit.id ~= task.unit or task.ticks > 24 then return transfer_failure() end
    local item = df.item.find(task.id)
    if not item or item.flags.removed then
        return task.action == 'store' and 'inventory_stored' or transfer_failure()
    end
    local role = direct_role(unit,task.id)
    local held = role == 'Weapon' or role == 'Hauled'
    local container = dfhack.items.getContainer(item)
    local container_id = container and container.id
    if task.destination == 'pack' then
        if container_id == task.backpack then return 'inventory_stored' end
        local bag = equipped_backpack(unit)
        if not bag or bag.id ~= task.backpack then return transfer_failure() end
    elseif role == 'Worn' then
        return 'inventory_equipped'
    end

    local inventory = df.global.game.main_interface.adventure.inventory
    if task.action then
        if task.action == 'remove' and (role ~= task.previous_role or container_id ~= task.previous_container) then
            task.removed = true
            task.action = nil
            task.opened_slot = false
            task.reset_inventory = true
        elseif task.ticks-task.action_tick >= 4 then
            return transfer_failure()
        end
        return
    end

    if not screen then
        local _,map_screen = context()
        if map_screen then gui.simulateInput(map_screen,'A_INV_LOOK') end
        return
    end
    if task.reset_inventory and inventory.context ~= 0 then
        gui.simulateInput(screen,'LEAVESCREEN')
        return
    end
    task.reset_inventory = nil
    local current,offset,count,last_offset = read_inventory()
    if current.layout == 'inventory_grid' then
        if task.opened_slot then return transfer_failure() end
        if count == 0 then return end -- wait for the native list to render
        for index,row in ipairs(current.rows) do
            if row.item and row.item.id == task.id then
                task.opened_slot = select_inventory_slot(screen,index-1,offset,count,last_offset)
                return
            end
        end
        return transfer_failure()
    end
    if not inventory.context_item or inventory.context_item.id ~= task.id then return 'inventory_transfer_prompt' end
    if count == 0 and #inventory.option_current > 0 then return end

    local wear,remove,store
    for index=0,#inventory.option_current-1 do
        local option = inventory.option_current[index]
        if df.adventure_option_wear_itemst:is_instance(option) and option.item == item then
            if wear and task.destination == 'equip' then return 'inventory_transfer_prompt' end
            wear = index
        elseif df.adventure_option_remove_itemst:is_instance(option) and option.item == item then
            remove = index
        elseif df.adventure_environment_place_in_it_containerst:is_instance(option) and option.item == item
            and option.container and option.container.id == task.backpack then
            store = index
        end
    end
    local slot,action
    if task.destination == 'equip' then
        if wear then slot,action = wear,'wear'
        elseif held then return 'inventory_held'
        elseif not task.removed then slot,action = remove,'remove' end
    elseif store then
        slot,action = store,'store'
    elseif not task.removed then
        slot,action = remove,'remove'
    end
    if not slot or not select_inventory_slot(screen,slot,offset,count,last_offset) then return transfer_failure() end
    task.action,task.action_tick = action,task.ticks
    task.previous_role,task.previous_container = role,container_id
end

local function publish_transfer()
    publish({session=session,ack=ack,ready=false,result='inventory_transferring',
        inventory_busy=true,menu=transfer.view,time=os.time()})
end

local function publish_rest_progress()
    publish({session=session,ack=ack,ready=false,result='rest_preparing',world_action_busy=true,
        menu=menu,time=os.time()})
end

local function reset_adventure()
    tiles,blocks,terrain_palette,last_x,last_y,last_z,refresh=nil,nil,nil,nil,nil,nil,nil
    menu,menu_signature,menu_revision,menu_ticks=nil,nil,0,0
    pickup_choice,talk_target,world_object,transfer,consumption=nil,nil,nil,nil,nil
    combat_target,combat_part,combat_report_start,combat_report_until=nil,nil,nil,nil
    trade_report_start,trade_report_until,trade_partner=nil,nil,nil
    reload_task,shot_task,ranged_preview=nil,nil,nil
    actions.tile_context,actions.rest_pending,actions.target_pending,actions.target_step=nil,nil,nil,nil
    travel.plan,travel.note,travel.pending,travel.id,travel.cache=nil,nil,nil,nil,nil
    ack,move_result=0,nil
end

local function tick()
    if not dfhack.isWorldLoaded() or not dfhack.world.isAdventureMode() then
        publish({session=session,ack=ack,ready=false,adventure_status='awaiting_save',time=os.time()})
        return
    end
    local unit, screen = context()
    if consumption then
        local result=check_consumption()
        if not result then
            publish({session=session,ack=ack,ready=false,result='survival_consuming',world_action_busy=true,
                menu=consumption.view,time=os.time()})
            return
        end
        consumption=nil
        move_result=result
        menu_ticks=0
    end
    if world_object and world_object.rest_request then
        local task=world_object
        local result=advance_rest(task)
        if not result then publish_rest_progress(); return end
        task.rest_request=nil
        move_result=result
        if result=='rest_started' then world_object=nil end
        menu_ticks=0
        unit,screen=context()
    end
    if world_object and world_object.pending then
        local task=world_object
        task.wait=task.wait+1
        if not unit and task.wait<=7 then return end
        local action=task.pending
        task.pending=nil
        local live_target=unit and resolve_object(task.action,task.id)
        local pos=live_target and live_target.pos
        if pos and pos.x==task.pos.x and pos.y==task.pos.y and pos.z==task.pos.z and object_access(unit,live_target) then
            move_result=complete_object_action(unit,screen,task,action)
        else
            world_object=nil
            move_result='interaction_unavailable'
        end
        menu_ticks=0
        unit,screen=context()
    end
    local menu_screen, kind = menu_context()
    if actions.target_pending then
        move_result=actions.confirm_target(menu_screen,kind)
        menu_screen,kind=menu_context()
        unit,screen=context()
        menu_ticks=0
    end
    if actions.rest_pending then
        actions.rest_pending=actions.rest_pending-1
        if kind~='field_rest' or actions.rest_pending<=0 then
            actions.rest_pending=nil
            move_result=kind=='field_rest' and 'rest_unavailable' or 'rest_started'
            menu_ticks=0
        end
    end
    if travel.pending then
        local result=travel.advance(kind)
        if result then
            travel.pending=nil
            move_result=result
            menu_ticks=0
        end
    end
    if kind then unit,screen = nil,nil end
    local wait_inventory_render = false
    if talk_target then
        local result=advance_talk(menu_screen,kind)
        if not result then return end
        talk_target=nil
        move_result=result
        menu_ticks=0
    end
    if shot_task then
        local result=advance_shot()
        if not result then return end
        shot_task=nil
        move_result=result
        unit,screen=context()
    end
    if combat_target then
        local result = select_combat_target(menu_screen,kind)
        if not result then return end
        combat_target = nil
        move_result = result
        menu_ticks = 0
        unit = context()
    end
    if combat_part and combat_part.selecting then
        local result=select_combat_part(menu_screen,kind)
        if not result then return end
        combat_part=nil
        move_result=result
        menu_ticks=0
    elseif kind ~= 'combat' then
        combat_part=nil
    end
    if transfer then
        local result = advance_transfer(menu_screen,kind)
        if not result then
            publish_transfer()
            return
        end
        transfer = nil
        move_result = result
        menu_ticks = 0
        if result ~= 'inventory_transfer_prompt' then
            local inventory = df.global.game.main_interface.adventure.inventory
            for _=1,3 do
                if kind ~= 'inventory' or inventory.context == 0 then break end
                gui.simulateInput(menu_screen,'LEAVESCREEN')
                menu_screen,kind = menu_context()
            end
            local player,map_screen = context()
            if player and map_screen then gui.simulateInput(map_screen,'A_INV_LOOK') end
            wait_inventory_render = true
        end
        unit = context()
    end
    local acted=false
    local start_reload=false
    local command = io.open(path .. 'move.txt', 'r')
    if command and travel.pending then command:close()
    elseif command then
        local token, sequence, when, direction, args =
            command:read('*a'):match('^(%S+) (%d+) (%d+) (%u+) ?(.*)$')
        command:close()
        sequence, when = tonumber(sequence), tonumber(when)
        if token == session and sequence > ack then
            local target_id,menu_index=args:match('^(%d*) ?(%-?%d*)$')
            ack = sequence
            acted=true
            local key = keys[direction]
            local fresh = screen and math.abs(os.time() - when) <= 1
            if fresh and direction ~= 'RELOAD' and direction ~= 'SHOOT' and direction ~= 'INSPECT' then reload_task=nil end
            if direction == 'CANCELRELOAD' and math.abs(os.time()-when) <= 1 then
                reload_task=nil
                move_result='ranged_reload_paused'
            elseif fresh and direction == 'RELOAD' then
                move_result=reload_ranged(unit)
                start_reload=move_result=='ranged_loading'
                unit=context()
                menu_ticks=0
            elseif fresh and (direction == 'SHOOT' or direction == 'INSPECT') then
                move_result=open_shot(unit,screen,args,direction == 'INSPECT')
                unit=context()
                if shot_task then reload_task=nil; return end
            elseif (direction == 'EQUIP' or direction == 'PACK') and math.abs(os.time()-when) <= 1 then
                move_result = start_transfer(menu_screen,kind,tonumber(target_id),tonumber(menu_index),direction:lower())
                if transfer then
                    publish_transfer()
                    return
                end
            elseif direction == 'BARTER' and math.abs(os.time()-when) <= 1 and kind == 'barter' then
                local rev,index,amount=args:match('^(%d+) (%d+) (%d+)$')
                move_result=rev and apply_barter(menu_screen,tonumber(rev),tonumber(index),tonumber(amount))
                    or 'menu_changed'
                menu_ticks=0
            elseif (direction=='STORE' or direction=='TAKE') and math.abs(os.time()-when)<=1 and kind=='storage' then
                move_result=apply_storage(tonumber(target_id),tonumber(menu_index),direction)
                menu_ticks=0
            elseif direction=='REST' and math.abs(os.time()-when)<=1 and (kind=='object_rest' or kind=='field_rest') then
                local revision,mode,duration=args:match('^(%d+) (%l+) (%w+)$')
                local rest_action=kind=='field_rest' and actions.rest or apply_rest
                move_result=revision and rest_action(menu_screen,tonumber(revision),mode,duration) or 'menu_changed'
                menu_ticks=0
                if world_object and world_object.rest_request then publish_rest_progress(); return end
            elseif direction=='POINT' and kind=='world_target' and math.abs(os.time()-when)<=1 then
                local rev,mode,x,y,z,id=args:match('^(%d+) (%l+) (%d+) (%d+) (%d+) ?(%d*)$')
                move_result=rev and actions.begin_target(tonumber(rev),mode,xyz2pos(tonumber(x),tonumber(y),tonumber(z)),tonumber(id)) or 'target_unavailable'
                menu_ticks=0
            elseif direction == 'MENU' and math.abs(os.time()-when) <= 1 then
                move_result = apply_menu(menu_screen,kind,tonumber(target_id),tonumber(menu_index))
                if consumption then return end
                if world_object and world_object.pending then return end
                wait_inventory_render = move_result == 'menu_action'
                    and (kind == 'inventory' or kind == 'inventory_detail')
                menu_ticks = 0
                unit = context()
                if kind == 'combat' and move_result ~= 'menu_changed' then return end
                if kind == 'barter' and move_result == 'trade_submitted' then return end
            elseif fresh and direction == 'ATTACK' then
                move_result = open_combat(unit,screen,tonumber(target_id),tonumber(menu_index))
                unit = context()
                if combat_target then return end
            elseif fresh and direction == 'INVENTORY' then
                gui.simulateInput(screen,'A_INV_LOOK')
                move_result = 'menu_action'
                unit = context()
                wait_inventory_render = true
                menu_ticks = 0
            elseif direction=='TRAVELMAP' and math.abs(os.time()-when)<=1 then
                move_result=travel.open(unit,screen or menu_screen,kind)
                menu_ticks=0
            elseif (direction=='TRAVELSTART' or direction=='TRAVELMOVE' or direction=='TRAVELEND')
                and math.abs(os.time()-when)<=1 then
                move_result=travel.action(menu_screen,kind,direction,args)
                menu_ticks=0
            elseif direction=='JOURNAL' and (fresh or (kind=='travel_plan' and math.abs(os.time()-when)<=1)) then
                if kind=='travel_plan' then
                    travel.plan,travel.note=nil,nil
                    screen=menu_screen
                end
                gui.simulateInput(screen,'A_LOG')
                local journal=dfhack.gui.getCurViewscreen(true)
                if df.viewscreen_adventure_logst:is_instance(journal) then
                    gui.simulateInput(journal,journal_pages.agreements[1])
                    move_result='menu_action'
                else
                    move_result='journal_unavailable'
                end
                unit=context()
                menu_ticks=0
            elseif direction=='JOURNALPAGE' and kind=='journal' and math.abs(os.time()-when)<=1 then
                local tab=journal_pages[args]
                if tab then
                    gui.simulateInput(menu_screen,tab[1])
                    menu_ticks=0
                    move_result='menu_action'
                else
                    move_result='menu_changed'
                end
            elseif fresh and direction=='ACTION' then
                local native_key=actions.keys[args]
                if native_key and df.interface_key[native_key] then
                    local on_ground=unit.flags1.on_ground
                    gui.simulateInput(screen,native_key)
                    local _,opened=menu_context()
                    move_result=args~='game_menu' and actions.openers[args] and not opened and
                        (args=='jump' and on_ground and 'jump_needs_stance' or 'action_unavailable') or 'menu_action'
                    unit=context()
                    refresh=0
                else
                    move_result='unavailable'
                end
                menu_ticks=0
            elseif fresh and direction=='SURVIVAL' then
                gui.simulateInput(screen,'A_INV_EATDRINK')
                local inventory=df.global.game.main_interface.adventure.inventory
                move_result=inventory.open and inventory.context==eat_drink_context and 'menu_action' or 'survival_unavailable'
                unit=context()
                menu_ticks=0
            elseif fresh and direction=='TILECONTEXT' then
                move_result=actions.open_tile_context(unit,screen,args)
                menu_ticks=0
            elseif fresh and direction=='OBJECTDETAIL' then
                local action,id=args:match('^(%u+) (%d+)$')
                if action=='OBJECT' or action=='FIXTURE' or action=='DISPLAY' then
                    move_result=open_object_detail(unit,action,tonumber(id))
                else
                    move_result='unavailable'
                end
                menu_ticks=0
            elseif fresh and (direction=='FIXTURE' or direction=='OBJECT' or direction=='DISPLAY') then
                move_result=open_world_object(unit,screen,direction,tonumber(target_id))
                menu_ticks=0
            elseif fresh and (direction == 'PICKUP' or direction == 'TALK') then
                move_result = interact(unit, screen, direction, tonumber(target_id))
                if talk_target then return end
                unit = context()
                refresh = 0
            elseif fresh and key and df.interface_key[key] then
                local x, y, z = unit.pos.x, unit.pos.y, unit.pos.z
                gui.simulateInput(screen, key)
                unit = context()
                local pos = unit and unit.pos
                move_result = not pos and 'menu' or
                    ((pos.x ~= x or pos.y ~= y or pos.z ~= z) and 'moved' or 'stationary')
                refresh = 0
            else
                move_result = 'unavailable'
            end
        end
    end
    local current_menu_screen, current_menu_kind = menu_context()
    if not unit and not current_menu_kind then unit=context() end
    if reload_task and (not acted or start_reload) then
        local result=advance_reload(unit,screen,current_menu_kind)
        if result then move_result=result end
        unit=context()
        current_menu_screen,current_menu_kind=menu_context()
    end
    if current_menu_kind == 'inventory' and wait_inventory_render then return end
    if current_menu_kind then unit = nil end
    local state = {session=session, ack=ack, result=move_result, ready=unit ~= nil,
        world_action_busy=travel.pending~=nil or actions.rest_pending~=nil or actions.target_pending~=nil,time=os.time()}
    state.combat_log = recent_combat_reports()
    state.projectiles=senses.projectiles()
    state.trade_log = recent_trade_reports()
    state.speech = visible_speech()
    local carrier=dfhack.isMapLoaded() and dfhack.world.getAdventurer()
    if carrier then state.burden=adventure_burden(carrier) end
    local scene_unit=unit or (current_menu_kind=='world_target' and dfhack.world.getAdventurer())
    if scene_unit then
        local unit=scene_unit
        local pos = unit.pos
        state.pos = {pos.x, pos.y, pos.z}
        if not tiles or pos.x ~= last_x or pos.y ~= last_y or pos.z ~= last_z or refresh <= 0 then
            tiles, blocks, terrain_palette = scene(pos)
            last_x, last_y, last_z = pos.x, pos.y, pos.z
            refresh = 5
        end
        refresh = refresh - 1
        state.tiles = tiles
        local palette = {}
        for key,value in pairs(terrain_palette) do palette[key] = value end
        state.entities = render_entities(unit, blocks, palette)
        local model,details = unit_visual(unit,palette,true)
        state.player = {'player',unit.id,pos.x,pos.y,pos.z,
            dfhack.df2utf(dfhack.units.getReadableName(unit)),model,details}
        state.ranged = ranged_status(unit)
        state.needs = survival_status(unit)
        state.profile = profile_status(unit)
        state.environment=senses.environment(unit)
        state.tracks=senses.tracks(pos)
        state.sounds=senses.sounds(pos)
        state.fire_flows=senses.fire_flows(pos,blocks)
        state.navigation = journal_navigation(unit)
        state.turn = df.global.adventure.total_move
        if ranged_preview and state.ranged and state.ranged.id == ranged_preview.weapon and state.turn == ranged_preview.turn then
            state.ranged_preview = ranged_preview
        end
        state.materials = palette
    else
        tiles = nil
        local player=reload_task and not current_menu_kind and dfhack.isMapLoaded() and dfhack.world.getAdventurer()
        if player and player.id==reload_task.unit then state.ranged=ranged_status(player) end
    end
    if current_menu_kind then
        if not menu or menu.kind ~= current_menu_kind or menu_ticks <= 0
            or current_menu_kind=='travel' or current_menu_kind=='travel_plan' then
            local next_menu = read_menu(current_menu_kind,current_menu_screen)
            if next_menu.layout == 'inventory_grid' and #next_menu.rows == 0 and menu then
                return -- keep the previous panel while the native inventory redraws
            end
            menu = next_menu
            menu_ticks = 5
        end
        menu_ticks = menu_ticks-1
        state.menu = menu
    end
    if not state.menu then menu,menu_signature = nil,nil end
    publish(state)
end

if dfhack_flags.module then return end
if ... == 'stop' then
    running = false
    dfhack.onStateChange.adventure25d_bridge = nil
    publish({ready=false, time=os.time()})
    return
end
if running then
    print('Adventure 3D is already running. Use adventure-3d stop to stop.')
    return
end
running = true
local generation = ('%d-%s'):format(os.time(), tostring({}):match('0x%x+') or tostring(os.clock()))
local world_revision = 0
poll_generation = generation
session = generation .. '-0'
reset_adventure()
dfhack.onStateChange.adventure25d_bridge = function(event)
    if event ~= SC_WORLD_UNLOADED then return end
    reset_adventure()
    world_revision = world_revision + 1
    session = generation .. '-' .. world_revision
end
local function poll()
    if not running or poll_generation ~= generation then return end
    local ok, err = pcall(tick)
    if not ok then
        running = false
        dfhack.onStateChange.adventure25d_bridge = nil
        dfhack.printerr('Adventure 3D stopped: ' .. tostring(err))
        return
    end
    dfhack.timeout(reload_task and 2 or 5, 'frames', poll)
end
poll()

