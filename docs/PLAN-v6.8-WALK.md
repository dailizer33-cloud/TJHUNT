# TJHUNT · WALK CORE v6.8 (ฐาน = v6.7)

ข้อห้าม: ไม่แก้ WalkSpeed / ไม่ TP / ไม่ noclip / ไม่ Anchor / ใช้ input path ผู้เล่นเท่านั้น

ลำดับเฟรม: PreRender(BindToRenderStep) -> PreSimulation -> ฟิสิกส์ -> PostSimulation(Heartbeat)
RenderPriority: Character=300, Last=2000, เรา binds 3000

| เฟส | งาน | สถานะ |
|---|---|---|
| P1 | hold core RenderStep+Heartbeat, cache rig, calibrate guard (pcall+single-flight+timeout), ปลดล็อกจอยเมื่อ FULL AUTO off | รอไฟล์ patch ที่ตรวจสอบแล้ว |
| P2 | calibrate 4 ทิศ วัด gain ตามทิศ (dot) + MoveDirection, gen token | รอ |
| P3 | arrive deadband + analog slow (dir magnitude <1) + จำกัด turn rate + anti-spin/anti-ping-pong (behind hysteresis, safe-zone margin, path drift, detour cooldown, recalib backoff) | ✅ ผ่าน patcher (P3) |
| P4 | แยก "โดนเขียนทับ" (MoveDirection~0) vs "ชนกำแพง" -> เปิด PreSim / recalib | รอ |
| P5 | MOVETO: MoveToFinished + refresh 6 วิ + เช็ค WalkToPoint (timeout 8 วิ) | รอ |
| P6 | telemetry แถบ Joy + ปุ่ม RECAL | รอ |

CFG ใหม่: JoyHoldPriority=3000 / JoyUseHeartbeat=true / JoyUsePreSim=false / JoyCalibTimeout=8
CFG เพิ่มจาก P3: JoyTurnRateDeg=240 / ArriveDeadband=3.5 / ArriveSlowDist=8 / BehindHystIn=6 / BehindHystOut=14 / SafeZoneExitMargin=15 / PathGoalDriftEngaged=22 / DetourCooldown=6 / RecalibBackoffBase=30

ทุกเฟสต้องทิ้งรอย `-- [WALK68:Pn]` ในไฟล์ และเพิ่มแถวใน `docs/HANDOFF.md` อัตโนมัติ

## Gate ก่อนรันจริง

1. ตรวจ source v6.7 ว่าตรงกับไฟล์ฐานที่ patch คาดหวังทุก anchor
2. รัน P1 ด้วย `dry_run=true` และตรวจ log
3. ตรวจ diff ว่าแก้เฉพาะ WALK CORE ตามขอบเขต
4. จึงค่อยอนุญาตให้รันแบบเขียนไฟล์และ commit
