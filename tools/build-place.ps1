# Builds build/StealAPeptide.rbxlx straight from src/ with the same file->instance rules Rojo uses,
# so the game can be opened in Roblox Studio before Rojo is installed.
#   init.server.luau -> the folder becomes a Script      *.server.luau -> Script
#   init.client.luau -> the folder becomes a LocalScript *.client.luau -> LocalScript
#   init.luau        -> the folder becomes a ModuleScript *.luau       -> ModuleScript
# Usage (from the repo root):  powershell -ExecutionPolicy Bypass -File tools/build-place.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$src = Join-Path $root 'src'
$outDir = Join-Path $root 'build'
$out = Join-Path $outDir 'StealAPeptide.rbxlx'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$script:ref = 0
$sb = New-Object System.Text.StringBuilder

function Esc([string]$s) { return [System.Security.SecurityElement]::Escape($s) }
function NextRef { $script:ref++; return "RBX$($script:ref)" }

function Write-Script([string]$class, [string]$name, [string]$source, [string]$childDir) {
    $cdata = $source.Replace(']]>', ']]]]><![CDATA[>')
    [void]$sb.Append("<Item class=`"$class`" referent=`"$(NextRef)`"><Properties>")
    [void]$sb.Append("<string name=`"Name`">$(Esc $name)</string>")
    [void]$sb.Append("<ProtectedString name=`"Source`"><![CDATA[$cdata]]></ProtectedString>")
    [void]$sb.Append("</Properties>")
    if ($childDir) { Write-Children $childDir }
    [void]$sb.Append("</Item>`n")
}

function Read-Source([string]$path) { return [System.IO.File]::ReadAllText($path, $utf8) }

function Write-Dir([string]$dir, [string]$name) {
    $initServer = Join-Path $dir 'init.server.luau'
    $initClient = Join-Path $dir 'init.client.luau'
    $initModule = Join-Path $dir 'init.luau'
    if (Test-Path $initServer) { Write-Script 'Script' $name (Read-Source $initServer) $dir }
    elseif (Test-Path $initClient) { Write-Script 'LocalScript' $name (Read-Source $initClient) $dir }
    elseif (Test-Path $initModule) { Write-Script 'ModuleScript' $name (Read-Source $initModule) $dir }
    else {
        [void]$sb.Append("<Item class=`"Folder`" referent=`"$(NextRef)`"><Properties><string name=`"Name`">$(Esc $name)</string></Properties>")
        Write-Children $dir
        [void]$sb.Append("</Item>`n")
    }
}

function Write-Children([string]$dir) {
    foreach ($item in Get-ChildItem -LiteralPath $dir | Sort-Object Name) {
        if ($item.PSIsContainer) { Write-Dir $item.FullName $item.Name; continue }
        $n = $item.Name
        if ($n -like 'init.*') { continue }
        if ($n -like '*.server.luau') { Write-Script 'Script' ($n -replace '\.server\.luau$', '') (Read-Source $item.FullName) '' }
        elseif ($n -like '*.client.luau') { Write-Script 'LocalScript' ($n -replace '\.client\.luau$', '') (Read-Source $item.FullName) '' }
        elseif ($n -like '*.luau') { Write-Script 'ModuleScript' ($n -replace '\.luau$', '') (Read-Source $item.FullName) '' }
    }
}

[void]$sb.Append('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">' + "`n")

[void]$sb.Append("<Item class=`"Workspace`" referent=`"$(NextRef)`"><Properties><string name=`"Name`">Workspace</string><bool name=`"StreamingEnabled`">false</bool></Properties></Item>`n")

[void]$sb.Append("<Item class=`"ReplicatedStorage`" referent=`"$(NextRef)`"><Properties><string name=`"Name`">ReplicatedStorage</string></Properties>")
Write-Dir (Join-Path $src 'shared') 'Shared'
[void]$sb.Append("</Item>`n")

[void]$sb.Append("<Item class=`"ServerScriptService`" referent=`"$(NextRef)`"><Properties><string name=`"Name`">ServerScriptService</string></Properties>")
Write-Dir (Join-Path $src 'server') 'Server'
[void]$sb.Append("</Item>`n")

[void]$sb.Append("<Item class=`"StarterPlayer`" referent=`"$(NextRef)`"><Properties><string name=`"Name`">StarterPlayer</string></Properties>")
[void]$sb.Append("<Item class=`"StarterPlayerScripts`" referent=`"$(NextRef)`"><Properties><string name=`"Name`">StarterPlayerScripts</string></Properties>")
Write-Dir (Join-Path $src 'client') 'Client'
[void]$sb.Append("</Item></Item>`n")

[void]$sb.Append('</roblox>')

New-Item -ItemType Directory -Force $outDir | Out-Null
[System.IO.File]::WriteAllText($out, $sb.ToString(), $utf8)
Write-Host "Built $out ($script:ref instances)"
