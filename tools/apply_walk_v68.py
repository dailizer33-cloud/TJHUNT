#!/usr/bin/env python3
"""TJHUNT WALK CORE v6.8 P1 patcher. Safe dry-run, exact-anchor and idempotent."""
import argparse
import datetime
import pathlib
import re
import sys

MARK = "-- [WALK68:P1]"
MARK3 = "-- [WALK68:P3]"
MARK3B = "-- [WALK68:P3B]"
MARK3C = "-- [WALK68:P3C]"
MARK3D = "-- [WALK68:P3D]"

CFG_KEYS = """    JoyHoldPriority = 3000,
    JoyUseHeartbeat = true,
    JoyUsePreSim = false,
    JoyCalibTimeout = 8,"""

CFG_CLAMP = """    cfg.JoyHoldPriority = math.floor(clampNumber(cfg.JoyHoldPriority, 2000, 3500, 3000))
    cfg.JoyUseHeartbeat = cfg.JoyUseHeartbeat == true
    cfg.JoyUsePreSim = cfg.JoyUsePreSim == true
    cfg.JoyCalibTimeout = clampNumber(cfg.JoyCalibTimeout, 2, 20, 8)"""

JOY_BLOCK = r'''-- ===================== HUMAN JOYSTICK LAYER (WALK CORE v6.8) =====================
-- [WALK68:P1] Cached rig + hold writer + asynchronous generation-fenced calibration.
local JOY = {
    dir = Vector3.zero, channel = "NONE", calibrating = false, reason = nil,
    gen = 0, calibStart = 0,
}

local rigChar, rigHum, rigRoot = nil, nil, nil
local function joyRig()
    local char = player.Character
    if char ~= rigChar or not rigHum or rigHum.Parent ~= char
        or not rigRoot or rigRoot.Parent ~= char then
        rigChar = char
        rigHum = char and char:FindFirstChildOfClass("Humanoid") or nil
        rigRoot = char and char:FindFirstChild("HumanoidRootPart") or nil
    end
    return rigHum, rigRoot
end

function JOY_RELEASE()
    JOY.dir = Vector3.zero
end

local function applyJoyHold()
    if not S.running or not S.fullAuto or JOY.channel ~= "MOVE" then return end
    local hum = joyRig()
    if hum and hum.Health > 0 and not hum.PlatformStand and not hum.Sit then
        pcall(function() hum:Move(JOY.dir, false) end)
    end
end

RunService:BindToRenderStep("NEWTJ_Joy", CFG.JoyHoldPriority, applyJoyHold)
if CFG.JoyUseHeartbeat then
    connect(RunService.Heartbeat, applyJoyHold)
end
if CFG.JoyUsePreSim then
    local okPre, preSignal = pcall(function() return RunService.PreSimulation end)
    if okPre and preSignal then connect(preSignal, applyJoyHold) end
end

local function driveTo(hum, hrp, point)
    local flat = (point - hrp.Position) * Vector3.new(1, 0, 1)
    if flat.Magnitude <= 1 then
        if JOY.channel == "MOVE" then JOY.dir = Vector3.zero end
        return
    end
    if JOY.channel == "MOVE" then
        JOY.dir = flat.Unit
    else
        local now = os.clock()
        if S.lastMoveToPos and (S.lastMoveToPos - point).Magnitude < 6
            and now - (S.lastMoveTo or 0) < 0.5 then
            return
        end
        S.lastMoveTo, S.lastMoveToPos = now, point
        hum:MoveTo(point)
    end
end

local function calibrateJoyRaw(token)
    local hum, hrp = joyRig()
    if not hum or not hrp then return "NONE" end
    JOY.reason = nil
    if hum.PlatformStand or hum.Sit then
        pcall(function() hum.PlatformStand = false; hum.Sit = false end)
    end
    if hrp.Anchored then JOY.reason = "root anchored"; return "BLOCKED" end
    local okOwn, owner = pcall(function() return hrp:GetNetworkOwner() end)
    if okOwn and owner ~= player then JOY.reason = "server-owned" end

    JOY_RELEASE()
    local p0 = hrp.Position
    JOY.channel = "MOVE"
    JOY.dir = Vector3.new(18, 0, 18).Unit
    task.wait(1.2)
    if JOY.gen ~= token or not S.running then return "CANCELLED" end
    JOY_RELEASE()
    if not hrp.Parent then return "NONE" end
    if (hrp.Position - p0).Magnitude > 5 then return "MOVE" end

    p0 = hrp.Position
    JOY.channel = "MOVETO"
    pcall(function() hum:MoveTo(p0 + Vector3.new(18, 0, 18)) end)
    task.wait(1.2)
    if JOY.gen ~= token or not S.running then return "CANCELLED" end
    if not hrp.Parent then return "NONE" end
    if (hrp.Position - p0).Magnitude > 5 then return "MOVETO" end

    JOY.reason = JOY.reason or "no channel moved"
    return "BLOCKED"
end

local function calibrateJoy()
    local now = os.clock()
    if JOY.calibrating and now - (JOY.calibStart or 0) < CFG.JoyCalibTimeout then
        return JOY.channel
    end
    JOY.gen += 1
    local token = JOY.gen
    JOY.calibrating = true
    JOY.calibStart = now
    S.lastCalib = now
    JOY_RELEASE()
    task.spawn(function()
        local ok, result = pcall(calibrateJoyRaw, token)
        if JOY.gen ~= token then return end
        if not ok then
            JOY.channel, JOY.reason = "NONE", "calibration error"
            warn("[NEWTJ] Joy calibration: " .. tostring(result))
        elseif result and result ~= "CANCELLED" then
            JOY.channel = result
        end
        JOY.calibrating = false
        JOY.dir = Vector3.zero
    end)
    return JOY.channel
end

connect(player.CharacterAdded, function()
    JOY.gen += 1
    JOY.calibrating = false
    JOY.dir = Vector3.zero
    JOY.channel = "NONE"
    rigChar, rigHum, rigRoot = nil, nil, nil
end)
'''

P3_CFG_KEYS = """    JoyTurnRateDeg = 240,
    ArriveDeadband = 3.5,
    ArriveSlowDist = 8,
    BehindHystIn = 6,
    BehindHystOut = 14,
    SafeZoneExitMargin = 15,
    PathGoalDriftEngaged = 22,
    DetourCooldown = 6,
    RecalibBackoffBase = 30,"""

P3_CFG_CLAMP = """    cfg.JoyTurnRateDeg = clampNumber(cfg.JoyTurnRateDeg, 60, 720, 240)
    cfg.ArriveDeadband = clampNumber(cfg.ArriveDeadband, 1, 10, 3.5)
    cfg.ArriveSlowDist = clampNumber(cfg.ArriveSlowDist, 2, 20, 8)
    cfg.BehindHystIn = clampNumber(cfg.BehindHystIn, 0, 20, 6)
    cfg.BehindHystOut = clampNumber(cfg.BehindHystOut, 4, 30, 14)
    cfg.SafeZoneExitMargin = clampNumber(cfg.SafeZoneExitMargin, 0, 60, 15)
    cfg.PathGoalDriftEngaged = clampNumber(cfg.PathGoalDriftEngaged, 12, 60, 22)
    cfg.DetourCooldown = clampNumber(cfg.DetourCooldown, 1, 30, 6)
    cfg.RecalibBackoffBase = clampNumber(cfg.RecalibBackoffBase, 10, 120, 30)"""

P3_DRIVE_TO_OLD = r'''local function driveTo(hum, hrp, point)
    local flat = (point - hrp.Position) * Vector3.new(1, 0, 1)
    if flat.Magnitude <= 1 then
        if JOY.channel == "MOVE" then JOY.dir = Vector3.zero end
        return
    end
    if JOY.channel == "MOVE" then
        JOY.dir = flat.Unit
    else
        local now = os.clock()
        if S.lastMoveToPos and (S.lastMoveToPos - point).Magnitude < 6
            and now - (S.lastMoveTo or 0) < 0.5 then
            return
        end
        S.lastMoveTo, S.lastMoveToPos = now, point
        hum:MoveTo(point)
    end
end'''

P3_DRIVE_TO_NEW = r'''-- [WALK68:P3] driveTo: arrive deadband + analog slow + turn-rate limit (กันหมุนตัว/เดินส่าย)
local function driveTo(hum, hrp, point)
    local flat = (point - hrp.Position) * Vector3.new(1, 0, 1)
    local dist = flat.Magnitude
    if dist <= (CFG.ArriveDeadband or 3.5) then
        if JOY.channel == "MOVE" then JOY.dir = Vector3.zero end
        return
    end
    local now = os.clock()
    local speed = math.clamp(dist / (CFG.ArriveSlowDist or 8), 0.25, 1)
    local want = flat.Unit * speed
    if JOY_LAST_DIR.Magnitude >= 0.01 then
        local dt = math.clamp(now - JOY_DIR_T, 0.016, 0.5)
        local maxRad = math.rad(CFG.JoyTurnRateDeg or 240) * dt
        local dot = math.clamp(JOY_LAST_DIR.Unit:Dot(flat.Unit), -1, 1)
        local ang = math.acos(dot)
        if ang > maxRad then
            local out = JOY_LAST_DIR.Unit:Lerp(flat.Unit, maxRad / ang)
            if out.Magnitude < 0.01 then out = flat.Unit end
            want = out.Unit * speed
        end
    end
    JOY_LAST_DIR, JOY_DIR_T = want, now
    if JOY.channel == "MOVE" then
        JOY.dir = want
    else
        if S.lastMoveToPos and (S.lastMoveToPos - point).Magnitude < 6
            and now - (S.lastMoveTo or 0) < 0.5 then
            return
        end
        S.lastMoveTo, S.lastMoveToPos = now, point
        hum:MoveTo(point)
    end
end'''

THINK_GUARD = '''    if JOY.calibrating then
        if os.clock() - (JOY.calibStart or 0) > CFG.JoyCalibTimeout then
            JOY.gen += 1
            JOY.calibrating = false
            JOY.dir = Vector3.zero
            JOY.channel, JOY.reason = "NONE", "calibration timeout"
        else
            return
        end
    end'''

def replace_exact(src, old, new, label):
    count = src.count(old)
    if count != 1:
        raise ValueError(f"[FAIL] {label}: expected 1 anchor, found {count}")
    return src.replace(old, new, 1)

def patch_p3(src):
    if MARK3 in src:
        return src
    steps = [
        ("    JoyCalibTimeout = 8,", "    JoyCalibTimeout = 8,\n" + P3_CFG_KEYS, "CFG keys"),
        (
            "    cfg.JoyCalibTimeout = clampNumber(cfg.JoyCalibTimeout, 2, 20, 8)",
            "    cfg.JoyCalibTimeout = clampNumber(cfg.JoyCalibTimeout, 2, 20, 8)\n" + P3_CFG_CLAMP,
            "CFG clamp",
        ),
        (
            "local JOY = {\n    dir = Vector3.zero, channel = \"NONE\", calibrating = false, reason = nil,\n    gen = 0, calibStart = 0,\n}",
            "local JOY = {\n    dir = Vector3.zero, channel = \"NONE\", calibrating = false, reason = nil,\n    gen = 0, calibStart = 0,\n}\n\nlocal JOY_LAST_DIR, JOY_DIR_T = Vector3.zero, 0",
            "turn-rate state",
        ),
        (
            "function JOY_RELEASE()\n    JOY.dir = Vector3.zero\nend",
            "function JOY_RELEASE()\n    JOY.dir = Vector3.zero\n    JOY_LAST_DIR = Vector3.zero\nend",
            "release reset",
        ),
        (
            "connect(player.CharacterAdded, function()\n    JOY.gen += 1",
            "connect(player.CharacterAdded, function()\n    JOY.gen += 1\n    JOY_LAST_DIR = Vector3.zero",
            "respawn reset",
        ),
        (P3_DRIVE_TO_OLD, P3_DRIVE_TO_NEW, "driveTo rewrite"),
        ("    lastCalib = 0, roamLastDir = nil,", "    lastCalib = 0, roamLastDir = nil,\n    behindMode = false, lastDetour = 0, recalibFails = 0,", "S fields"),
        (
            "local function behindPoint(inst, radius)",
            "local behindSide = weak()\n\nlocal function behindPoint(inst, radius)",
            "behindSide table",
        ),
        (
            "    local sway = math.sin(os.clock() * 0.6) * radius * 0.3",
            "    local side = behindSide[inst]\n    if side == nil then\n        side = (math.random() < 0.5) and -1 or 1\n        behindSide[inst] = side\n    end\n    local sway = side * math.sin(os.clock() * 0.3) * radius * 0.3",
            "stable behind sway",
        ),
        (
            "    if dist > radius + 14 then",
            "    -- [WALK68:P3] hysteresis เข้า/ออกโหมดยืนหลังเป้า (เดิมสลับโหมดทุก tick จนเดินวนไปมา)\n    if dist > (S.behindMode and radius + (CFG.BehindHystOut or 14) or radius + (CFG.BehindHystIn or 6)) then\n        S.behindMode = false",
            "engage hysteresis in",
        ),
        (
            "        goal = behindPoint(inst, radius)\n        if not goal then",
            "        S.behindMode = true\n        goal = behindPoint(inst, radius)\n        if not goal then",
            "engage hysteresis latch",
        ),
        (
            "    if not walkTo(goal, inst) then",
            "    -- [WALK68:P3] อยู่ในระยะตีแล้ว: หยุดเดิน ไม่ไล่จัดตำแหน่งต่อ (กันวนตัวรอบเป้า)\n    if dist <= radius + (CFG.AttackRange or 6) then\n        if JOY.channel == \"MOVE\" then JOY.dir = Vector3.zero end\n        return false\n    end\n    if not walkTo(goal, inst) then",
            "engage attack-range stop",
        ),
        (
            "            if cand ~= S.target then S.pathPoints = nil; S.pathGoal = nil end",
            "            if cand ~= S.target then S.pathPoints = nil; S.pathGoal = nil; S.behindMode = false end",
            "retarget behind reset",
        ),
        (
            "            if pos then\n                local engaged = (inst == S.target)",
            "            if pos then\n                local engaged = (inst == S.target)\n                -- [WALK68:P3] ไม่ไล่เป้าที่อยู่ใน/ใกล้ safe zone (กันหนีแล้วเดินกลับเข้าไปใหม่)\n                local inZone = false\n                for _, z in ipairs(S.safeZones) do\n                    if (z.pos - pos).Magnitude < CFG.SafeZoneRadius + (CFG.SafeZoneExitMargin or 15) then inZone = true; break end\n                end",
            "pickTarget zone filter",
        ),
        (
            "                if allowed and not targetBugReason(inst) then",
            "                if allowed and not inZone and not targetBugReason(inst) then",
            "pickTarget allowed check",
        ),
        (
            "        if d < CFG.SafeZoneRadius and (not zd or d < zd) then zone, zd = z, d end",
            "        local zmargin = S.inSafeZone and (CFG.SafeZoneExitMargin or 15) or 0\n        if d < CFG.SafeZoneRadius + zmargin and (not zd or d < zd) then zone, zd = z, d end",
            "safe-zone hysteresis",
        ),
        (
            "        or (not S.pathGoal) or (S.pathGoal - goal).Magnitude > 12",
            "        or (not S.pathGoal) or (S.pathGoal - goal).Magnitude > (S.target and (CFG.PathGoalDriftEngaged or 22) or 12)",
            "path goal drift",
        ),
        (
            "    if not S.roamPoint then return false end\n    if not walkTo(S.roamPoint) then S.roamPoint = nil; return false end\n    return true",
            "    if not S.roamPoint then return false end\n    if not walkTo(S.roamPoint) then\n        -- [WALK68:P3] path ล้มเหลว: เดิน direct ต่อจนหมดอายุจุด กันเปลี่ยนทิศรัวๆ\n        local hum = joyRig()\n        if hum and (S.roamPoint - hrp.Position).Magnitude > CFG.RoamArriveDist * 2 then\n            driveTo(hum, hrp, S.roamPoint)\n            return true\n        end\n        S.roamPoint = nil\n        return false\n    end\n    return true",
            "doRoam anti-flip",
        ),
        (
            "local function checkStuck(now, hum, hrp, moving)\n    if not moving or hum.WalkSpeed < 1 then",
            "local function checkStuck(now, hum, hrp, moving)\n    -- [WALK68:P3] กำลังยืนตีในระยะชิด = ไม่นับว่าติด (กัน detour วนไปๆ มาๆ ตอนต่อสู้)\n    local tPos = S.target and getPosition(S.target) or nil\n    local fighting = tPos ~= nil\n        and (tPos - hrp.Position).Magnitude <= (S.targetRadius or 3) + (CFG.AttackRange or 6) + 4\n    if fighting or not moving or hum.WalkSpeed < 1 then",
            "checkStuck fighting exemption",
        ),
        (
            "local function detour(hrp, now)\n    for _ = 1, 8 do\n        local a = math.random() * math.pi * 2",
            "local function detour(hrp, now)\n    -- [WALK68:P3] cooldown + เลือกด้านข้าง (ตั้งฉากทิศเดิม) แทนสุ่ม 360 องศา\n    if now - (S.lastDetour or 0) < (CFG.DetourCooldown or 6) then return end\n    S.lastDetour = now\n    for _ = 1, 8 do\n        local a\n        if S.roamLastDir then\n            a = S.roamLastDir + (math.random() < 0.5 and 1 or -1) * math.pi * 0.5 + (math.random() - 0.5) * 0.6\n        else\n            a = math.random() * math.pi * 2\n        end",
            "detour cooldown + side bias",
        ),
        (
            "        elseif result and result ~= \"CANCELLED\" then\n            JOY.channel = result\n        end",
            "        elseif result and result ~= \"CANCELLED\" then\n            JOY.channel = result\n            -- [WALK68:P3] backoff: BLOCKED ซ้ำๆ ให้ห่างการ calibrate ขึ้นเป็นเท่าตัว\n            if result == \"BLOCKED\" then\n                S.recalibFails = math.min((S.recalibFails or 0) + 1, 5)\n            else\n                S.recalibFails = 0\n            end\n        end",
            "calibrate backoff bookkeeping",
        ),
        (
            "    if (JOY.channel == \"NONE\" and now - (S.lastCalib or 0) > 6)\n        or (JOY.channel == \"BLOCKED\" and now - (S.lastCalib or 0) > 15) then\n        task.spawn(calibrateJoy)\n        return\n    end",
            "    -- [WALK68:P3] recalib backoff: กัน calibrate รัวๆ จนตัวละครสะดุ้งเดินทแยงเป็นจังหวะ\n    local recalibWait = 6\n    if JOY.channel == \"BLOCKED\" then\n        recalibWait = math.min((CFG.RecalibBackoffBase or 30) * (2 ^ (S.recalibFails or 0)), 480)\n    end\n    if (JOY.channel == \"NONE\" or JOY.channel == \"BLOCKED\")\n        and now - (S.lastCalib or 0) > recalibWait then\n        task.spawn(calibrateJoy)\n        return\n    end",
            "think recalib backoff",
        ),
        (
            "            if S.stuckLevel == 2 and (os.clock() - (S.lastCalib or 0)) > 20 then\n                task.spawn(calibrateJoy)\n            end",
            "            if S.stuckLevel == 2 and (os.clock() - (S.lastCalib or 0)) > math.max(45, CFG.RecalibBackoffBase or 30) then\n                task.spawn(calibrateJoy)\n            end",
            "watchdog recalib delay",
        ),
    ]
    for old, new, label in steps:
        src = replace_exact(src, old, new, label)
    if MARK3 not in src or "local JOY_LAST_DIR, JOY_DIR_T" not in src:
        raise ValueError("[FAIL] P3 sanity: required markers missing")
    return src

def patch_p3b(src):
    if MARK3B in src:
        return src
    steps = [
        (
            "    behindMode = false, lastDetour = 0, recalibFails = 0,",
            "    behindMode = false, lastDetour = 0, recalibFails = 0, lastRespawnReq = 0,",
            "S fields",
        ),
        (
            "    RebirthKeywords = { \"REBIRTH\" },",
            "    RebirthKeywords = { \"REBIRTH\" },\n    BuffKeywords = { \"buff\", \"orb\", \"crystal\", \"potion\", \"boost\", \"relic\", \"x2\" },",
            "CFG BuffKeywords",
        ),
        (
            "    cfg.RebirthKeywords = normalizeKeywords(cfg.RebirthKeywords)",
            "    cfg.RebirthKeywords = normalizeKeywords(cfg.RebirthKeywords)\n    cfg.BuffKeywords = normalizeKeywords(cfg.BuffKeywords)",
            "CFG BuffKeywords clamp",
        ),
        (
            "    BossKeywords = { \"HORNET\", \"TITAN\", \"GOLDEN_MANTIS\", \"ORCHID_MANTIS\", \"MEGA\", \"STANKING\", \"GIANT\", \"ANTEATER\", \"MANTIS\" },",
            "    BossKeywords = { \"HORNET\", \"TITAN\", \"GOLDEN_MANTIS\", \"ORCHID_MANTIS\", \"MEGA\", \"STANKING\", \"GIANT\", \"ANTEATER\", \"MANTIS\", \"QUEEN\", \"WASP\", \"BEE\", \"SCORPION\", \"BEETLE\", \"SPIDER\", \"CENTIPEDE\", \"KING\", \"ALPHA\", \"ELITE\", \"MYTHIC\", \"LEGEND\", \"ANCIENT\" },",
            "BossKeywords widening",
        ),
        (
            "local WorldIndex = { enemies = {}, safeZones = {} }",
            "local WorldIndex = { enemies = {}, safeZones = {}, buffs = {} }",
            "WorldIndex buffs",
        ),
        (
            "local function indexRemove(inst)\n    WorldIndex.enemies[inst] = nil\n    WorldIndex.safeZones[inst] = nil\nend",
            "local function indexRemove(inst)\n    WorldIndex.enemies[inst] = nil\n    WorldIndex.safeZones[inst] = nil\n    WorldIndex.buffs[inst] = nil\nend",
            "indexRemove buffs",
        ),
        (
            "    elseif inst:IsA(\"BasePart\") then\n        if matchKeyword(string.lower(inst.Name), CFG.SafeKeywords) then WorldIndex.safeZones[inst] = true end\n    end\nend",
            "    elseif inst:IsA(\"BasePart\") then\n        if matchKeyword(string.lower(inst.Name), CFG.SafeKeywords) then WorldIndex.safeZones[inst] = true end\n    end\n    -- [WALK68:P3B] เก็บ index บัฟ/orb เพื่อใช้เดินไปเก็บตอนหาเป้าไม่ได้\n    if matchKeyword(string.lower(inst.Name), CFG.BuffKeywords or {}) then WorldIndex.buffs[inst] = true end\nend",
            "indexCandidate buffs",
        ),
        (
            "    S.safeZones, S.targets = safe, targets",
            "    local buffs = {}\n    for inst in pairs(WorldIndex.buffs) do\n        if not inst.Parent then WorldIndex.buffs[inst] = nil else\n            local pos = getPosition(inst)\n            if pos and (pos - origin).Magnitude <= 400 then table.insert(buffs, { pos = pos }) end\n        end\n    end\n    S.buffs = buffs\n    S.safeZones, S.targets = safe, targets",
            "scanTargets buffs",
        ),
        (
            "    local feetY = hrp.Position.Y - hrp.Size.Y * 0.5 - (hum and hum.HipHeight or 2)\n    local now = os.clock()",
            "    local feetY = hrp.Position.Y - hrp.Size.Y * 0.5 - (hum and hum.HipHeight or 2)\n    local now = os.clock()\n    -- [WALK68:P3B] มีบัฟ/orb ใกล้ๆ → เดินไปเก็บก่อน (ไม่หนี ไม่อยู่ใน safe zone)\n    local bestBuff, bestBD\n    for _, b in ipairs(S.buffs or {}) do\n        local d = (b.pos - hrp.Position).Magnitude\n        if d <= 250 and not isSafeZoneAt(b.pos, 12)\n            and (not S.fleeFrom or now >= S.fleeUntil or (b.pos - S.fleeFrom).Magnitude > 60) then\n            if not bestBD or d < bestBD then bestBuff, bestBD = b.pos, d end\n        end\n    end\n    if bestBuff then return bestBuff end",
            "pickRoamPoint buff preference",
        ),
        (
            "connect(player.CharacterAdded, function()\n    JOY.gen += 1\n    JOY_LAST_DIR = Vector3.zero",
            "-- [WALK68:P3B] ตาย → ขอ Respawn ผ่านรีโมตทันที (เกมไม่ respawn ให้เร็ว จน script เข้าใจว่าหลุดแล้ว rejoin)\nlocal function requestRespawn(reason)\n    local now = os.clock()\n    if now - (S.lastRespawnReq or 0) < 5 then return end\n    S.lastRespawnReq = now\n    warn(\"[NEWTJ] Respawn requested (\" .. tostring(reason) .. \")\")\n    if not fire(\"Respawn\") then fire(\"Reset\") end\nend\n\nconnect(player.CharacterAdded, function()\n    JOY.gen += 1\n    JOY_LAST_DIR = Vector3.zero",
            "requestRespawn def",
        ),
        (
            "    rigChar, rigHum, rigRoot = nil, nil, nil\nend)",
            "    rigChar, rigHum, rigRoot = nil, nil, nil\n    local c0 = player.Character\n    local h0 = c0 and c0:FindFirstChildOfClass(\"Humanoid\")\n    if h0 then\n        connect(h0.Died, function() requestRespawn(\"died\") end)\n    end\nend)",
            "Died hook (respawn)",
        ),
        (
            "    task.wait(1.2)\n    calibrateJoy()\nend)",
            "    task.wait(1.2)\n    calibrateJoy()\n    local c1, h1 = getChar()\n    if h1 then\n        connect(h1.Died, function() requestRespawn(\"died\") end)\n    end\nend)",
            "Died hook (initial)",
        ),
        (
            "connect(player.CharacterRemoving, function()\n    task.delay(25, function()\n        if S.running and not player.Character and CFG.AutoRejoin then\n            tryRejoin(\"character missing too long\")\n        end\n    end)\nend)",
            "connect(player.CharacterRemoving, function()\n    -- [WALK68:P3B] เลื่อน 25 → 60 วิ และถ้าเพิ่งขอ Respawn ไป ให้รอก่อนตัดสิน rejoin\n    task.delay(60, function()\n        if S.running and not player.Character and CFG.AutoRejoin\n            and os.clock() - (S.lastRespawnReq or 0) > 45 then\n            tryRejoin(\"character missing too long\")\n        end\n    end)\nend)",
            "rejoin delay + guard",
        ),
        (
            "if CFG.AutoStart then setFullAuto(true) end",
            "-- [WALK68:P3B] telemetry: รายชื่อรีโมตใน AntRemotes ทั้งหมด (ดู log หารีโมตคำสั่งที่ใช้ประโยชน์ได้)\ntask.spawn(function()\n    local folder = ReplicatedStorage:FindFirstChild(\"AntRemotes\")\n    if not folder then return end\n    local names = {}\n    for _, r in ipairs(folder:GetChildren()) do\n        names[#names + 1] = r.Name .. \"(\" .. r.ClassName .. \")\"\n    end\n    print(\"[NEWTJ] AntRemotes: \" .. table.concat(names, \", \"))\nend)\n\nif CFG.AutoStart then setFullAuto(true) end",
            "AntRemotes telemetry",
        ),
    ]
    for old, new, label in steps:
        src = replace_exact(src, old, new, label)
    if MARK3B not in src or "local function requestRespawn" not in src:
        raise ValueError("[FAIL] P3B sanity: required markers missing")
    return src

P3C_THINK_GUARD_OLD = '''    if JOY.calibrating then
        if os.clock() - (JOY.calibStart or 0) > CFG.JoyCalibTimeout then
            JOY.gen += 1
            JOY.calibrating = false
            JOY.dir = Vector3.zero
            JOY.channel, JOY.reason = "NONE", "calibration timeout"
        else
            return
        end
    end'''

P3C_THINK_GUARD_NEW = '''    -- [WALK68:P3C] ระหว่าง calibrate ไม่หยุดคิดหาเป้า — งดเฉพาะการเดิน แต่สแกน/เลือกเป้าต่อ
    local busyCalib = false
    if JOY.calibrating then
        if os.clock() - (JOY.calibStart or 0) > CFG.JoyCalibTimeout then
            JOY.gen += 1
            JOY.calibrating = false
            JOY.dir = Vector3.zero
            JOY.channel, JOY.reason = "NONE", "calibration timeout"
        else
            busyCalib = true
        end
    end'''

def patch_p3c(src):
    if MARK3C in src:
        return src
    steps = [
        (
            "    JoyCalibTimeout = 8,\n    JoyTurnRateDeg = 240,\n    ArriveDeadband = 3.5,\n    ArriveSlowDist = 8,\n    BehindHystIn = 6,",
            "    JoyCalibTimeout = 8,\n    BehindHystIn = 6,",
            "remove CFG deadband/turnrate",
        ),
        (
            "    cfg.JoyCalibTimeout = clampNumber(cfg.JoyCalibTimeout, 2, 20, 8)\n    cfg.JoyTurnRateDeg = clampNumber(cfg.JoyTurnRateDeg, 60, 720, 240)\n    cfg.ArriveDeadband = clampNumber(cfg.ArriveDeadband, 1, 10, 3.5)\n    cfg.ArriveSlowDist = clampNumber(cfg.ArriveSlowDist, 2, 20, 8)\n    cfg.BehindHystIn = clampNumber(cfg.BehindHystIn, 0, 20, 6)",
            "    cfg.JoyCalibTimeout = clampNumber(cfg.JoyCalibTimeout, 2, 20, 8)\n    cfg.BehindHystIn = clampNumber(cfg.BehindHystIn, 0, 20, 6)",
            "remove clamps deadband/turnrate",
        ),
        (P3_DRIVE_TO_NEW, P3_DRIVE_TO_OLD, "revert driveTo (continuous walk)"),
        (
            "}\n\nlocal JOY_LAST_DIR, JOY_DIR_T = Vector3.zero, 0\n\nlocal rigChar, rigHum, rigRoot = nil, nil, nil",
            "}\n\nlocal rigChar, rigHum, rigRoot = nil, nil, nil",
            "remove turn-rate state",
        ),
        (
            "function JOY_RELEASE()\n    JOY.dir = Vector3.zero\n    JOY_LAST_DIR = Vector3.zero\nend",
            "function JOY_RELEASE()\n    JOY.dir = Vector3.zero\nend",
            "revert JOY_RELEASE",
        ),
        (
            "connect(player.CharacterAdded, function()\n    JOY.gen += 1\n    JOY_LAST_DIR = Vector3.zero\n    JOY.calibrating = false",
            "connect(player.CharacterAdded, function()\n    JOY.gen += 1\n    JOY.calibrating = false",
            "revert respawn reset",
        ),
        (
            "    RebirthKeywords = { \"REBIRTH\" },\n    BuffKeywords = { \"buff\", \"orb\", \"crystal\", \"potion\", \"boost\", \"relic\", \"x2\" },",
            "    RebirthKeywords = { \"REBIRTH\" },",
            "remove BuffKeywords",
        ),
        (
            "    cfg.RebirthKeywords = normalizeKeywords(cfg.RebirthKeywords)\n    cfg.BuffKeywords = normalizeKeywords(cfg.BuffKeywords)",
            "    cfg.RebirthKeywords = normalizeKeywords(cfg.RebirthKeywords)",
            "remove BuffKeywords clamp",
        ),
        (
            "local WorldIndex = { enemies = {}, safeZones = {}, buffs = {} }",
            "local WorldIndex = { enemies = {}, safeZones = {} }",
            "remove WorldIndex buffs",
        ),
        (
            "local function indexRemove(inst)\n    WorldIndex.enemies[inst] = nil\n    WorldIndex.safeZones[inst] = nil\n    WorldIndex.buffs[inst] = nil\nend",
            "local function indexRemove(inst)\n    WorldIndex.enemies[inst] = nil\n    WorldIndex.safeZones[inst] = nil\nend",
            "remove indexRemove buffs",
        ),
        (
            "    -- [WALK68:P3B] \u0e40\u0e01\u0e47\u0e1a index \u0e1a\u0e31\u0e1f/orb \u0e40\u0e1e\u0e37\u0e48\u0e2d\u0e43\u0e0a\u0e49\u0e40\u0e14\u0e34\u0e19\u0e44\u0e1b\u0e40\u0e01\u0e47\u0e1a\u0e15\u0e2d\u0e19\u0e2b\u0e32\u0e40\u0e1b\u0e49\u0e32\u0e44\u0e21\u0e48\u0e44\u0e14\u0e49\n    if matchKeyword(string.lower(inst.Name), CFG.BuffKeywords or {}) then WorldIndex.buffs[inst] = true end\nend",
            "end",
            "remove indexCandidate buffs",
        ),
        (
            "    local buffs = {}\n    for inst in pairs(WorldIndex.buffs) do\n        if not inst.Parent then WorldIndex.buffs[inst] = nil else\n            local pos = getPosition(inst)\n            if pos and (pos - origin).Magnitude <= 400 then table.insert(buffs, { pos = pos }) end\n        end\n    end\n    S.buffs = buffs\n    S.safeZones, S.targets = safe, targets",
            "    S.safeZones, S.targets = safe, targets",
            "remove scanTargets buffs",
        ),
        (
            "    -- [WALK68:P3B] \u0e21\u0e35\u0e1a\u0e31\u0e1f/orb \u0e43\u0e01\u0e25\u0e49\u0e46 \u2192 \u0e40\u0e14\u0e34\u0e19\u0e44\u0e1b\u0e40\u0e01\u0e47\u0e1a\u0e01\u0e48\u0e2d\u0e19 (\u0e44\u0e21\u0e48\u0e2b\u0e19\u0e35 \u0e44\u0e21\u0e48\u0e2d\u0e22\u0e39\u0e48\u0e43\u0e19 safe zone)\n    local bestBuff, bestBD\n    for _, b in ipairs(S.buffs or {}) do\n        local d = (b.pos - hrp.Position).Magnitude\n        if d <= 250 and not isSafeZoneAt(b.pos, 12)\n            and (not S.fleeFrom or now >= S.fleeUntil or (b.pos - S.fleeFrom).Magnitude > 60) then\n            if not bestBD or d < bestBD then bestBuff, bestBD = b.pos, d end\n        end\n    end\n    if bestBuff then return bestBuff end\n",
            "",
            "remove pickRoamPoint buff preference",
        ),
        (
            "    -- [WALK68:P3] \u0e2d\u0e22\u0e39\u0e48\u0e43\u0e19\u0e23\u0e30\u0e22\u0e30\u0e15\u0e35\u0e41\u0e25\u0e49\u0e27: \u0e2b\u0e22\u0e38\u0e14\u0e40\u0e14\u0e34\u0e19 \u0e44\u0e21\u0e48\u0e44\u0e25\u0e48\u0e08\u0e31\u0e14\u0e15\u0e33\u0e41\u0e2b\u0e19\u0e48\u0e07\u0e15\u0e48\u0e2d (\u0e01\u0e31\u0e19\u0e27\u0e19\u0e15\u0e31\u0e27\u0e23\u0e2d\u0e1a\u0e40\u0e1b\u0e49\u0e32)\n    if dist <= radius + (CFG.AttackRange or 6) then\n        if JOY.channel == \"MOVE\" then JOY.dir = Vector3.zero end\n        return false\n    end\n",
            "",
            "remove attack-range stop",
        ),
        (P3C_THINK_GUARD_OLD, P3C_THINK_GUARD_NEW, "think keeps targeting during calib"),
        (
            "    local moving = false\n    if zone then",
            "    local moving = false\n    if busyCalib then\n        S.state = \"CALIB\"\n        if now >= S.retargetAt then\n            local cand, isBoss = pickTarget()\n            if cand ~= S.target then S.pathPoints = nil; S.pathGoal = nil; S.behindMode = false end\n            S.target, S.targetIsBoss = cand, isBoss\n            if cand then S.targetRadius = (getRadiusHeight(cand)) end\n            S.retargetAt = now + 0.25\n        end\n    elseif zone then",
            "busyCalib targeting branch",
        ),
        (
            "            S.retargetAt = now + 1.0",
            "            S.retargetAt = now + 0.25",
            "faster retarget",
        ),
    ]
    for old, new, label in steps:
        src = replace_exact(src, old, new, label)
    if MARK3C not in src:
        raise ValueError("[FAIL] P3C sanity: required markers missing")
    return src

def patch_p3d(src):
    if MARK3D in src:
        return src
    steps = [
        (
            "                S.roamLastDir = a + GOLD -- \u0e23\u0e2d\u0e1a\u0e2b\u0e19\u0e49\u0e32\u0e40\u0e23\u0e34\u0e48\u0e21\u0e17\u0e34\u0e28\u0e43\u0e2b\u0e21\u0e48\u0e15\u0e48\u0e2d\u0e08\u0e32\u0e01\u0e23\u0e2d\u0e1a\u0e40\u0e01\u0e48\u0e32 \u0e04\u0e23\u0e2d\u0e1a\u0e04\u0e25\u0e38\u0e21\u0e17\u0e31\u0e49\u0e07\u0e41\u0e21\u0e1e",
            "                -- [WALK68:P3D] \u0e08\u0e33\u0e17\u0e34\u0e28\u0e17\u0e35\u0e48\u0e40\u0e14\u0e34\u0e19\u0e08\u0e23\u0e34\u0e07\u0e44\u0e27\u0e49\u0e40\u0e14\u0e34\u0e19\u0e15\u0e48\u0e2d\u0e43\u0e2b\u0e49\u0e15\u0e23\u0e07 (\u0e40\u0e14\u0e34\u0e21\u0e1a\u0e27\u0e01 golden angle 137\u00b0 \u0e17\u0e38\u0e01\u0e23\u0e2d\u0e1a \u0e17\u0e33\u0e43\u0e2b\u0e49\u0e27\u0e01\u0e01\u0e25\u0e31\u0e1a)\n                S.roamLastDir = a",
            "keep forward heading",
        ),
        (
            "        if S.target and not targetAlive(S.target) then S.target = nil; S.pathPoints = nil end",
            "        if S.target and not targetAlive(S.target) then S.target = nil; S.pathPoints = nil; S.roamPoint = nil end",
            "fresh roam point after kill",
        ),
        (
            "            S.blacklist[inst] = os.clock() + CFG.BlacklistTime; S.target = nil; return false",
            "            S.blacklist[inst] = os.clock() + CFG.BlacklistTime; S.target = nil; S.roamPoint = nil; return false",
            "fresh roam point on goal fail",
        ),
        (
            "        S.blacklist[inst] = os.clock() + CFG.BlacklistTime; S.target = nil; S.pathPoints = nil; return false",
            "        S.blacklist[inst] = os.clock() + CFG.BlacklistTime; S.target = nil; S.pathPoints = nil; S.roamPoint = nil; return false",
            "fresh roam point on walk fail",
        ),
    ]
    for old, new, label in steps:
        src = replace_exact(src, old, new, label)
    if MARK3D not in src:
        raise ValueError("[FAIL] P3D sanity: required markers missing")
    return src

def patch_p1(src):
    if MARK in src:
        return src
    src = replace_exact(src, "    DirectWalkDist = 45,", "    DirectWalkDist = 45,\n" + CFG_KEYS, "CFG keys")
    src = replace_exact(
        src,
        "    cfg.DirectWalkDist = clampNumber(cfg.DirectWalkDist, 10, 120, 45)",
        "    cfg.DirectWalkDist = clampNumber(cfg.DirectWalkDist, 10, 120, 45)\n" + CFG_CLAMP,
        "CFG clamp",
    )
    start = "-- ===================== HUMAN JOYSTICK LAYER (v6.3 + v6.4 watchdog) ====================="
    end = "-- ===================== WORLD INDEX ====================="
    if src.count(start) != 1 or src.count(end) != 1:
        raise ValueError("[FAIL] JOY region: expected 1 start and 1 end anchor")
    a = src.index(start)
    b = src.index(end, a)
    if b <= a:
        raise ValueError("[FAIL] JOY region: invalid anchor order")
    src = src[:a] + JOY_BLOCK + "\n\n" + src[b:]
    src = replace_exact(src, "    if JOY.calibrating then return end", THINK_GUARD, "think timeout guard")
    old_off = """        JOY_RELEASE()
        local _, h, r = getChar()
        if h and r then pcall(function() h:MoveTo(r.Position) end) end"""
    src = replace_exact(src, old_off, "        JOY_RELEASE()", "manual joystick release")
    if MARK not in src or "local function calibrateJoyRaw(token)" not in src:
        raise ValueError("[FAIL] P1 sanity: required calibration markers missing")
    return src

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--phase", required=True, choices=("p1", "p2", "p3", "p3b", "p3c", "p3d", "p4", "p5", "p6"))
    ap.add_argument("--file", default="Main.lua")
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()
    patchers = {"p1": patch_p1, "p3": patch_p3, "p3b": patch_p3b, "p3c": patch_p3c, "p3d": patch_p3d}
    patch = patchers.get(args.phase)
    if patch is None:
        print(f"[TODO] phase {args.phase} is not implemented yet")
        return 0
    path = pathlib.Path(args.file)
    if not path.is_file():
        print(f"[FAIL] file not found: {path}", file=sys.stderr)
        return 2
    original = path.read_text(encoding="utf-8")
    try:
        updated = patch(original)
    except ValueError as exc:
        print(str(exc), file=sys.stderr)
        return 1
    if updated == original:
        print(f"[SKIP] {args.phase.upper()} already applied; no changes")
        return 0
    print(f"[OK] {args.phase.upper()}: {len(original)} -> {len(updated)} chars")
    if args.check:
        print("[CHECK] dry run, nothing written")
        return 0
    backup = path.with_suffix(path.suffix + ".bak")
    if not backup.exists():
        backup.write_text(original, encoding="utf-8")
    path.write_text(updated, encoding="utf-8", newline="\n")
    handoff = path.parent / "docs" / "HANDOFF.md"
    handoff.parent.mkdir(parents=True, exist_ok=True)
    if not handoff.exists():
        handoff.write_text("# HANDOFF - TJHUNT WALK CORE v6.8\n\n| UTC | phase | file | note |\n|---|---|---|---|\n", encoding="utf-8")
    stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M")
    with handoff.open("a", encoding="utf-8") as stream:
        stream.write(f"| {stamp} | {args.phase.upper()} | {path.name} | applied by patcher |\n")
    print(f"[WRITE] {path} (backup: {backup.name})")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
