# แผน AI Orchestration สำหรับงานพัฒนา (Claude + Codex)

**เป้าหมาย:** ให้ AI หลายตัวแบ่งงานกันได้ในทุกโปรเจกต์: วางแผน → เขียนโค้ดพร้อมกันหลายงาน → รีวิวข้ามโมเดล → เทส → ส่งให้คนอนุมัติ

## 1. บทบาท

| บทบาท | โมเดลที่แนะนำ | หน้าที่ |
|---|---|---|
| Orchestrator | Claude Opus | อ่าน spec, แตกงานเป็นชิ้นที่ทำแยกกันได้, รวมผล, ตัดสินใจ |
| Implementer | Codex หรือ Claude Sonnet | เขียนโค้ด 1 งานต่อ 1 worktree/branch |
| Reviewer | คนละเจ้ากับคนเขียน | Codex เขียน → Claude รีวิว, Claude เขียน → Codex รีวิว |
| Verifier | Claude Sonnet + Playwright | รัน test/lint/build และเปิดแอปจริงตรวจ UI |
| Grunt | Claude Haiku | แก้ lint, docs, rename, commit message |

## 2. Flow

```
Spec/Issue → Orchestrator วางแผน → แตกเป็น task (ไฟล์ไม่ทับกัน)
  → Implementer หลายตัวทำขนานกัน (git worktree ของใครของมัน)
  → Reviewer ข้ามโมเดล → แก้ตาม review (สูงสุด 2 รอบ)
  → Verifier รัน check
  → คนตรวจ → push / PR / merge
```

ทุก task เป็นไฟล์ `tasks/<id>.md` (ดู `tasks/_TEMPLATE.md`) สถานะเก็บในไฟล์และ `logs/` ไม่ใช่ในแชต เพื่อให้สลับโมเดลกลางทางได้

## 3. Routing

กำหนดใน `config/routing.json`

- architecture / debug ยาก / หลายไฟล์ → Claude Opus
- feature ที่ spec ชัด, backend Go/API → Codex
- UI / animation → Claude Sonnet
- งานเล็กซ้ำ ๆ → Haiku
- ล้มเหลว 2 รอบ → สลับไปอีกเจ้า

## 4. Guardrails

- งานเขียนโค้ดอยู่ใน worktree ของตัวเองเสมอ ห้ามสองตัวแตะไฟล์เดียวกัน
- ห้าม merge / push main / deploy production โดยไม่มีคนอนุมัติ
- ห้ามอ่านหรือ commit `.env*`
- จำกัดรอบ review และเก็บ log ทุกครั้ง
- repo ที่ไม่ใช่ของ supat9 (เช่น `dlogtech/*`, `WhoaWicked/*`) ตั้ง `push: false` ใน `projects.json`

## 5. เฟส

### เฟส 0: พื้นฐาน (ครึ่งวัน)
- [ ] ทุกโปรเจกต์มี git + remote (ใช้ `scripts/Test-ProjectReadiness.ps1` เช็ค)
- [ ] ทุกโปรเจกต์มี `AGENTS.md` (จาก `templates/AGENTS.md`) และ `CLAUDE.md` ที่มีแค่ `@AGENTS.md`
- [ ] กรอกคำสั่ง check ของแต่ละโปรเจกต์ใน `config/projects.json`
- [ ] MCP config ตรงกันทั้ง `.mcp.json` และ `.codex/config.toml` (แบบ F1)

### เฟส 1: บทบาทและ skill ร่วม (1–2 วัน)
- [ ] ติดตั้ง subagent `agents/claude/*` ด้วย `scripts/Install-ClaudeAgents.ps1`
- [ ] prompt กลางใน `prompts/` ใช้ได้ทั้งสองเจ้า
- [ ] ย้าย skill ที่ใช้ร่วมกันไประดับ global

### เฟส 2: สคริปต์ orchestration (2–3 วัน)
- [x] `scripts/Invoke-AgentTask.ps1`: worktree → implement → cross-review → check → log (โครงแรก)
- [ ] fallback ข้ามเจ้าเมื่อล้มเหลว
- [ ] `Invoke-AgentPlan.ps1`: รับ spec แตก task แล้วรันงานที่ไม่ขึ้นต่อกันแบบขนาน

### เฟส 3: Orchestrator service (~1 สัปดาห์ หลังเฟส 2 ใช้จริงได้)
- [ ] Claude Agent SDK (TypeScript) + คิวงาน + router + retry/fallback
- [ ] ติดตามค่าใช้จ่าย + dashboard Next.js

### เฟส 4: Automation (ไม่บังคับ)
- [ ] GitHub Actions รีวิวทุก PR
- [ ] งานตั้งเวลา: อัปเดต dependency, สแกน tech debt, รายงานรายสัปดาห์

## 6. วัดผล

- % task ที่ merge ได้โดยคนไม่ต้องแก้
- จำนวนบั๊กที่ cross-review จับได้
- ค่าใช้จ่ายและเวลาต่อ task
- จำนวนครั้งที่ต้อง fallback
