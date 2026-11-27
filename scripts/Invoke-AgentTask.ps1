#Requires -Version 7
<#
.SYNOPSIS
  รัน 1 task ครบลูป: worktree → implement → cross-review (วนแก้) → check → สรุป

.DESCRIPTION
  - โค้ดอยู่บน branch agent/<id> ใน worktree ที่ .worktrees/<project>-<id>
  - commit เฉพาะบน branch agent/<id> เท่านั้น ไม่ push ไม่ merge ไม่ deploy
  - log ทั้งหมดอยู่ที่ logs/<id>/

.EXAMPLE
  ./scripts/Invoke-AgentTask.ps1 -TaskFile tasks/stock-001.md -DryRun
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $TaskFile,
    [ValidateSet('auto', 'claude', 'codex')] [string] $Engine = 'auto',
    [string] $BaseRef = 'HEAD',
    [switch] $SkipReview,
    [switch] $DryRun
)
$ErrorActionPreference = 'Stop'

$root     = Split-Path $PSScriptRoot -Parent
$routing  = Get-Content (Join-Path $root 'config/routing.json') -Raw | ConvertFrom-Json
$projects = Get-Content (Join-Path $root 'config/projects.json') -Raw | ConvertFrom-Json
$taskText = Get-Content (Resolve-Path $TaskFile) -Raw

function Get-TaskField([string] $Name) {
    if ($taskText -match "(?m)^${Name}:[ \t]*(\S.*)$") { return $Matches[1].Trim() }
    return $null
}

# ---------- อ่าน task ----------
$id          = Get-TaskField 'id'
$projectName = Get-TaskField 'project'
$type        = Get-TaskField 'type'
if (-not ($id -and $projectName -and $type)) { throw 'task ต้องมี id, project, type ในส่วนหัว (front matter)' }
if ($id -notmatch '^[A-Za-z0-9._-]+$') { throw "id '$id' ใช้ได้แค่ A-Z a-z 0-9 . _ -" }

$project = $projects.projects | Where-Object name -EQ $projectName
if (-not $project) { throw "ไม่พบโปรเจกต์ '$projectName' ใน config/projects.json" }
$repoPath = [IO.Path]::GetFullPath((Join-Path $root $projects.baseDir $project.path))
if ((git -C $repoPath rev-parse --is-inside-work-tree 2>$null) -ne 'true') { throw "$repoPath ไม่ใช่ git repo" }

# ---------- routing ----------
$route = $routing.routes.$type ?? $routing.routes.default
$taskEngine = Get-TaskField 'engine'
$implEngine = if ($Engine -ne 'auto') { $Engine } elseif ($taskEngine) { $taskEngine } else { $route.engine }
if ($implEngine -notin 'claude', 'codex') { throw "engine '$implEngine' ไม่รู้จัก" }
$implModel  = if ($implEngine -eq $route.engine) { $route.model } else { $routing.engines.$implEngine.defaultModel }
$reviewEngine = if ($implEngine -eq 'claude') { 'codex' } else { 'claude' }
$reviewModel  = $routing.engines.$reviewEngine.defaultModel

# ---------- เตรียม log และ worktree ----------
$logDir = Join-Path $root "logs/$id"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$stamp  = (Get-Date).ToString('yyyyMMdd-HHmmss', [cultureinfo]::InvariantCulture)
$branch = "agent/$id"
$wtPath = Join-Path $root ".worktrees/$($project.name)-$id"

Write-Host "task $id → $($project.name) | implement: $implEngine/$($implModel ?? 'default') | review: $reviewEngine" -ForegroundColor Cyan

if (-not (Test-Path $wtPath)) {
    if ($DryRun) {
        Write-Host "[dry-run] git -C $repoPath worktree add -b $branch $wtPath $BaseRef"
    } else {
        git -C $repoPath rev-parse --verify --quiet "refs/heads/$branch" *> $null
        if ($LASTEXITCODE -eq 0) { git -C $repoPath worktree add $wtPath $branch }
        else { git -C $repoPath worktree add -b $branch $wtPath $BaseRef }
        if ($LASTEXITCODE -ne 0) { throw 'สร้าง worktree ไม่สำเร็จ' }
    }
}
$baseSha = git -C ((Test-Path $wtPath) ? $wtPath : $repoPath) rev-parse HEAD

# ---------- เรียก engine ----------
function Invoke-Engine {
    param(
        [string] $Name, [string] $Model, [string] $Prompt,
        [ValidateSet('write', 'read')] [string] $Mode, [string] $OutFile
    )
    if ($Name -eq 'codex') {
        $cli = @('exec', '-C', $wtPath, '-s', ($Mode -eq 'write' ? 'workspace-write' : 'read-only'), '-o', $OutFile)
        if ($Model) { $cli += @('-m', $Model) }
        $cli += '-'   # อ่าน prompt จาก stdin
    } else {
        $cli = @('-p', '--output-format', 'text', '--permission-mode', ($Mode -eq 'write' ? 'acceptEdits' : 'plan'))
        if ($Model) { $cli += @('--model', $Model) }
        if ($Mode -eq 'write' -and $routing.engines.claude.allowedTools) {
            $cli += '--allowedTools'
            $cli += @($routing.engines.claude.allowedTools)
        }
    }

    if ($DryRun) {
        Write-Host "[dry-run] $Name $($cli -join ' ')  (prompt $($Prompt.Length) ตัวอักษร → $OutFile)"
        return
    }

    Push-Location $wtPath
    try {
        if ($Name -eq 'codex') { $Prompt | & codex @cli | Out-Host }
        else { $Prompt | & claude @cli | Tee-Object -FilePath $OutFile | Out-Host }
        if ($LASTEXITCODE -ne 0) { throw "$Name ล้มเหลว (exit $LASTEXITCODE)" }
    } finally { Pop-Location }
}

function Save-Commit([string] $Message) {
    if ($DryRun) { Write-Host "[dry-run] git commit -m '$Message'"; return }
    git -C $wtPath add -A
    git -C $wtPath diff --cached --quiet
    if ($LASTEXITCODE -ne 0) { git -C $wtPath commit -q -m $Message }
}

# ---------- 1) implement ----------
$implPrompt = (Get-Content (Join-Path $root 'prompts/implementer.md') -Raw) + "`n`n# TASK`n`n" + $taskText
$implOut = Join-Path $logDir "$stamp-implement.md"
Invoke-Engine -Name $implEngine -Model $implModel -Prompt $implPrompt -Mode write -OutFile $implOut
Save-Commit "agent($id): implement"

# ---------- 2) cross-review + แก้ ----------
$verdict = 'SKIPPED'
if (-not $SkipReview) {
    $reviewTemplate = Get-Content (Join-Path $root 'prompts/reviewer.md') -Raw
    for ($round = 1; $round -le $routing.maxReviewRounds; $round++) {
        $diff = if ($DryRun) { '<diff>' } else { (git -C $wtPath diff "$baseSha..HEAD") -join "`n" }
        if (-not $diff) { Write-Host 'ไม่มีการเปลี่ยนแปลงให้รีวิว' -ForegroundColor Yellow; $verdict = 'NO_CHANGES'; break }

        $reviewOut = Join-Path $logDir "$stamp-review-$round.md"
        $reviewPrompt = "$reviewTemplate`n`n# TASK`n`n$taskText`n`n# DIFF`n`n``````diff`n$diff`n``````"
        Invoke-Engine -Name $reviewEngine -Model $reviewModel -Prompt $reviewPrompt -Mode read -OutFile $reviewOut
        if ($DryRun) { $verdict = 'DRY_RUN'; break }

        $review = Get-Content $reviewOut -Raw
        if ($review -match 'VERDICT:\s*APPROVED') { $verdict = 'APPROVED'; break }
        $verdict = 'CHANGES_REQUESTED'
        if ($round -eq $routing.maxReviewRounds) { break }

        Write-Host "รอบ ${round}: reviewer ขอแก้ → ส่งกลับให้ $implEngine" -ForegroundColor Yellow
        $fixPrompt = "$implPrompt`n`n# REVIEW (แก้ตามนี้เฉพาะข้อที่ถูกต้อง)`n`n$review"
        Invoke-Engine -Name $implEngine -Model $implModel -Prompt $fixPrompt -Mode write -OutFile (Join-Path $logDir "$stamp-fix-$round.md")
        Save-Commit "agent($id): address review round $round"
    }
}

# ---------- 3) check ----------
$checkResult = 'NOT_CONFIGURED'
if ($project.check) {
    $checkOut = Join-Path $logDir "$stamp-check.log"
    if ($DryRun) {
        Write-Host "[dry-run] ใน $wtPath : $($project.check)"
        $checkResult = 'DRY_RUN'
    } else {
        Push-Location $wtPath
        try {
            pwsh -NoProfile -Command $project.check *>&1 | Tee-Object -FilePath $checkOut | Out-Host
            $checkResult = ($LASTEXITCODE -eq 0) ? 'PASS' : 'FAIL'
        } finally { Pop-Location }
    }
}

# ---------- 4) สรุป ----------
$summary = @"
# $id

- project: $($project.name) ($($project.remote))
- branch: $branch
- worktree: $wtPath
- implement: $implEngine / $($implModel ?? 'default')
- review: $reviewEngine → $verdict
- check: $checkResult
- push allowed: $($project.push)

ขั้นต่อไป (ทำเองหลังตรวจ):
- ดู diff: git -C "$repoPath" diff $baseSha..$branch
- ถ้า OK: git -C "$repoPath" push -u origin $branch แล้วเปิด PR
- ลบ worktree: git -C "$repoPath" worktree remove "$wtPath"
"@
Set-Content -Path (Join-Path $logDir "$stamp-summary.md") -Value $summary
Write-Host $summary
