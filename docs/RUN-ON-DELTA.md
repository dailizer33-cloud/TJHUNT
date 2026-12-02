# รันสคริปต์บน Delta Executor

สคริปต์ TJHUNT (Ant Evolution) เป็น Lua สำหรับ Roblox ใช้รันผ่าน **Delta Executor** (หรือ executor ที่รองรับ `getgenv`, `gethui`, `loadstring`)

## วิธีที่ 1 — วางโค้ดตรง ๆ (แนะนำ)

1. เปิดเกม **Ant Evolution** ใน Roblox
2. เปิด Delta Executor (กดปุ่ม Execute / ปุ่ม Delta)
3. คัดลอกเนื้อหาทั้งหมดของไฟล์ `Main.lua` (เวอร์ชันล่าสุด v6.7)
4. วางลงในช่องโค้ดของ Delta แล้วกด **Execute**
5. สคริปต์จะเริ่มอัตโนมัติ (`AutoStart = true`)

## วิธีที่ 2 — รันผ่าน loadstring จาก GitHub (ถ้าไฟล์ถูก push ขึ้น repo)

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/dailizer33-cloud/TJHUNT/main/Main.lua"))()
```

> หมายเหตุ: ต้อง push `Main.lua` ขึ้น branch `main` ของ repo `dailizer33-cloud/TJHUNT` ก่อน ลิงก์นี้ถึงจะใช้งานได้

## วิธีที่ 3 — รันเวอร์ชันเก่า

ถ้าต้องการทดสอบเวอร์ชัน v5.7 (มี noclip + เก็บ buff):

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/dailizer33-cloud/TJHUNT/main/Antdeep.lua"))()
```

## คำสั่งหยุด / ควบคุม

- **หยุดสคริปต์**: รันคำสั่งนี้ใน Delta
  ```lua
  getgenv().NEWTJ_FARM_STOP()
  ```
- สคริปต์จะเขียนสถานะลง GUI `NEWTJ_FullAuto` ในเกม

## ข้อควรระวัง

- สคริปต์ใช้ `gethui()` / `getgenv()` ซึ่งเป็นฟังก์ชันเฉพาะ executor — ต้องรันผ่าน Delta (หรือ executor อื่นที่รองรับ) เท่านั้น ไม่รันใน Roblox Studio
- ถ้าโดนเตะ/ค้าง สคริปต์มีระบบ Auto-Rejoin ให้กลับเข้าเซิร์ฟอัตโนมัติ
