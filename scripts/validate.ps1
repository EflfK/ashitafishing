$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$addon = Join-Path $root 'ashitafishing\ashitafishing.lua'
$readme = Join-Path $root 'README.md'
$catchData = Join-Path $root 'ashitafishing\data\catches.lua'
$catchGenerator = Join-Path $root 'scripts\generate_catch_data.py'

foreach ($path in @($addon, $readme, $catchData, $catchGenerator)) {
    if (-not (Test-Path -LiteralPath $path)) {
        throw "Missing required file: $path"
    }
}

$lua = Get-Content -LiteralPath $addon -Raw
$readmeText = Get-Content -LiteralPath $readme -Raw

foreach ($needle in @(
    "addon.name      = 'ashitafishing'",
    "('/lac fwd fishon %d %d')",
    "'/lac fwd fishoff'",
    "('/lac fwd fishrod %d')",
    "('/lac fwd fishbait %d')",
    "queue_command('/fish')",
    "'Fishing\nOn'",
    'if (not state.active and not state.unlocked) then',
    "'Fishing setup'",
    'render_catch_icon()',
    'render_feeling_icon()',
    "icon = 'M', color = COLORS.monster, short = 'Monster hooked'",
    "lower:find('something clamps onto your line ferociously', 1, true)",
    "state.feeling_key == 'monster'",
    'render_skill_progress()',
    "ashita.events.register('text_in'",
    "if (e.injected == true) then return; end",
    'ParseAutoTranslate(text, true)',
    'strip_colors():strip_translate(true)',
    'D3DXCreateTextureFromFileInMemoryEx',
    'imgui.ProgressBar',
    'ashitabars_slot_overlay_event_t',
    "RaiseEvent('ashitabars_slot_overlay_v1'",
    "e.name == 'ashitabars_slot_overlay_query_v1'",
    "copy_event_string(payload.command, '/afishing cast'",
    "elseif (command == 'cast') then",
    "elseif (command == 'catches' or command == 'local') then",
    "'Local Fishing Catches###AshitaFishingCatches'",
    "imgui.Button('Local'",
    "pcall(require, 'data.catches')",
    "elseif (command == 'config' or command == 'settings') then",
    "elseif (command == 'button') then",
    "elseif (command == 'bind') then",
    "'AshitaBars Cast shortcut'",
    "imgui.Separator()",
    'CONSTANTS.equip_containers',
    "'state.lua'",
    "ashita.events.register('d3d_present'"
)) {
    if (-not $lua.Contains($needle)) {
        throw "Expected attended fishing pattern not found: $needle"
    }
}

foreach ($forbidden in @('AddOutgoingPacket', 'ashita.memory.write_', 'SetTargetIndex', '/wait', 'os.execute')) {
    if ($lua.Contains($forbidden)) {
        throw "Forbidden automation or unsafe surface found: $forbidden"
    }
}

if ($lua.Contains('if (e.blocked or e.injected == true)')) {
    throw 'Fishing messages must not be discarded merely because a replacement chat addon blocked native display.'
}

foreach ($needle in @('one `/fish` command', 'Fishing off: renders no persistent window', '`Fishing / On`', 'latest-catch tile', 'decimal progress', 'runtime overlay only', 'Local catch catalog', '`/afishing catches`', '`/afishing cast`', '`/afishing move`')) {
    if (-not $readmeText.Contains($needle)) {
        throw "Expected documentation not found: $needle"
    }
}

$catchText = Get-Content -LiteralPath $catchData -Raw
foreach ($needle in @("[239] = { name = 'Windurst_Walls'", "name = 'Crayfish'", "name = 'Moat Carp'", "name = 'Rusty Subligar'", "source = 'CatsEyeXI server SQL (base branch)'")) {
    if (-not $catchText.Contains($needle)) {
        throw "Expected CatsEyeXI catch data not found: $needle"
    }
}

Write-Host 'AshitaFishing validation passed.'
