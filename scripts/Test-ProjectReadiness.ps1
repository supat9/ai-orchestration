#Requires -Version 7
<#
.SYNOPSIS
  เฟส 0: เช็คว่าแต่ละโปรเจกต์ใน config/projects.json พร้อมให้ agent ทำงานหรือยัง (อ่านอย่างเดียว)
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'

$root = Split-Path $PSScriptRoot -Parent
$config = Get-Content (Join-Path $root 'config/projects.json') -Raw | ConvertFrom-Json

$rows = foreach ($p in $config.projects) {
    $path = [IO.Path]::GetFullPath((Join-Path $root $config.baseDir $p.path))
    $exists = Test-Path $path
    $isGit = $exists -and (git -C $path rev-parse --is-inside-work-tree 2>$null) -eq 'true'
    $remote = if ($isGit) { git -C $path remote get-url origin 2>$null } else { $null }
    $dirty = if ($isGit) { @(git -C $path status --porcelain 2>$null).Count } else { $null }
    $claudeMd = Join-Path $path 'CLAUDE.md'
    $claudeOk = (Test-Path $claudeMd) -and ((Get-Content $claudeMd -Raw) -match '@AGENTS\.md')

    [pscustomobject]@{
        Project   = $p.name
        Exists    = $exists
        Git       = $isGit
        Remote    = if ($remote) { $remote -replace '^https://github.com/', '' -replace '\.git$', '' } else { '-' }
        Dirty     = $dirty
        AGENTS    = Test-Path (Join-Path $path 'AGENTS.md')
        CLAUDE    = $claudeOk
        MCP       = Test-Path (Join-Path $path '.mcp.json')
        Check     = [bool]$p.check
        Push      = $p.push
    }
}

$rows | Format-Table -AutoSize

$notReady = $rows | Where-Object { -not ($_.Git -and $_.AGENTS -and $_.CLAUDE -and $_.Check) }
if ($notReady) {
    Write-Host "ยังไม่พร้อม: $($notReady.Project -join ', ')" -ForegroundColor Yellow
    Write-Host "ต้องมี git, AGENTS.md, CLAUDE.md (@AGENTS.md) และคำสั่ง check ใน config/projects.json"
    Write-Host "template: templates/AGENTS.md"
} else {
    Write-Host 'ทุกโปรเจกต์พร้อม' -ForegroundColor Green
}
