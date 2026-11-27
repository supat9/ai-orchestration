# ai-orchestration

ระบบให้ AI หลายตัว (Claude Code + Codex) ช่วยกันพัฒนาโปรเจกต์ใน `C:\Users\beble\personal`
วางแผน → เขียนโค้ดใน worktree แยก → รีวิวข้ามโมเดล → เทส → ให้คนอนุมัติ merge

แผนเต็มอยู่ที่ [docs/PLAN.md](docs/PLAN.md)

## โครงสร้าง

```
config/
  projects.json      รายชื่อโปรเจกต์ path, remote, คำสั่ง check
  routing.json       ประเภทงาน → engine/model ที่ใช้
agents/claude/       subagent ของ Claude Code (reviewer, verifier)
prompts/             prompt กลางที่ใช้ทั้ง Claude และ Codex
templates/           AGENTS.md / CLAUDE.md ตั้งต้นสำหรับแต่ละโปรเจกต์
tasks/_TEMPLATE.md   แบบฟอร์ม task (สัญญาส่งต่องาน)
scripts/
  Test-ProjectReadiness.ps1   เฟส 0: เช็คว่าแต่ละโปรเจกต์พร้อมหรือยัง (อ่านอย่างเดียว)
  Install-ClaudeAgents.ps1    ก็อป subagent ไปที่ ~/.claude/agents
  Invoke-AgentTask.ps1        เฟส 2: รัน 1 task ครบลูป
```

## เริ่มใช้

```powershell
# 1. เช็คความพร้อมของทุกโปรเจกต์
./scripts/Test-ProjectReadiness.ps1

# 2. ติดตั้ง subagent ให้ Claude Code
./scripts/Install-ClaudeAgents.ps1

# 3. สร้าง task จาก template แล้วลองแบบ dry-run ก่อน
Copy-Item tasks/_TEMPLATE.md tasks/stock-001.md
./scripts/Invoke-AgentTask.ps1 -TaskFile tasks/stock-001.md -DryRun

# 4. รันจริง
./scripts/Invoke-AgentTask.ps1 -TaskFile tasks/stock-001.md
```

ผลลัพธ์อยู่ที่ `logs/<task-id>/` และโค้ดอยู่บน branch `agent/<task-id>` ของโปรเจกต์นั้น
สคริปต์จะ **ไม่ push, ไม่ merge, ไม่ deploy** ให้เอง ต้องให้คนตรวจและสั่งเองเสมอ

## ข้อกำหนด

- PowerShell 7+, git, `claude` (Claude Code CLI), `codex` (Codex CLI)
- ล็อกอินทั้งสอง CLI ไว้แล้ว
