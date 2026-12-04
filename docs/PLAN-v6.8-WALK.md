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

## P3B hotfix (ตายแล้ว rejoin + ขยายการค้นหา)
- ตาย → hook Humanoid.Died ยิงรีโมต `Respawn` (fallback `Reset`) ทันที + cooldown 5 วิ
- CharacterRemoving: เลื่อน rejoin 25 → 60 วิ และถ้าเพิ่งขอ Respawn (<45 วิ) จะไม่ rejoin
- ขยาย BossKeywords (+QUEEN/WASP/BEE/SCORPION/BEETLE/SPIDER/CENTIPEDE/KING/ALPHA/ELITE/MYTHIC/LEGEND/ANCIENT)
- เพิ่ม BuffKeywords (buff/orb/crystal/potion/boost/relic/x2) + WorldIndex.buffs + โรมมิ่งจะเดินไปเก็บบัฟ/orb ที่ใกล้ที่สุด (≤250 สตัด, ไม่อยู่ใน safe zone, ไม่ตอนหนีบอส)
- Telemetry: print รายชื่อรีโมตทั้งหมดใน `ReplicatedStorage.AntRemotes` ตอนโหลด ไว้หารีโมตคำสั่งที่ใช้ประโยชน์

## P3C hotfix (เดินต่อเนื่อง + เลือกเป้าไว)
- ตัด deadband + turn-rate limit + หยุดเดินตอนเข้าระยะตี ออกทั้งหมด — คืน driveTo เดิมให้เดินเต็มความเร็วต่อเนื่อง (คง hysteresis จุดยืนหลังเป้าไว้ลดการหมุนโดยไม่หยุดเดิน)
- ระหว่าง calibrate: ไม่บล็อกการสแกน/เลือกเป้าอีกต่อไป (เดิมบล็อกทั้ง think นานสูงสุด 8 วิ) — งดเฉพาะการเดิน, state = "CALIB"
- retarget เร็วขึ้น 1.0 → 0.25 วิ ทั้งตอนปกติและตอน calibrate
- ตัดระบบ orb/บัฟออกทั้งหมดตามคำขอ (BuffKeywords, WorldIndex.buffs, การเดินไปเก็บบัฟ)

## P3D hotfix (เดินไปข้างหน้าตลอด ไม่วกกลับ)
- ตัวการหลัก: `S.roamLastDir = a + GOLD` — ทุกครั้งที่เลือกจุดโรมมิ่งใหม่ สคริปต์บวก golden angle ~137.5° เข้าทิศเดินล่าสุด ทำให้รอบถัดไปหันเกือบกลับด้าน → เดินวกกลับเป็นซิกแซก แก้เป็นจำทิศที่เดินจริง (`S.roamLastDir = a`) รอบถัดไปจะเริ่มหาจุดจากทิศเดิม = เดินไปข้างหน้าต่อเนื่อง (candidate 28 ทิศยังค้นรอบทิศได้เหมือนเดิม ตัวแรกคือตรงหน้า)
- ตัวการที่สอง: `S.roamPoint` (จุดโรมมิ่ง อายุ 18 วิ) ค้างเป็นจุดเก่าที่อยู่ข้างหลังหลังสู้เสร็จ/เป้าหมายหาย → เดินย้อนกลับไปจุดเดิม แก้โดยเคลียร์ roamPoint ทุกครั้งที่ target ถูกล้าง (ตาย/blacklist/walk fail)

ทุกเฟสต้องทิ้งรอย `-- [WALK68:Pn]` ในไฟล์ และเพิ่มแถวใน `docs/HANDOFF.md` อัตโนมัติ

## Gate ก่อนรันจริง

1. ตรวจ source v6.7 ว่าตรงกับไฟล์ฐานที่ patch คาดหวังทุก anchor
2. รัน P1 ด้วย `dry_run=true` และตรวจ log
3. ตรวจ diff ว่าแก้เฉพาะ WALK CORE ตามขอบเขต
4. จึงค่อยอนุญาตให้รันแบบเขียนไฟล์และ commit
