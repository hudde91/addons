# Installerar addonsen i WoW Forever genom att skapa junctions (mapplänkar)
# från _forever_\Interface\AddOns till mapparna i det här repot.
# Junctions kräver inte administratörsrättigheter.
#
# Användning:
#   powershell -ExecutionPolicy Bypass -File .\install.ps1
#   powershell -ExecutionPolicy Bypass -File .\install.ps1 -WowPath "D:\Games\World of Warcraft"
#   powershell -ExecutionPolicy Bypass -File .\install.ps1 -Copy   # kopiera i stället för att länka

param(
    [string]$WowPath = "C:\Program Files (x86)\World of Warcraft",
    [string]$Flavor = "_forever_",
    [switch]$Copy
)

$ErrorActionPreference = "Stop"
$Addons = @("CraftLeveler", "GatherTools", "WarlockPvP")
$RepoRoot = $PSScriptRoot
$AddOnsDir = Join-Path $WowPath "$Flavor\Interface\AddOns"

if (-not (Test-Path (Join-Path $WowPath $Flavor))) {
    Write-Host "Hittar inte $(Join-Path $WowPath $Flavor)." -ForegroundColor Red
    Write-Host "Starta WoW Forever en gång, eller ange rätt sökväg med -WowPath." -ForegroundColor Red
    exit 1
}

New-Item -ItemType Directory -Force -Path $AddOnsDir | Out-Null

foreach ($name in $Addons) {
    $source = Join-Path $RepoRoot $name
    $target = Join-Path $AddOnsDir $name

    if (-not (Test-Path $source)) {
        Write-Host "Saknas i repot: $name" -ForegroundColor Yellow
        continue
    }

    if (Test-Path $target) {
        $item = Get-Item $target -Force
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            # Gammal länk: ta bort bara länken, inte innehållet.
            $item.Delete()
        } else {
            $backup = "$target.backup-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
            Rename-Item -Path $target -NewName (Split-Path $backup -Leaf)
            Write-Host "Befintlig mapp flyttad till $backup" -ForegroundColor Yellow
        }
    }

    if ($Copy) {
        Copy-Item -Path $source -Destination $target -Recurse
        Write-Host "Kopierade $name" -ForegroundColor Green
    } else {
        New-Item -ItemType Junction -Path $target -Target $source | Out-Null
        Write-Host "Länkade $name -> $source" -ForegroundColor Green
    }
}

Write-Host ""
Write-Host "Klart. Starta om WoW (eller /reload om spelet redan är igång och addonsen fanns förut)."
if (-not $Copy) {
    Write-Host "Uppdatera senare med: git pull"
}
