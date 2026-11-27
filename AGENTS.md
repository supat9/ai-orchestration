# AGENTS.md: กฎสำหรับ AI ที่ทำงานใน repo นี้

repo นี้คือตัว orchestrator เอง (config, prompt, สคริปต์ PowerShell) ไม่ใช่โปรเจกต์แอป

- สคริปต์เขียนด้วย PowerShell 7 (`#Requires -Version 7`) ใช้ `$ErrorActionPreference = 'Stop'`
- ห้ามเพิ่มขั้นตอนที่ push, merge หรือ deploy โดยอัตโนมัติ
- ห้ามใส่ token, API key หรือไฟล์ `.env*` ลงใน repo
- แก้ `config/*.json` แล้วต้องยัง parse ได้ (`Get-Content x -Raw | ConvertFrom-Json`)
- เอกสารเขียนเป็นภาษาไทย ชื่อไฟล์/ตัวแปร/คำสั่งเป็นภาษาอังกฤษ
- ทดสอบสคริปต์ด้วย `-DryRun` ก่อนรันจริงเสมอ
