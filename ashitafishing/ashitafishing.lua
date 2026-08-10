addon.name      = 'ashitafishing';
addon.author    = 'EflfK';
addon.version   = '0.5.2';
addon.desc      = 'Attended fishing equipment selector and cast button for Ashita.';

require('common');

local chat = require('chat');
local bit = require('bit');
local ffi = require('ffi');
local imgui = require('imgui');
local catch_data_ok, CATCH_DATA = pcall(require, 'data.catches');
if (not catch_data_ok or type(CATCH_DATA) ~= 'table') then
    CATCH_DATA = { zones = {}, source = 'Catch data unavailable' };
end

pcall(ffi.cdef, [[
    typedef struct ashitabars_slot_overlay_event_t {
        uint32_t version;
        uint32_t active;
        uint32_t index;
        char owner[32];
        char bar_key[16];
        char row_id[16];
        char combo[32];
        char label[32];
        char command[128];
        char icon[32];
    } ashitabars_slot_overlay_event_t;
]]);

local function imgui_const(name)
    return rawget(_G, name) or 0;
end

local IMGUI = {
    col_window_bg = imgui_const('ImGuiCol_WindowBg'),
    col_border = imgui_const('ImGuiCol_Border'),
    col_button = imgui_const('ImGuiCol_Button'),
    col_button_hovered = imgui_const('ImGuiCol_ButtonHovered'),
    col_button_active = imgui_const('ImGuiCol_ButtonActive'),
    col_frame_bg = imgui_const('ImGuiCol_FrameBg'),
    col_frame_bg_hovered = imgui_const('ImGuiCol_FrameBgHovered'),
    col_frame_bg_active = imgui_const('ImGuiCol_FrameBgActive'),
    col_header = imgui_const('ImGuiCol_Header'),
    col_header_hovered = imgui_const('ImGuiCol_HeaderHovered'),
    col_header_active = imgui_const('ImGuiCol_HeaderActive'),
    col_plot_histogram = imgui_const('ImGuiCol_PlotHistogram'),
    col_text = imgui_const('ImGuiCol_Text'),
    cond_always = imgui_const('ImGuiCond_Always'),
    cond_first_use = imgui_const('ImGuiCond_FirstUseEver'),
    window_always_auto_resize = imgui_const('ImGuiWindowFlags_AlwaysAutoResize'),
    window_no_decoration = imgui_const('ImGuiWindowFlags_NoDecoration'),
    window_no_focus = imgui_const('ImGuiWindowFlags_NoFocusOnAppearing'),
    window_no_move = imgui_const('ImGuiWindowFlags_NoMove'),
    window_no_saved_settings = imgui_const('ImGuiWindowFlags_NoSavedSettings'),
    table_borders_inner_h = imgui_const('ImGuiTableFlags_BordersInnerH'),
    table_row_bg = imgui_const('ImGuiTableFlags_RowBg'),
    table_scroll_y = imgui_const('ImGuiTableFlags_ScrollY'),
    table_sizing_stretch_prop = imgui_const('ImGuiTableFlags_SizingStretchProp'),
};

local CONSTANTS = {
    fishing_skill_id = 48,
    range_slot_mask = 0x0004,
    ammo_slot_mask = 0x0008,
    equip_containers = { 0, 8, 9, 10, 11, 12, 13, 14, 15 },
    cache_seconds = 0.75,
};

local COLORS = {
    window_bg = { 0.025, 0.022, 0.018, 0.92 },
    border = { 0.58, 0.44, 0.20, 0.90 },
    button = { 0.16, 0.13, 0.08, 0.96 },
    button_hovered = { 0.28, 0.22, 0.11, 1.00 },
    button_active = { 0.38, 0.29, 0.12, 1.00 },
    enabled = { 0.12, 0.52, 0.22, 0.96 },
    enabled_hovered = { 0.18, 0.68, 0.30, 1.00 },
    enabled_active = { 0.10, 0.42, 0.18, 1.00 },
    selector = { 0.10, 0.085, 0.055, 0.98 },
    selector_hovered = { 0.20, 0.16, 0.08, 1.00 },
    selector_active = { 0.28, 0.21, 0.09, 1.00 },
    cast = { 0.58, 0.36, 0.12, 0.98 },
    cast_hovered = { 0.76, 0.50, 0.18, 1.00 },
    cast_active = { 0.44, 0.27, 0.08, 1.00 },
    gold = { 0.94, 0.72, 0.28, 1.00 },
    muted = { 0.66, 0.62, 0.52, 1.00 },
    text = { 0.96, 0.90, 0.72, 1.00 },
    progress = { 0.86, 0.61, 0.16, 1.00 },
    good = { 0.20, 0.62, 0.30, 1.00 },
    warning = { 0.82, 0.51, 0.12, 1.00 },
    danger = { 0.72, 0.18, 0.12, 1.00 },
    monster = { 0.58, 0.10, 0.08, 1.00 },
    unknown = { 0.38, 0.35, 0.29, 1.00 },
    epic = { 0.55, 0.28, 0.72, 1.00 },
};

local FEELINGS = {
    monster = {
        icon = 'M', color = COLORS.monster, short = 'Monster hooked',
        detail = 'A monster is on the line. Reeling it in will start a fight instead of catching a fish.',
    },
    good = {
        icon = '+', color = COLORS.good, short = 'Good feeling',
        detail = 'Favorable bite. A line or rod break is not normally expected once stamina is fully depleted.',
    },
    bad = {
        icon = '!', color = COLORS.warning, short = 'Bad feeling',
        detail = 'Risky bite. The line may break, which can also cost expendable bait or a lure.',
    },
    terrible = {
        icon = 'X', color = COLORS.danger, short = 'Terrible feeling',
        detail = 'High-risk bite. The line or rod may break; a line break can also cost the lure or bait.',
    },
    uncertain = {
        icon = '?', color = COLORS.unknown, short = 'Skill uncertain',
        detail = 'The target is well above your effective skill. A catch is possible, but a lack-of-skill loss is more likely.',
    },
    fairly_sure = {
        icon = '!!', color = COLORS.warning, short = 'Skill looks low',
        detail = 'A stronger skill warning. Expect a difficult catch and an increased chance of losing it for lack of skill.',
    },
    positive = {
        icon = 'X!', color = COLORS.danger, short = 'Skill far too low',
        detail = 'The strongest skill warning. The catch can fail for lack of skill even after its stamina reaches zero.',
    },
    epic = {
        icon = '*', color = COLORS.epic, short = 'Epic catch',
        detail = 'An exceptional target is hooked. Treat it as a difficult catch with elevated tackle risk.',
    },
};

local HOTKEY_OPTIONS = {};
for _, modifier in ipairs({ '', 'Ctrl+', 'Alt+', 'Shift+' }) do
    for _, key in ipairs({ '1', '2', '3', '4', '5', '6', '7', '8', '9', '0' }) do
        table.insert(HOTKEY_OPTIONS, modifier .. key);
    end
end

local state = {
    active = false,
    rod_id = nil,
    bait_id = nil,
    window_x = 10,
    window_y = 680,
    unlocked = false,
    item_cache = nil,
    item_cache_at = 0,
    last_catch_name = nil,
    last_catch_id = nil,
    catch_resolve_until = 0,
    catch_resolve_next = 0,
    feeling_key = nil,
    feeling_message = nil,
    skill_level = nil,
    skill_tenths = 0,
    last_skill_gain = nil,
    item_textures = {},
    item_texture_handles = {},
    d3d = nil,
    d3d_device = nil,
    shortcut_slot = 2,
    shortcut_combo = '2',
    config_visible = T{ false },
    catches_visible = T{ false },
};

local function log_info(message)
    print(chat.header(addon.name):append(chat.message(message)));
end

local function log_error(message)
    print(chat.header(addon.name):append(chat.error(message)));
end

local function safe_read(reader, default)
    local ok, value = pcall(reader);
    if (ok and value ~= nil) then
        return value;
    end
    return default;
end

local function resource_name(resource)
    if (resource == nil) then
        return '';
    end

    local name = safe_read(function () return resource.Name; end, nil);
    if (type(name) == 'string') then
        return name:gsub('%z', '');
    end
    if (name ~= nil) then
        local localized = safe_read(function () return name[1]; end, nil);
        if (type(localized) == 'string') then
            return localized:gsub('%z', '');
        end
    end
    return '';
end

local function resource_description(resource)
    local description = safe_read(function () return resource.Description; end, nil);
    if (type(description) == 'string') then
        return description:gsub('%z', '');
    end
    if (description ~= nil) then
        local localized = safe_read(function () return description[1]; end, nil);
        if (type(localized) == 'string') then
            return localized:gsub('%z', '');
        end
    end
    return '';
end

local function current_fishing_level()
    local craft = safe_read(function ()
        return AshitaCore:GetMemoryManager():GetPlayer():GetCraftSkill(0);
    end, nil);
    local value = craft ~= nil and tonumber(safe_read(function () return craft:GetSkill(); end, nil)) or nil;
    return value ~= nil and math.max(0, math.floor(value)) or nil;
end

local function sync_fishing_skill()
    local actual = current_fishing_level();
    if (actual == nil) then
        return;
    end
    if (state.skill_level ~= actual) then
        state.skill_level = actual;
        state.skill_tenths = 0;
        state.last_skill_gain = nil;
    end
end

local save_state;

local function valid_shortcut_combo(value)
    local requested = tostring(value or '');
    for _, combo in ipairs(HOTKEY_OPTIONS) do
        if (combo:lower() == requested:lower()) then
            return combo;
        end
    end
    return nil;
end

local function copy_event_string(target, value, maximum)
    local text = tostring(value or ''):sub(1, maximum);
    if (#text > 0) then
        ffi.copy(target, text, #text);
    end
end

local function publish_shortcut(active)
    local payload = ffi.new('ashitabars_slot_overlay_event_t');
    payload.version = 1;
    payload.active = active and 1 or 0;
    payload.index = math.max(1, math.min(10, math.floor(tonumber(state.shortcut_slot) or 2)));
    copy_event_string(payload.owner, 'ashitafishing', 31);
    copy_event_string(payload.bar_key, 'main', 15);
    copy_event_string(payload.row_id, 'base', 15);
    copy_event_string(payload.combo, state.shortcut_combo or '2', 31);
    copy_event_string(payload.label, 'Cast', 31);
    copy_event_string(payload.command, '/afishing cast', 127);
    copy_event_string(payload.icon, 'fish', 31);
    local data = ffi.string(payload, ffi.sizeof(payload)):totable();
    AshitaCore:GetPluginManager():RaiseEvent('ashitabars_slot_overlay_v1', data);
end

local function update_shortcut(slot, combo)
    publish_shortcut(false);
    state.shortcut_slot = math.max(1, math.min(10, math.floor(tonumber(slot) or state.shortcut_slot or 2)));
    state.shortcut_combo = valid_shortcut_combo(combo) or state.shortcut_combo or '2';
    save_state();
    if (state.active) then
        publish_shortcut(true);
    end
end

local function config_dir()
    local install_path = safe_read(function () return AshitaCore:GetInstallPath(); end, nil);
    if (type(install_path) ~= 'string' or install_path == '') then
        return nil;
    end
    if (not install_path:match('[\\/]$')) then
        install_path = install_path .. '\\';
    end
    return install_path .. 'config\\addons\\ashitafishing\\';
end

local function ensure_config_dir()
    local install_path = safe_read(function () return AshitaCore:GetInstallPath(); end, nil);
    if (type(install_path) ~= 'string' or install_path == '') then
        return false, 'Ashita install path is unavailable.';
    end
    if (not install_path:match('[\\/]$')) then
        install_path = install_path .. '\\';
    end
    if (ashita == nil or ashita.fs == nil) then
        return false, 'Ashita filesystem helpers are unavailable.';
    end

    local addons_dir = install_path .. 'config\\addons\\';
    local dir = addons_dir .. 'ashitafishing\\';
    if (not ashita.fs.exists(addons_dir)) then
        ashita.fs.create_dir(addons_dir);
    end
    if (not ashita.fs.exists(dir)) then
        ashita.fs.create_dir(dir);
    end
    return true, dir;
end

local function serialize_state()
    local lines = {
        '-- Generated by AshitaFishing. Fishing mode itself always starts off.',
        'return {',
        ('    window_x = %d,'):fmt(math.floor(tonumber(state.window_x) or 10)),
        ('    window_y = %d,'):fmt(math.floor(tonumber(state.window_y) or 680)),
        ('    skill_level = %d,'):fmt(math.floor(tonumber(state.skill_level) or 0)),
        ('    skill_tenths = %d,'):fmt(math.max(0, math.min(9, math.floor(tonumber(state.skill_tenths) or 0)))),
        ('    shortcut_slot = %d,'):fmt(math.max(1, math.min(10, math.floor(tonumber(state.shortcut_slot) or 2)))),
        ('    shortcut_combo = %q,'):fmt(valid_shortcut_combo(state.shortcut_combo) or '2'),
    };
    if (tonumber(state.rod_id) ~= nil) then
        table.insert(lines, ('    rod_id = %d,'):fmt(math.floor(tonumber(state.rod_id))));
    end
    if (tonumber(state.bait_id) ~= nil) then
        table.insert(lines, ('    bait_id = %d,'):fmt(math.floor(tonumber(state.bait_id))));
    end
    if (tonumber(state.last_catch_id) ~= nil) then
        table.insert(lines, ('    last_catch_id = %d,'):fmt(math.floor(tonumber(state.last_catch_id))));
    end
    if (type(state.last_catch_name) == 'string') then
        table.insert(lines, ('    last_catch_name = %q,'):fmt(state.last_catch_name));
    end
    if (type(state.feeling_key) == 'string' and FEELINGS[state.feeling_key] ~= nil) then
        table.insert(lines, ('    feeling_key = %q,'):fmt(state.feeling_key));
    end
    if (type(state.feeling_message) == 'string') then
        table.insert(lines, ('    feeling_message = %q,'):fmt(state.feeling_message));
    end
    table.insert(lines, '}');
    table.insert(lines, '');
    return table.concat(lines, '\n');
end

save_state = function ()
    local ok, dir_or_error = ensure_config_dir();
    if (not ok) then
        log_error('Could not save state: ' .. tostring(dir_or_error));
        return false;
    end

    local file, open_error = io.open(dir_or_error .. 'state.lua', 'wb');
    if (file == nil) then
        log_error('Could not save state: ' .. tostring(open_error));
        return false;
    end
    local wrote, write_error = file:write(serialize_state());
    file:close();
    if (not wrote) then
        log_error('Could not save state: ' .. tostring(write_error));
        return false;
    end
    return true;
end

local function load_state()
    state.active = false;
    local dir = config_dir();
    if (dir == nil) then
        return;
    end
    local chunk = loadfile(dir .. 'state.lua');
    local migrated = false;
    if (chunk == nil) then
        local legacy_path = dir:gsub('ashitafishing[\\/]$', 'ashitabars\\') .. 'fishing_state.lua';
        chunk = loadfile(legacy_path);
        migrated = chunk ~= nil;
    end
    if (chunk == nil) then
        return;
    end
    local ok, saved = pcall(chunk);
    if (not ok or type(saved) ~= 'table') then
        log_error('Ignored invalid saved state.');
        return;
    end
    local rod_id = tonumber(saved.rod_id);
    local bait_id = tonumber(saved.bait_id);
    local window_x = tonumber(saved.window_x);
    local window_y = tonumber(saved.window_y);
    state.rod_id = rod_id ~= nil and rod_id > 0 and math.floor(rod_id) or nil;
    state.bait_id = bait_id ~= nil and bait_id > 0 and math.floor(bait_id) or nil;
    state.window_x = window_x ~= nil and math.floor(window_x) or state.window_x;
    state.window_y = window_y ~= nil and math.floor(window_y) or state.window_y;
    state.last_catch_id = tonumber(saved.last_catch_id);
    state.last_catch_name = type(saved.last_catch_name) == 'string' and saved.last_catch_name or nil;
    state.feeling_key = type(saved.feeling_key) == 'string' and FEELINGS[saved.feeling_key] ~= nil and saved.feeling_key or nil;
    state.feeling_message = type(saved.feeling_message) == 'string' and saved.feeling_message or nil;
    state.skill_level = tonumber(saved.skill_level) ~= nil and math.floor(tonumber(saved.skill_level)) or nil;
    state.skill_tenths = math.max(0, math.min(9, math.floor(tonumber(saved.skill_tenths) or 0)));
    state.shortcut_slot = math.max(1, math.min(10, math.floor(tonumber(saved.shortcut_slot) or 2)));
    state.shortcut_combo = valid_shortcut_combo(saved.shortcut_combo) or '2';
    sync_fishing_skill();
    if (migrated) then
        save_state();
        log_info('Migrated the prior AshitaBars rod and bait selection.');
    end
end

local function queue_command(command)
    local ok, command_error = pcall(function ()
        AshitaCore:GetChatManager():QueueCommand(1, command);
    end);
    if (not ok) then
        log_error(('Could not queue %s: %s'):fmt(command, tostring(command_error)));
        return false;
    end
    return true;
end

local function scan_items(force)
    local now = os.clock();
    if (not force and state.item_cache ~= nil and (now - state.item_cache_at) <= CONSTANTS.cache_seconds) then
        return state.item_cache.rods, state.item_cache.baits;
    end

    local rods = {};
    local baits = {};
    local rod_lookup = {};
    local bait_lookup = {};
    local inventory = safe_read(function () return AshitaCore:GetMemoryManager():GetInventory(); end, nil);
    local resources = safe_read(function () return AshitaCore:GetResourceManager(); end, nil);

    if (inventory ~= nil and resources ~= nil) then
        for _, container_id in ipairs(CONSTANTS.equip_containers) do
            local max = tonumber(safe_read(function () return inventory:GetContainerCountMax(container_id); end, 0)) or 0;
            for slot = 0, max do
                local item = safe_read(function () return inventory:GetContainerItem(container_id, slot); end, nil);
                local item_id = item ~= nil and tonumber(item.Id) or nil;
                local count = item ~= nil and tonumber(item.Count) or 0;
                if (item_id ~= nil and item_id > 0 and item_id ~= 65535 and count > 0) then
                    local resource = safe_read(function () return resources:GetItemById(item_id); end, nil);
                    local skill = tonumber(resource ~= nil and safe_read(function () return resource.Skill; end, nil));
                    local slots = tonumber(resource ~= nil and safe_read(function () return resource.Slots; end, 0)) or 0;
                    local name = resource_name(resource);
                    local target = nil;
                    local lookup = nil;
                    if (skill == CONSTANTS.fishing_skill_id and bit.band(slots, CONSTANTS.range_slot_mask) ~= 0) then
                        target = rods;
                        lookup = rod_lookup;
                    elseif (skill == CONSTANTS.fishing_skill_id and bit.band(slots, CONSTANTS.ammo_slot_mask) ~= 0) then
                        target = baits;
                        lookup = bait_lookup;
                    end

                    if (target ~= nil and name ~= '') then
                        if (lookup[item_id] ~= nil) then
                            lookup[item_id].count = lookup[item_id].count + count;
                        else
                            local option = { id = item_id, name = name, count = count };
                            lookup[item_id] = option;
                            table.insert(target, option);
                        end
                    end
                end
            end
        end
    end

    local function sort_options(left, right)
        if (left.name:lower() == right.name:lower()) then
            return left.id < right.id;
        end
        return left.name:lower() < right.name:lower();
    end
    table.sort(rods, sort_options);
    table.sort(baits, sort_options);
    state.item_cache = { rods = rods, baits = baits };
    state.item_cache_at = now;
    return rods, baits;
end

local function option_by_id(options, item_id)
    item_id = tonumber(item_id);
    for _, option in ipairs(options or {}) do
        if (tonumber(option.id) == item_id) then
            return option;
        end
    end
    return nil;
end

local function preferred_option(options, preferred_name)
    for _, option in ipairs(options or {}) do
        if (option.name:lower() == preferred_name:lower()) then
            return option;
        end
    end
    return options ~= nil and options[1] or nil;
end

local function ensure_selection()
    local rods, baits = scan_items(true);
    local rod = option_by_id(rods, state.rod_id);
    local bait = option_by_id(baits, state.bait_id);
    if (rod == nil and state.rod_id == nil) then
        rod = preferred_option(rods, 'Halcyon Rod');
        state.rod_id = rod ~= nil and rod.id or nil;
    end
    if (bait == nil and state.bait_id == nil) then
        bait = preferred_option(baits, 'Insect Ball');
        state.bait_id = bait ~= nil and bait.id or nil;
    end
    return rod, bait, rods, baits;
end

local function toggle_fishing()
    if (state.active) then
        if (queue_command('/lac fwd fishoff')) then
            state.active = false;
            publish_shortcut(false);
        end
        return;
    end

    local rod, bait = ensure_selection();
    if (rod == nil) then
        log_error('No owned fishing rod was found in Inventory or Wardrobes.');
        return;
    end
    if (bait == nil) then
        log_error('No owned bait or lure was found in Inventory or Wardrobes.');
        return;
    end
    if (queue_command(('/lac fwd fishon %d %d'):fmt(rod.id, bait.id))) then
        state.active = true;
        publish_shortcut(true);
        save_state();
    end
end

local function cast_once()
    if (not state.active) then
        log_error('Fishing mode is off. Turn it on before casting.');
        return false;
    end
    return queue_command('/fish');
end

local function select_item(kind, option)
    if (kind == 'rod') then
        state.rod_id = option.id;
    else
        state.bait_id = option.id;
    end
    save_state();
    if (state.active) then
        local command = kind == 'rod'
            and ('/lac fwd fishrod %d'):fmt(option.id)
            or ('/lac fwd fishbait %d'):fmt(option.id);
        queue_command(command);
    end
end

local function option_label(option, fallback, show_count)
    if (option == nil) then
        return fallback;
    end
    if (show_count) then
        return ('%s x%d'):fmt(option.name, option.count);
    end
    return option.name;
end

local function render_selector(kind, options, selected, width)
    local fallback = kind == 'rod' and 'Select rod' or 'Select bait/lure';
    imgui.SetNextItemWidth(width);
    if (imgui.BeginCombo(('##ashitafishing_%s'):fmt(kind), option_label(selected, fallback, kind ~= 'rod'))) then
        if (#options == 0) then
            imgui.TextDisabled(kind == 'rod' and 'No fishing rods found.' or 'No bait or lures found.');
        end
        for _, option in ipairs(options) do
            local selected_now = selected ~= nil and selected.id == option.id;
            local label = option_label(option, option.name, kind ~= 'rod');
            if (imgui.Selectable(('%s##ashitafishing_%s_%d'):fmt(label, kind, option.id), selected_now)) then
                select_item(kind, option);
            end
        end
        imgui.EndCombo();
    end
end

local function ensure_texture_state()
    if (state.d3d == nil) then
        local ok, d3d = pcall(require, 'd3d8');
        if (not ok or d3d == nil) then
            state.d3d = false;
            return false;
        end
        state.d3d = d3d;
        state.d3d_device = d3d.get_device();
    end
    return state.d3d ~= false and state.d3d_device ~= nil;
end

local function item_icon_handle(item_id)
    item_id = tonumber(item_id);
    if (item_id == nil or item_id <= 0) then return nil; end
    if (state.item_texture_handles[item_id] ~= nil) then return state.item_texture_handles[item_id]; end
    if (state.item_textures[item_id] == false or not ensure_texture_state()) then return nil; end

    local resource = safe_read(function () return AshitaCore:GetResourceManager():GetItemById(item_id); end, nil);
    local image_size = resource ~= nil and tonumber(safe_read(function () return resource.ImageSize; end, nil)) or nil;
    local bitmap = resource ~= nil and safe_read(function () return resource.Bitmap; end, nil) or nil;
    if (bitmap == nil or image_size == nil or image_size <= 0) then
        state.item_textures[item_id] = false;
        return nil;
    end

    local ok, handle = pcall(function ()
        local texture_ptr = ffi.new('IDirect3DTexture8*[1]');
        local result = ffi.C.D3DXCreateTextureFromFileInMemoryEx(
            state.d3d_device, bitmap, image_size, 0xFFFFFFFF, 0xFFFFFFFF, 1, 0,
            ffi.C.D3DFMT_A8R8G8B8, ffi.C.D3DPOOL_MANAGED, ffi.C.D3DX_DEFAULT,
            ffi.C.D3DX_DEFAULT, 0xFF000000, nil, nil, texture_ptr);
        if (result ~= ffi.C.S_OK) then return nil; end
        local texture = state.d3d.gc_safe_release(ffi.cast('IDirect3DTexture8*', texture_ptr[0]));
        state.item_textures[item_id] = texture;
        state.item_texture_handles[item_id] = tonumber(ffi.cast('uint32_t', texture));
        return state.item_texture_handles[item_id];
    end);
    if (not ok or handle == nil) then state.item_textures[item_id] = false; return nil; end
    return handle;
end

local function resolve_last_catch()
    if (state.last_catch_id ~= nil or state.last_catch_name == nil or os.clock() > state.catch_resolve_until) then return; end
    if (os.clock() < state.catch_resolve_next) then return; end
    state.catch_resolve_next = os.clock() + 0.25;
    local inventory = safe_read(function () return AshitaCore:GetMemoryManager():GetInventory(); end, nil);
    local resources = safe_read(function () return AshitaCore:GetResourceManager(); end, nil);
    if (inventory == nil or resources == nil) then return; end
    local target = state.last_catch_name:lower();
    local max = tonumber(safe_read(function () return inventory:GetContainerCountMax(0); end, 0)) or 0;
    for slot = 0, max do
        local item = safe_read(function () return inventory:GetContainerItem(0, slot); end, nil);
        local id = item ~= nil and tonumber(item.Id) or nil;
        if (id ~= nil and id > 0 and id ~= 65535) then
            local resource = safe_read(function () return resources:GetItemById(id); end, nil);
            if (resource_name(resource):lower() == target) then
                state.last_catch_id = id;
                save_state();
                return;
            end
        end
    end
end

local function render_catch_icon()
    local handle = item_icon_handle(state.last_catch_id);
    if (handle ~= nil) then
        imgui.Image(handle, { 34, 34 });
    else
        imgui.PushStyleColor(IMGUI.col_button, COLORS.unknown);
        imgui.Button(state.last_catch_name ~= nil and '?' or '--', { 34, 34 });
        imgui.PopStyleColor();
    end
    if (imgui.IsItemHovered()) then
        if (state.last_catch_name == nil) then
            imgui.SetTooltip('Last catch\nNothing caught yet.');
        else
            local description = '';
            if (state.last_catch_id ~= nil) then
                local resource = safe_read(function () return AshitaCore:GetResourceManager():GetItemById(state.last_catch_id); end, nil);
                description = resource_description(resource);
            end
            imgui.SetTooltip(('Last catch\n%s%s'):fmt(state.last_catch_name, description ~= '' and ('\n' .. description) or ''));
        end
    end
end

local function render_feeling_icon()
    local feeling = FEELINGS[state.feeling_key] or { icon = '?', color = COLORS.unknown, short = 'No feeling yet', detail = 'Hook a fish to record its feeling.' };
    imgui.PushStyleColor(IMGUI.col_button, feeling.color);
    imgui.PushStyleColor(IMGUI.col_button_hovered, feeling.color);
    imgui.PushStyleColor(IMGUI.col_button_active, feeling.color);
    imgui.Button(feeling.icon, { 34, 34 });
    imgui.PopStyleColor(3);
    if (imgui.IsItemHovered()) then
        local message = state.feeling_message or 'No fishing feeling has appeared yet.';
        imgui.SetTooltip(('%s\n\n%s'):fmt(message, feeling.detail));
    end
end

local function render_skill_progress()
    sync_fishing_skill();
    local level = tonumber(state.skill_level) or 0;
    local tenths = math.max(0, math.min(9, tonumber(state.skill_tenths) or 0));
    imgui.TextColored(COLORS.muted, ('Fishing %d.%d'):fmt(level, tenths));
    imgui.SameLine(0, 8);
    imgui.PushStyleColor(IMGUI.col_plot_histogram, COLORS.progress);
    imgui.ProgressBar(tenths / 10, { 245, 3 }, '');
    imgui.PopStyleColor();
    if (imgui.IsItemHovered()) then
        imgui.SetTooltip('The whole-number skill comes from the game. Decimal progress is tracked from skill-up messages.');
    end
    if (state.last_skill_gain ~= nil) then
        imgui.SameLine(0, 8);
        imgui.TextColored(COLORS.gold, ('+%.1f'):fmt(state.last_skill_gain));
    end
end

local function render_config_window()
    if (not state.config_visible[1]) then return; end
    local flags = bit.bor(IMGUI.window_always_auto_resize, IMGUI.window_no_saved_settings);
    if (imgui.Begin('AshitaFishing Settings###AshitaFishingSettings', state.config_visible, flags)) then
        imgui.TextColored(COLORS.gold, 'AshitaBars Cast shortcut');
        imgui.TextColored(COLORS.muted, 'Temporary while Fishing is On; saved buttons return when Off.');
        imgui.Separator();

        imgui.SetNextItemWidth(150);
        if (imgui.BeginCombo('Button##ashitafishing_shortcut_button', ('Main button %d'):fmt(state.shortcut_slot))) then
            for index = 1, 10 do
                if (imgui.Selectable(('Main button %d##ashitafishing_button_%d'):fmt(index, index), state.shortcut_slot == index)) then
                    update_shortcut(index, state.shortcut_combo);
                end
            end
            imgui.EndCombo();
        end

        imgui.SetNextItemWidth(150);
        if (imgui.BeginCombo('Hotkey##ashitafishing_shortcut_hotkey', state.shortcut_combo)) then
            for _, combo in ipairs(HOTKEY_OPTIONS) do
                if (imgui.Selectable(('%s##ashitafishing_hotkey_%s'):fmt(combo, combo), state.shortcut_combo == combo)) then
                    update_shortcut(state.shortcut_slot, combo);
                end
            end
            imgui.EndCombo();
        end

        imgui.TextColored(COLORS.muted, ('Fishing On: %s replaces Main button %d.'):fmt(state.shortcut_combo, state.shortcut_slot));
    end
    imgui.End();
end

local function current_zone_id()
    return tonumber(safe_read(function ()
        return AshitaCore:GetMemoryManager():GetParty():GetMemberZone(0);
    end, 0)) or 0;
end

local function current_zone_name(zone_id, fallback)
    local name = safe_read(function ()
        return AshitaCore:GetResourceManager():GetString('zones.names', zone_id);
    end, nil);
    if (type(name) == 'string' and name ~= '') then
        return name:gsub('%z', '');
    end
    return tostring(fallback or ('Zone %d'):fmt(zone_id)):gsub('_', ' ');
end

local function catch_count(zone)
    local count = 0;
    for _, area in ipairs(zone ~= nil and zone.areas or {}) do
        count = count + #(area.catches or {});
    end
    return count;
end

local function render_catalog_item(catch)
    local handle = tonumber(catch.id) ~= 65535 and item_icon_handle(catch.id) or nil;
    if (handle ~= nil) then
        imgui.Image(handle, { 22, 22 });
        imgui.SameLine(0, 5);
    end
    local label = catch.name .. (catch.quest_only == true and ' *' or '');
    imgui.Text(label);
    if (imgui.IsItemHovered()) then
        local resource = tonumber(catch.id) ~= 65535 and safe_read(function ()
            return AshitaCore:GetResourceManager():GetItemById(catch.id);
        end, nil) or nil;
        local description = resource_description(resource);
        imgui.SetTooltip(description ~= '' and (catch.name .. '\n' .. description) or catch.name);
    end
end

local function render_catches_window()
    if (not state.catches_visible[1]) then return; end
    imgui.SetNextWindowSize({ 680, 470 }, IMGUI.cond_first_use);
    local flags = IMGUI.window_no_saved_settings;
    if (imgui.Begin('Local Fishing Catches###AshitaFishingCatches', state.catches_visible, flags)) then
        local zone_id = current_zone_id();
        local zone = type(CATCH_DATA.zones) == 'table' and CATCH_DATA.zones[zone_id] or nil;
        local zone_name = current_zone_name(zone_id, zone ~= nil and zone.name or nil);
        sync_fishing_skill();
        imgui.TextColored(COLORS.gold, zone_name);
        imgui.SameLine(0, 12);
        imgui.TextColored(COLORS.muted, ('Fishing %d.%d'):fmt(tonumber(state.skill_level) or 0, tonumber(state.skill_tenths) or 0));

        if (zone == nil or catch_count(zone) == 0) then
            imgui.Separator();
            imgui.TextColored(COLORS.muted, 'No CatsEyeXI fishing catch table is available for this zone.');
        else
            imgui.TextColored(COLORS.muted, ('%d entries across %d fishing area%s'):fmt(
                catch_count(zone), #zone.areas, #zone.areas == 1 and '' or 's'));
            imgui.Separator();
            local table_flags = bit.bor(IMGUI.table_borders_inner_h, IMGUI.table_row_bg, IMGUI.table_scroll_y, IMGUI.table_sizing_stretch_prop);
            if (imgui.BeginTable('##ashitafishing_local_catches', 4, table_flags, { 0, 355 })) then
                imgui.TableSetupColumn('Fishing area');
                imgui.TableSetupColumn('Catch');
                imgui.TableSetupColumn('Skill cap / type');
                imgui.TableSetupColumn('Strongest bait affinity');
                imgui.TableSetupScrollFreeze(0, 1);
                imgui.TableHeadersRow();
                for _, area in ipairs(zone.areas) do
                    for _, catch in ipairs(area.catches or {}) do
                        imgui.TableNextRow();
                        imgui.TableSetColumnIndex(0);
                        imgui.Text(area.name);
                        imgui.TableSetColumnIndex(1);
                        render_catalog_item(catch);
                        imgui.TableSetColumnIndex(2);
                        if (catch.kind == 'fish' and tonumber(catch.skill) ~= nil) then
                            imgui.Text(('Cap %d'):fmt(tonumber(catch.skill)));
                        else
                            imgui.TextColored(COLORS.muted, catch.id == 65535 and 'Gil' or 'Item');
                        end
                        imgui.TableSetColumnIndex(3);
                        imgui.TextColored(COLORS.muted, type(catch.baits) == 'table' and #catch.baits > 0
                            and table.concat(catch.baits, ', ') or '-');
                    end
                end
                imgui.EndTable();
            end
            imgui.TextColored(COLORS.muted, '* Quest-only catch. Bait column shows the strongest server affinity, not a guaranteed bite.');
        end
        imgui.TextColored(COLORS.muted, CATCH_DATA.source or 'CatsEyeXI server fishing data');
    end
    imgui.End();
end

local function render_window()
    -- Fishing is launched from an AshitaBars global button. Keep the gameplay
    -- view completely clear while it is off, except when the user explicitly
    -- unlocks the window to reposition it.
    if (not state.active and not state.unlocked) then
        render_config_window();
        render_catches_window();
        return;
    end

    local flags = bit.bor(IMGUI.window_always_auto_resize, IMGUI.window_no_focus, IMGUI.window_no_saved_settings);
    if (not state.unlocked) then
        flags = bit.bor(flags, IMGUI.window_no_decoration, IMGUI.window_no_move);
        imgui.SetNextWindowPos({ state.window_x, state.window_y }, IMGUI.cond_always);
    else
        imgui.SetNextWindowPos({ state.window_x, state.window_y }, IMGUI.cond_first_use);
    end

    imgui.PushStyleColor(IMGUI.col_window_bg, COLORS.window_bg);
    imgui.PushStyleColor(IMGUI.col_border, COLORS.border);
    imgui.PushStyleColor(IMGUI.col_text, COLORS.text);
    imgui.PushStyleColor(IMGUI.col_frame_bg, COLORS.selector);
    imgui.PushStyleColor(IMGUI.col_frame_bg_hovered, COLORS.selector_hovered);
    imgui.PushStyleColor(IMGUI.col_frame_bg_active, COLORS.selector_active);
    imgui.PushStyleColor(IMGUI.col_header, COLORS.selector);
    imgui.PushStyleColor(IMGUI.col_header_hovered, COLORS.selector_hovered);
    imgui.PushStyleColor(IMGUI.col_header_active, COLORS.selector_active);
    if (imgui.Begin('AshitaFishing###AshitaFishing', true, flags)) then
        if (state.unlocked) then
            state.window_x, state.window_y = imgui.GetWindowPos();
            imgui.TextDisabled('Move this window, then use /afishing lock.');
        end

        if (state.active) then
            imgui.PushStyleColor(IMGUI.col_button, COLORS.enabled);
            imgui.PushStyleColor(IMGUI.col_button_hovered, COLORS.enabled_hovered);
            imgui.PushStyleColor(IMGUI.col_button_active, COLORS.enabled_active);
        else
            imgui.PushStyleColor(IMGUI.col_button, COLORS.button);
            imgui.PushStyleColor(IMGUI.col_button_hovered, COLORS.button_hovered);
            imgui.PushStyleColor(IMGUI.col_button_active, COLORS.button_active);
        end
        if (imgui.Button(state.active and 'Fishing\nOn' or 'Fishing\nOff', { 78, 48 })) then
            toggle_fishing();
        end
        imgui.PopStyleColor(3);
        if (imgui.IsItemHovered()) then
            imgui.SetTooltip(state.active and 'Disable fishing mode and restore normal gear.' or 'Equip the remembered fishing setup.');
        end

        if (state.active) then
            local rods, baits = scan_items(false);
            local selected_rod = option_by_id(rods, state.rod_id);
            local selected_bait = option_by_id(baits, state.bait_id);
            resolve_last_catch();

            imgui.SameLine(0, 10);
            imgui.BeginGroup();
            imgui.TextColored(COLORS.gold, 'Fishing setup');
            local feeling = FEELINGS[state.feeling_key];
            imgui.TextColored(COLORS.muted, feeling ~= nil and feeling.short or 'Waiting for a bite');
            imgui.EndGroup();

            imgui.SameLine(0, 16);
            render_catch_icon();
            imgui.SameLine(0, 6);
            render_feeling_icon();

            imgui.SameLine(0, 10);
            if (imgui.Button('Cfg', { 42, 48 })) then
                state.config_visible[1] = not state.config_visible[1];
            end
            if (imgui.IsItemHovered()) then
                imgui.SetTooltip('Choose the temporary AshitaBars button and hotkey.');
            end

            imgui.SameLine(0, 6);
            if (imgui.Button('Local', { 48, 48 })) then
                state.catches_visible[1] = not state.catches_visible[1];
            end
            if (imgui.IsItemHovered()) then
                imgui.SetTooltip('Show what the CatsEyeXI fishing table allows in this zone.');
            end

            imgui.SameLine(0, 6);
            imgui.PushStyleColor(IMGUI.col_button, COLORS.cast);
            imgui.PushStyleColor(IMGUI.col_button_hovered, COLORS.cast_hovered);
            imgui.PushStyleColor(IMGUI.col_button_active, COLORS.cast_active);
            if (imgui.Button('Cast', { 64, 48 })) then
                cast_once();
            end
            imgui.PopStyleColor(3);
            if (imgui.IsItemHovered()) then
                imgui.SetTooltip('Issue one attended /fish command.');
            end

            imgui.Separator();
            render_selector('rod', rods, selected_rod, 190);
            imgui.SameLine(0, 10);
            render_selector('bait', baits, selected_bait, 190);
            render_skill_progress();
        end
    end
    imgui.End();
    imgui.PopStyleColor(9);
    render_config_window();
    render_catches_window();
end

local function player_name()
    local party = safe_read(function () return AshitaCore:GetMemoryManager():GetParty(); end, nil);
    local name = party ~= nil and safe_read(function () return party:GetMemberName(0); end, nil) or nil;
    return type(name) == 'string' and name:gsub('%z', '') or nil;
end

local function normalized_message(value)
    local text = tostring(value or '');
    text = safe_read(function () return AshitaCore:GetChatManager():ParseAutoTranslate(text, true); end, text);
    text = safe_read(function () return text:strip_colors():strip_translate(true); end, text);
    text = text:gsub('\r', ' '):gsub('\n', ' '):gsub('%z', '');
    text = text:gsub('.', function (character)
        local value = character:byte();
        if (value ~= nil and value < 32 and value ~= 9) then return ''; end
        return character;
    end);
    text = text:gsub('^%s+', ''):gsub('%s+$', '');
    return text;
end

local function set_feeling(key, message)
    state.feeling_key = key;
    state.feeling_message = message;
    save_state();
end

local function process_fishing_message(value)
    local text = normalized_message(value);
    if (text == '') then return false; end
    local lower = text:lower();

    if (lower:find('something clamps onto your line ferociously', 1, true)) then
        set_feeling('monster', text); return true;
    elseif (lower:find('something caught the hook', 1, true)
            or lower:find('you feel something pulling at your line', 1, true)) then
        -- A normal fish or item bite starts a new feeling sequence. Clear a
        -- prior monster marker while waiting for the following feeling line.
        if (state.feeling_key == 'monster') then
            state.feeling_key = nil;
            state.feeling_message = nil;
            save_state();
        end
        return true;
    elseif (state.feeling_key == 'monster'
            and (lower:find('feeling about this one', 1, true)
                or lower:find('enough skill to reel this one in', 1, true)
                or lower:find('on the verge of an epic catch', 1, true))) then
        -- The game may follow a bite-type line with a general difficulty
        -- feeling. Keep the more useful monster classification visible.
        return true;
    elseif (lower:find('you have a good feeling about this one', 1, true)) then
        set_feeling('good', text); return true;
    elseif (lower:find('you have a bad feeling about this one', 1, true)) then
        set_feeling('bad', text); return true;
    elseif (lower:find('you have a terrible feeling about this one', 1, true)) then
        set_feeling('terrible', text); return true;
    elseif (lower:find("you don't know if you have enough skill to reel this one in", 1, true)) then
        set_feeling('uncertain', text); return true;
    elseif (lower:find("you're fairly sure you don't have enough skill to reel this one in", 1, true)) then
        set_feeling('fairly_sure', text); return true;
    elseif (lower:find("you're positive you don't have enough skill to reel this one in", 1, true)) then
        set_feeling('positive', text); return true;
    elseif (lower:find('on the verge of an epic catch', 1, true)) then
        set_feeling('epic', text); return true;
    end

    local who, catch_name = text:match('^([^%s]+) caught an? (.-)!$');
    local self = player_name();
    if (catch_name ~= nil and self ~= nil and who:lower() == self:lower()) then
        state.last_catch_name = catch_name;
        state.last_catch_id = nil;
        state.catch_resolve_until = os.clock() + 3.0;
        state.catch_resolve_next = 0;
        save_state();
        return true;
    end
    catch_name = text:match('^You caught an? (.-)!$');
    if (catch_name ~= nil) then
        state.last_catch_name = catch_name;
        state.last_catch_id = nil;
        state.catch_resolve_until = os.clock() + 3.0;
        state.catch_resolve_next = 0;
        save_state();
        return true;
    end

    local gain = text:match("^[^%s]+'s fishing skill rises ([%d%.]+) points?%.$");
    if (gain ~= nil) then
        gain = tonumber(gain);
        if (gain ~= nil) then
            sync_fishing_skill();
            state.skill_tenths = math.min(9, (tonumber(state.skill_tenths) or 0) + math.floor(gain * 10 + 0.5));
            state.last_skill_gain = gain;
            save_state();
        end
        return true;
    end

    local reached = text:match("^[^%s]+'s fishing skill reaches level (%d+)%.$");
    if (reached ~= nil) then
        state.skill_level = tonumber(reached);
        state.skill_tenths = 0;
        save_state();
        return true;
    end
    return false;
end

local function process_event_messages(e)
    local candidates = { e.message_modified, e.modified_message, e.message };
    local seen = {};
    for _, value in ipairs(candidates) do
        local text = tostring(value or '');
        if (text ~= '' and not seen[text]) then
            seen[text] = true;
            if (process_fishing_message(text)) then return; end
        end
    end
end

local function print_status()
    local rods, baits = scan_items(true);
    local rod = option_by_id(rods, state.rod_id);
    local bait = option_by_id(baits, state.bait_id);
    log_info(('Fishing %s; rod: %s; bait/lure: %s.'):fmt(
        state.active and 'on' or 'off',
        rod ~= nil and rod.name or 'not selected',
        bait ~= nil and bait.name or 'not selected'));
end

ashita.events.register('load', 'load_cb', function ()
    load_state();
    publish_shortcut(false);
    log_info(('Loaded. Fishing Cast uses AshitaBars Main button %d with %s while enabled.'):fmt(state.shortcut_slot, state.shortcut_combo));
end);

ashita.events.register('unload', 'unload_cb', function ()
    publish_shortcut(false);
    if (state.active) then
        queue_command('/lac fwd fishoff');
        state.active = false;
    end
    save_state();
end);

ashita.events.register('command', 'command_cb', function (e)
    local args = e.command:args();
    if (#args == 0) then
        return;
    end

    local root = args[1]:lower();
    if (root == '/lac' and #args >= 3 and tostring(args[2]):lower() == 'fwd') then
        local forwarded = tostring(args[3]):lower();
        if (forwarded == 'fishoff') then
            state.active = false;
            publish_shortcut(false);
        elseif (forwarded == 'fishon') then
            state.active = true;
            state.rod_id = tonumber(args[4]) or state.rod_id;
            state.bait_id = tonumber(args[5]) or state.bait_id;
            publish_shortcut(true);
        elseif (forwarded == 'fishrod') then
            state.rod_id = tonumber(args[4]) or state.rod_id;
        elseif (forwarded == 'fishbait') then
            state.bait_id = tonumber(args[4]) or state.bait_id;
        end
        return;
    end

    if (root ~= '/afishing' and root ~= '/ashitafishing') then
        return;
    end
    e.blocked = true;
    local command = tostring(args[2] or 'status'):lower();
    if (command == 'toggle') then
        toggle_fishing();
    elseif (command == 'on') then
        if (not state.active) then toggle_fishing(); end
    elseif (command == 'off') then
        if (state.active) then toggle_fishing(); end
    elseif (command == 'cast') then
        cast_once();
    elseif (command == 'catches' or command == 'local') then
        state.catches_visible[1] = not state.catches_visible[1];
    elseif (command == 'config' or command == 'settings') then
        state.config_visible[1] = not state.config_visible[1];
    elseif (command == 'button') then
        local requested = tonumber(args[3]);
        if (requested == nil or requested < 1 or requested > 10) then
            log_error('/afishing button expects a Main button number from 1 to 10.');
        else
            update_shortcut(requested, state.shortcut_combo);
            log_info(('Cast moved to AshitaBars Main button %d.'):fmt(state.shortcut_slot));
        end
    elseif (command == 'bind') then
        local requested = valid_shortcut_combo(args[3]);
        if (requested == nil) then
            log_error('/afishing bind expects 0-9, Ctrl+0-9, Alt+0-9, or Shift+0-9.');
        else
            update_shortcut(state.shortcut_slot, requested);
            log_info(('Cast hotkey set to %s while Fishing is On.'):fmt(state.shortcut_combo));
        end
    elseif (command == 'move' or command == 'unlock') then
        state.unlocked = true;
        log_info('Window unlocked. Move it, then use /afishing lock.');
    elseif (command == 'lock') then
        state.unlocked = false;
        save_state();
        log_info(('Window locked at %d, %d.'):fmt(state.window_x, state.window_y));
    elseif (command == 'reset') then
        state.window_x = 10;
        state.window_y = 680;
        state.unlocked = false;
        save_state();
        log_info('Window position reset.');
    elseif (command == 'status') then
        print_status();
    else
        log_info('Commands: /afishing toggle|on|off|cast|catches|config|button 1-10|bind <key>|move|lock|reset|status');
    end
end);

ashita.events.register('plugin_event', 'plugin_event_cb', function (e)
    if (e.name == 'ashitabars_slot_overlay_query_v1') then
        publish_shortcut(state.active);
    end
end);

ashita.events.register('text_in', 'text_in_cb', function (e)
    -- Replacement chat addons commonly block the original event after
    -- capturing it. It is still the authoritative game message; only ignore
    -- injected copies so skill gains cannot be counted twice.
    if (e.injected == true) then return; end
    process_event_messages(e);
end);

ashita.events.register('d3d_present', 'present_cb', function ()
    render_window();
end);
