# HANDOFF - TJHUNT WALK CORE v6.8

## สถานะรวม
- ฐาน: NEWTJ-HUNT-MODE v6.7
- เป้าหมาย: WALK CORE v6.8 (แก้การเดินต่อเนื่อง + กันค้าง)

## ตารางเฟส
| เฟส | งาน | สถานะ |
|---|---|---|
| P1 | hold core (RenderStep+Heartbeat) + cache rig + calibrate guard + ปลดล็อกจอยเมื่อ FULL AUTO off | 🟡 พร้อมรัน (ยังไม่ apply) |
| P2 | calibrate 4 ทิศ วัด gain ตามทิศ + gen token | ⬜ รอ |
| P3 | arrive deadband + analog slow + จำกัด turn rate | ⬜ รอ |
| P4 | แยก "โดนเขียนทับ" vs "ชนกำแพง" → เปิด PreSim/recalib | ⬜ รอ |
| P5 | MOVETO: MoveToFinished + refresh 6s + timeout 8s | ⬜ รอ |
| P6 | telemetry แถบ Joy + ปุ่ม RECAL | ⬜ รอ |

## บันทึกการ patch
| UTC | เฟส | ไฟล์ | หมายเหตุ |
|---|---|---|---|
| - | - | - | ยังไม่มีการ apply (รอรัน workflow ครั้งแรก) |

## ขั้นตอนถัดไป
1. ตั้ง `Settings → Actions → Workflow permissions → Read and write`
2. Actions → apply-walk-v68 → phase=p1, dry_run=true (ตรวจก่อน)
3. ถ้า `[OK]` → รันซ้ำด้วย dry_run=false
4. ดึงไฟล์ใหม่ไปเทสต์ในเกม| 2026-12-01 17:59 | P1 | Main.lua | applied by patcher |
| 2026-12-01 18:38 | P3 | Main.lua | applied by patcher |
| 2026-12-01 19:10 | P3B | Main.lua | applied by patcher |
| 2026-12-01 19:22 | P3C | Main.lua | applied by patcher |
| 2026-12-01 19:41 | P3D | Main.lua | applied by patcher |
