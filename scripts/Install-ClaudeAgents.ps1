#Requires -Version 7
<#
.SYNOPSIS
  ก็อป subagent ใน agents/claude/ ไปที่ ~/.claude/agents/ ให้ Claude Code ใช้ได้ทุกโปรเจกต์
#>
[CmdletBinding(SupportsShouldProcess)]
param([switch] $Force)
$ErrorActionPreference = 'Stop'

$root = Split-Path $PSScriptRoot -Parent
$dest = Join-Path $HOME '.claude/agents'
New-Item -ItemType Directory -Force -Path $dest | Out-Null

foreach ($file in Get-ChildItem (Join-Path $root 'agents/claude') -Filter *.md) {
    $target = Join-Path $dest $file.Name
    if ((Test-Path $target) -and -not $Force) {
        Write-Host "ข้าม $($file.Name) (มีอยู่แล้ว ใช้ -Force เพื่อเขียนทับ)" -ForegroundColor Yellow
        continue
    }
    if ($PSCmdlet.ShouldProcess($target, 'copy')) {
        Copy-Item $file.FullName $target -Force
        Write-Host "ติดตั้ง $($file.Name) → $target" -ForegroundColor Green
    }
}
