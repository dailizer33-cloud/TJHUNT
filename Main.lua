---

---

--[[
NEWTJ HUNT MODE v6.7 | [🐜] Ant Evolution — CONTINUOUS RUN (Full Auto)
หลักการออกแบบ
ตัวละครเป็นแม่เหล็ก  : ไม่มีระบบเก็บ/วาปหา/ตามล่า orb และ event (เดินเฉยๆ เกมดูดเข้าตัวเอง)
เดินต่อเนื่อง        : HUMAN JOYSTICK LAYER - Humanoid:Move ทุกเฟรม (priority 3000 ชนะ controller เกม)
                       fallback Humanoid:MoveTo + Pathfinding (ไม่แตะ WalkSpeed / ไม่ TP / ไม่ noclip)
auto-calibrate        : วัดเองตอนเข้าเกมและหลัง respawn/evolve ว่าท่อไหนขยับจริง (MOVETO / MOVE / BLOCKED)
กัน error 267        : ข้ามเป้าที่บั๊ก + ไม่ขึ้นต้นไม้/ภูเขา + cooldown Respawn
หามอนทั้งแมพ         : สแกนมอนทุกตัวที่มี Humanoid (ยกเว้นโซนห้าม) เข้าตีเฉพาะที่พลังพอ
Power Stall หลายระดับ: Soft(กระโดด) → Med(เปลี่ยนทาง) → Hard(Respawn) เมื่อพลังไม่เพิ่ม
Auto-Rejoin          : กลับเข้าเซิร์ฟอัตโนมัติเมื่อโดนเตะ (ใช้ TeleportService)
v6.4 fix             : เพิ่ม watchdog สั่ง calibrate ใหม่เมื่อเดินติดหลัง Evolve / rig เปลี่ยน
                       ตรวจ network ownership และ anchored ของ HumanoidRootPart
v6.5 fix             : walkTo - รีเซ็ต pathFailCount เมื่อเดินตรงถึง/ไปถึงจุดหมาย กันตัวนับค้าง
                       pickRoamPoint - หมุนทิศ golden angle 28 ทิศ/รอบ + จำทิศล่าสุด + fallback
                       จุดที่ดีที่สุด ไม่สุ่มซ้ำทิศเดิมจนเดินวนไม่เข้า bug
                       calibrateJoy - ถ้า JOY.channel ค้าง NONE/BLOCKED ให้ calibrate ใหม่อัตโนมัติ
                       Curse/Skill - fire("Move") แก้เป็น fire("Curse") + เพิ่มลูปยิง fire("Skill")
v6.6 fix             : Chain Lightning - แทน Curse ยิงใส่เป้าหมายทุก 2 วิ (ส่งตัวมอนไปกับ shot)
                       เข้าเก็บมอน - เดินเข้าหาแบบยาวต่อเนื่อง (DirectWalkDist 45 + chase ตรงๆ
                       + throttle MoveTo) ไม่ขยับเข้าหาทีละนิดแบบสะดุดอีกต่อไป
v6.7 fix             : การเดินเป็นท่า "กดหน้าจอแล้วลากค้าง" - calibrate ทดสอบ Human Joystick
                       (Move ทุกเฟรม) ก่อนเสมอ ถ้าจอยค้างเดินได้จะใช้ท่านี้ตลอด
                       ไม่สลับไป MoveTo แบบเดิม (สถานะแสดง Joy: MOVE (HOLD))
]]

local CFG = {
    AutoStart = true,
    -- ===== MOVEMENT =====
    RoamMinDist = 90, RoamMaxDist = 200, RoamArriveDist = 12, RoamPointLife = 18,
    RoamMaxClimb = 11,
    PathRefresh = 1.0, LookAhead = 10, EdgeCheckDist = 12,
    DirectWalkDist = 45,
    JoyHoldPriority = 3000,
    JoyUseHeartbeat = true,
    JoyUsePreSim = false,
    JoyCalibTimeout = 8,
    JoyTurnRateDeg = 240,
    ArriveDeadband = 3.5,
    ArriveSlowDist = 8,
    BehindHystIn = 6,
    BehindHystOut = 14,
    SafeZoneExitMargin = 15,
    PathGoalDriftEngaged = 22,
    DetourCooldown = 6,
    RecalibBackoffBase = 30,
    SafeZoneRadius = 85,
    -- ===== FILTER =====
    SkyMaxHeight = 10,
    GroundProbe = 220,
    CheckEmbedded = true,
    ProgressWindow = 4.0,
    ProgressMinGain = 2.5,
    BlacklistTime = 45,
    HardStuckTime = 30,
    ResetCooldown = 75,
    -- ===== POWER STALL (หลายระดับ) =====
    PowerStallSoft = 5.0,
    PowerStallMed  = 8.0,
    PowerStallHard = 10.0,
    PowerStallGrace = 12.0,
    AutoRejoin = true,
    -- ===== COMBAT =====
    AttackRange = 6, BehindOffset = 3, SkillRange = 60,
    BiteInterval = 0.60, SkillInterval = 5.0, AbilityInterval = 2.0,
    ChainInterval = 2.0,
    MobEnabled = true, MobRange = 180,
    BossEnabled = true, BossEngageDist = 90, BossLeashDist = 140,
    BossPowerRatio = 1.0,
    BossMinPower = 0,
    BossStartHealthPct = 0.7, BossRetreatHealthPct = 0.35, BossRetreatCooldown = 90,
    MobPowerRatio = 0.92,
    MobMinPower = 0,
    MobStartHealthPct = 0.50,
    MaxHuntDist = 2200,
    PreferFlatHeight = 16,
    PowerStatNames = { "Power", "Strength", "Damage", "Level", "Size", "Stage" },
    -- ===== TIMERS =====
    ThinkInterval = 0.15, ScanInterval = 1.2, UiInterval = 0.5,
    EvolveInterval = 8.0, RebirthInterval = 3.0, RebirthScan = 3.0,
    -- ===== KEYWORDS =====
    MobKeywords = {},
    BossKeywords = { "HORNET", "TITAN", "GOLDEN_MANTIS", "ORCHID_MANTIS", "MEGA", "STANKING", "GIANT", "ANTEATER", "MANTIS", "QUEEN", "WASP", "BEE", "SCORPION", "BEETLE", "SPIDER", "CENTIPEDE", "KING", "ALPHA", "ELITE", "MYTHIC", "LEGEND", "ANCIENT" },
    EventKeywords = { "TREASURE_HUNT" },
    SafeKeywords = { "safe", "spawn", "shield", "lobby", "base", "shop", "npc", "villager", "merchant", "quest", "home" },
    RebirthKeywords = { "REBIRTH" },
    BuffKeywords = { "buff", "orb", "crystal", "potion", "boost", "relic", "x2" },
}

local function clampNumber(value, minimum, maximum, fallback)
    value = tonumber(value)
    if not value then return fallback end
    return math.clamp(value, minimum, maximum)
end

local function normalizeKeywords(list)
    local out, seen = {}, {}
    for _, value in ipairs(list or {}) do
        local keyword = string.lower(tostring(value))
        if keyword ~= "" and not seen[keyword] then
            seen[keyword] = true
            table.insert(out, keyword)
        end
    end
    return out
end

local function validateConfig(cfg)
    cfg.RoamMinDist = clampNumber(cfg.RoamMinDist, 40, 600, 120)
    cfg.RoamMaxDist = math.max(clampNumber(cfg.RoamMaxDist, 60, 900, 220), cfg.RoamMinDist + 20)
    cfg.RoamArriveDist = clampNumber(cfg.RoamArriveDist, 4, 60, 12)
    cfg.RoamPointLife = clampNumber(cfg.RoamPointLife, 5, 120, 20)
    cfg.RoamMaxClimb = clampNumber(cfg.RoamMaxClimb, 4, 60, 11)
    cfg.PathRefresh = clampNumber(cfg.PathRefresh, 0.2, 10, 1)
    cfg.LookAhead = clampNumber(cfg.LookAhead, 2, 50, 10)
    cfg.SkyMaxHeight = clampNumber(cfg.SkyMaxHeight, 3, 100, 10)
    cfg.ProgressWindow = clampNumber(cfg.ProgressWindow, 1.5, 20, 4)
    cfg.ProgressMinGain = clampNumber(cfg.ProgressMinGain, 0.5, 20, 2.5)
    cfg.BlacklistTime = clampNumber(cfg.BlacklistTime, 5, 600, 45)
    cfg.HardStuckTime = clampNumber(cfg.HardStuckTime, 10, 300, 30)
    cfg.ResetCooldown = clampNumber(cfg.ResetCooldown, 20, 600, 75)
    cfg.PowerStallSoft = clampNumber(cfg.PowerStallSoft, 2, 30, 5)
    cfg.PowerStallMed  = clampNumber(cfg.PowerStallMed, 3, 40, 8)
    cfg.PowerStallHard = clampNumber(cfg.PowerStallHard, 5, 60, 10)
    cfg.PowerStallGrace = clampNumber(cfg.PowerStallGrace, 5, 60, 12)
    cfg.AttackRange = clampNumber(cfg.AttackRange, 1, 30, 6)
    cfg.BehindOffset = clampNumber(cfg.BehindOffset, 0, 20, 3)
    cfg.SkillRange  = clampNumber(cfg.SkillRange, 5, 300, 60)
    cfg.BiteInterval = clampNumber(cfg.BiteInterval, 0.1, 5, 0.60)
    cfg.SkillInterval = clampNumber(cfg.SkillInterval, 0.5, 60, 5)
    cfg.AbilityInterval = clampNumber(cfg.AbilityInterval, 0.5, 60, 2)
    cfg.ChainInterval = clampNumber(cfg.ChainInterval, 0.5, 60, 2)
    cfg.DirectWalkDist = clampNumber(cfg.DirectWalkDist, 10, 120, 45)
    cfg.JoyHoldPriority = math.floor(clampNumber(cfg.JoyHoldPriority, 2000, 3500, 3000))
    cfg.JoyUseHeartbeat = cfg.JoyUseHeartbeat == true
    cfg.JoyUsePreSim = cfg.JoyUsePreSim == true
    cfg.JoyCalibTimeout = clampNumber(cfg.JoyCalibTimeout, 2, 20, 8)
    cfg.JoyTurnRateDeg = clampNumber(cfg.JoyTurnRateDeg, 60, 720, 240)
    cfg.ArriveDeadband = clampNumber(cfg.ArriveDeadband, 1, 10, 3.5)
    cfg.ArriveSlowDist = clampNumber(cfg.ArriveSlowDist, 2, 20, 8)
    cfg.BehindHystIn = clampNumber(cfg.BehindHystIn, 0, 20, 6)
    cfg.BehindHystOut = clampNumber(cfg.BehindHystOut, 4, 30, 14)
    cfg.SafeZoneExitMargin = clampNumber(cfg.SafeZoneExitMargin, 0, 60, 15)
    cfg.PathGoalDriftEngaged = clampNumber(cfg.PathGoalDriftEngaged, 12, 60, 22)
    cfg.DetourCooldown = clampNumber(cfg.DetourCooldown, 1, 30, 6)
    cfg.RecalibBackoffBase = clampNumber(cfg.RecalibBackoffBase, 10, 120, 30)
    cfg.MobRange = clampNumber(cfg.MobRange, 5, 400, 180)
    cfg.BossEngageDist = clampNumber(cfg.BossEngageDist, 10, 400, 90)
    cfg.BossLeashDist = math.max(clampNumber(cfg.BossLeashDist, 20, 600, 140), cfg.BossEngageDist)
    cfg.BossPowerRatio = clampNumber(cfg.BossPowerRatio, 0, 1000, 1)
    cfg.BossMinPower = clampNumber(cfg.BossMinPower, 0, math.huge, 0)
    cfg.BossStartHealthPct = clampNumber(cfg.BossStartHealthPct, 0, 1, 0.7)
    cfg.BossRetreatHealthPct = clampNumber(cfg.BossRetreatHealthPct, 0, 1, 0.35)
    cfg.BossRetreatCooldown = clampNumber(cfg.BossRetreatCooldown, 5, 900, 90)
    cfg.MobPowerRatio = clampNumber(cfg.MobPowerRatio, 0, 1000, 0.92)
    cfg.MobMinPower = clampNumber(cfg.MobMinPower, 0, math.huge, 0)
    cfg.MobStartHealthPct = clampNumber(cfg.MobStartHealthPct, 0, 1, 0.50)
    cfg.MaxHuntDist = clampNumber(cfg.MaxHuntDist, 200, 5000, 2200)
    cfg.PreferFlatHeight = clampNumber(cfg.PreferFlatHeight, 4, 80, 16)
    cfg.ThinkInterval = clampNumber(cfg.ThinkInterval, 0.05, 1, 0.15)
    cfg.ScanInterval = clampNumber(cfg.ScanInterval, 0.2, 10, 1.2)
    cfg.UiInterval = clampNumber(cfg.UiInterval, 0.2, 5, 0.5)
    cfg.EvolveInterval = clampNumber(cfg.EvolveInterval, 1, 120, 8)
    cfg.RebirthInterval = clampNumber(cfg.RebirthInterval, 1, 120, 3)
    cfg.RebirthScan = clampNumber(cfg.RebirthScan, 1, 60, 3)
    cfg.MobKeywords = normalizeKeywords(cfg.MobKeywords)
    cfg.BossKeywords = normalizeKeywords(cfg.BossKeywords)
    cfg.EventKeywords = normalizeKeywords(cfg.EventKeywords)
    cfg.SafeKeywords = normalizeKeywords(cfg.SafeKeywords)
    cfg.RebirthKeywords = normalizeKeywords(cfg.RebirthKeywords)
    cfg.BuffKeywords = normalizeKeywords(cfg.BuffKeywords)
    return cfg
end

CFG = validateConfig(CFG)

local ENV = (getgenv and getgenv()) or _G
if type(ENV.NEWTJ_FARM_STOP) == "function" then pcall(ENV.NEWTJ_FARM_STOP) end

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local PLACE_ID = game.PlaceId

local parent
pcall(function() if type(gethui) == "function" then parent = gethui() end end)
parent = parent or (player and player:FindFirstChild("PlayerGui")) or game:GetService("CoreGui")

local old = parent:FindFirstChild("NEWTJ_FullAuto")
if old then pcall(function() old:Destroy() end) end

local weak = function() return setmetatable({}, { __mode = "k" }) end

local S = {
    running = true, fullAuto = false, locked = false,
    biteOn = false, skillOn = false, abilityOn = false, mobOn = false, bossOn = false, rebirthOn = false, roamOn = false, chainOn = false,
    lastFire = {}, remotes = {},
    lastMoveTo = 0, lastMoveToPos = nil,
    targets = {}, safeZones = {}, lastScan = 0, retargetAt = 0,
    target = nil, targetIsBoss = false, targetRadius = 3, inSafeZone = false, state = "IDLE",
    pathPoints = nil, pathIndex = 1, pathTime = 0, pathGoal = nil, pathBlocked = false,
    waypointStarted = 0, pathFailCount = 0, lastJump = 0,
    roamPoint = nil, roamExpire = 0, fleeFrom = nil, fleeUntil = 0,
    blacklist = weak(), verdict = weak(), bugSeen = weak(), bugCount = 0, bossCooldownUntil = 0,
    stuckRefPos = nil, stuckRefTime = 0, stuckLevel = 0, stuckSince = nil, lastReset = 0, resetCount = 0,
    lastPower = nil, lastPowerTime = 0, powerStallLevel = 0, powerGraceUntil = 0,
    okReb = 0, failReb = 0, rejoinCount = 0,
    lastCalib = 0, roamLastDir = nil,
    behindMode = false, lastDetour = 0, recalibFails = 0, lastRespawnReq = 0,
}

local conns = {}
local function connect(sig, cb) local c = sig:Connect(cb); table.insert(conns, c); return c end

local function stop()
    S.running = false
    if type(JOY_RELEASE) == "function" then JOY_RELEASE() end
    pcall(function() RunService:UnbindFromRenderStep("NEWTJ_Joy") end)
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    table.clear(conns)
    if ENV.NEWTJ_FARM_STOP then ENV.NEWTJ_FARM_STOP = nil end
end
ENV.NEWTJ_FARM_STOP = stop

-- ============================== UTILS ==============================
local function getChar()
    local c = player.Character; if not c then return nil, nil, nil end
    return c, c:FindFirstChildOfClass("Humanoid"), c:FindFirstChild("HumanoidRootPart")
end

local function getRemote(name)
    local cached = S.remotes[name]
    if cached and cached.Parent then return cached end
    local folder = ReplicatedStorage:FindFirstChild("AntRemotes")
    local r = folder and folder:FindFirstChild(name) or nil
    S.remotes[name] = r
    return r
end

local function fire(name, ...)
    local r = getRemote(name); if not r then return false end
    local args = table.pack(...)
    if r:IsA("RemoteFunction") then
        task.spawn(function() pcall(function() r:InvokeServer(table.unpack(args, 1, args.n)) end) end)
        return true
    end
    return (pcall(function() r:FireServer(table.unpack(args, 1, args.n)) end))
end

local function getPosition(inst)
    if inst:IsA("BasePart") then return inst.Position end
    if inst:IsA("Model") then
        local p = inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart")
        if p then return p.Position end
        local ok, pv = pcall(function() return inst:GetPivot() end)
        if ok and pv then return pv.Position end
    end
    return nil
end

local function getRadiusHeight(inst)
    local ok, e = pcall(function() return inst:GetExtentsSize() end)
    if ok and e then return math.max(e.X, e.Z) * 0.5, e.Y end
    return 3, 4
end

local function matchKeyword(lowerName, lowerList)
    for _, k in ipairs(lowerList) do
        if string.find(lowerName, k, 1, true) then return true end
    end
    return false
end

local function makeRayParams(extra)
    local rp = RaycastParams.new(); rp.FilterType = Enum.RaycastFilterType.Exclude
    local list = {}; local char = player.Character
    if char then table.insert(list, char) end
    if extra then for _, e in ipairs(extra) do table.insert(list, e) end end
    rp.FilterDescendantsInstances = list; rp.IgnoreWater = true; return rp
end

local function groundHit(pos, ignore)
    return workspace:Raycast(pos + Vector3.new(0, 15, 0), Vector3.new(0, -80, 0), makeRayParams(ignore))
end

local function hasGroundAhead(fromPos, dirFlat)
    local start = fromPos + dirFlat * CFG.EdgeCheckDist + Vector3.new(0, 3, 0)
    return workspace:Raycast(start, Vector3.new(0, -50, 0), makeRayParams(nil)) ~= nil
end

local function clearLine(fromPos, toPos, ignore)
    local d = toPos - fromPos
    if d.Magnitude < 1 then return true end
    return workspace:Raycast(fromPos, d, makeRayParams(ignore and { ignore } or nil)) == nil
end

local function targetAlive(inst)
    if not inst or not inst.Parent then return false end
    local hum = inst:FindFirstChildOfClass("Humanoid")
    return hum ~= nil and hum.Health > 0
end

-- ===================== HUMAN JOYSTICK LAYER (WALK CORE v6.8) =====================
-- [WALK68:P1] Cached rig + hold writer + asynchronous generation-fenced calibration.
local JOY = {
    dir = Vector3.zero, channel = "NONE", calibrating = false, reason = nil,
    gen = 0, calibStart = 0,
}

local JOY_LAST_DIR, JOY_DIR_T = Vector3.zero, 0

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
    JOY_LAST_DIR = Vector3.zero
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

-- [WALK68:P3] driveTo: arrive deadband + analog slow + turn-rate limit (กันหมุนตัว/เดินส่าย)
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
            -- [WALK68:P3] backoff: BLOCKED ซ้ำๆ ให้ห่างการ calibrate ขึ้นเป็นเท่าตัว
            if result == "BLOCKED" then
                S.recalibFails = math.min((S.recalibFails or 0) + 1, 5)
            else
                S.recalibFails = 0
            end
        end
        JOY.calibrating = false
        JOY.dir = Vector3.zero
    end)
    return JOY.channel
end

-- [WALK68:P3B] ตาย → ขอ Respawn ผ่านรีโมตทันที (เกมไม่ respawn ให้เร็ว จน script เข้าใจว่าหลุดแล้ว rejoin)
local function requestRespawn(reason)
    local now = os.clock()
    if now - (S.lastRespawnReq or 0) < 5 then return end
    S.lastRespawnReq = now
    warn("[NEWTJ] Respawn requested (" .. tostring(reason) .. ")")
    if not fire("Respawn") then fire("Reset") end
end

connect(player.CharacterAdded, function()
    JOY.gen += 1
    JOY_LAST_DIR = Vector3.zero
    JOY.calibrating = false
    JOY.dir = Vector3.zero
    JOY.channel = "NONE"
    rigChar, rigHum, rigRoot = nil, nil, nil
    local c0 = player.Character
    local h0 = c0 and c0:FindFirstChildOfClass("Humanoid")
    if h0 then
        connect(h0.Died, function() requestRespawn("died") end)
    end
end)


-- ===================== WORLD INDEX =====================
local WorldIndex = { enemies = {}, safeZones = {}, buffs = {} }

local function indexRemove(inst)
    WorldIndex.enemies[inst] = nil
    WorldIndex.safeZones[inst] = nil
    WorldIndex.buffs[inst] = nil
end

local function indexCandidate(inst)
    if not inst or not inst.Parent then return end
    local char = player.Character
    if char and (inst == char or inst:IsDescendantOf(char)) then return end
    if inst:IsA("Model") then
        if Players:GetPlayerFromCharacter(inst) then return end
        local name = string.lower(inst.Name)
        if matchKeyword(name, CFG.SafeKeywords) then WorldIndex.safeZones[inst] = true end
        if inst:FindFirstChildOfClass("Humanoid") and not matchKeyword(name, CFG.EventKeywords) then
            local isBoss = matchKeyword(name, CFG.BossKeywords)
            local isMob = (#CFG.MobKeywords == 0) or matchKeyword(name, CFG.MobKeywords)
            if isBoss or isMob then WorldIndex.enemies[inst] = true end
        end
    elseif inst:IsA("BasePart") then
        if matchKeyword(string.lower(inst.Name), CFG.SafeKeywords) then WorldIndex.safeZones[inst] = true end
    end
    -- [WALK68:P3B] เก็บ index บัฟ/orb เพื่อใช้เดินไปเก็บตอนหาเป้าไม่ได้
    if matchKeyword(string.lower(inst.Name), CFG.BuffKeywords or {}) then WorldIndex.buffs[inst] = true end
end

task.spawn(function()
    local n = 0
    for _, inst in ipairs(workspace:GetDescendants()) do
        if not S.running then return end
        indexCandidate(inst)
        n += 1
        if n % 800 == 0 then task.wait() end
    end
end)

connect(workspace.DescendantAdded, function(inst)
    if inst:IsA("Model") then indexCandidate(inst)
    elseif inst:IsA("Humanoid") and inst.Parent then indexCandidate(inst.Parent) end
end)
connect(workspace.DescendantRemoving, indexRemove)

connect(player.CharacterAdded, function()
    S.pathPoints = nil; S.pathGoal = nil; S.roamPoint = nil; S.target = nil
    S.stuckRefPos = nil; S.stuckLevel = 0; S.stuckSince = nil
    JOY_RELEASE()
    task.spawn(function() task.wait(1.2); calibrateJoy() end)
end)

-- ============================== SCAN ==============================
local function isBossName(inst) return matchKeyword(string.lower(inst.Name), CFG.BossKeywords) end

local function scanTargets()
    S.lastScan = os.clock()
    local _, _, hrp = getChar()
    local origin = hrp and hrp.Position or Vector3.zero
    local safe, targets = {}, {}
    for inst in pairs(WorldIndex.safeZones) do
        if not inst.Parent then WorldIndex.safeZones[inst] = nil else
            local pos = getPosition(inst)
            if pos and (pos - origin).Magnitude <= 400 then table.insert(safe, { pos = pos }) end
        end
    end
    local maxR = math.max(CFG.MaxHuntDist or 2200, CFG.MobRange * 1.5, CFG.BossLeashDist) + 30
    for inst in pairs(WorldIndex.enemies) do
        if not inst.Parent then WorldIndex.enemies[inst] = nil else
            local hum = inst:FindFirstChildOfClass("Humanoid")
            local pos = getPosition(inst)
            if hum and hum.Health > 0 and pos and (pos - origin).Magnitude <= maxR then
                table.insert(targets, { inst = inst, boss = isBossName(inst) })
            end
        end
    end
    local buffs = {}
    for inst in pairs(WorldIndex.buffs) do
        if not inst.Parent then WorldIndex.buffs[inst] = nil else
            local pos = getPosition(inst)
            if pos and (pos - origin).Magnitude <= 400 then table.insert(buffs, { pos = pos }) end
        end
    end
    S.buffs = buffs
    S.safeZones, S.targets = safe, targets
end

-- ===================== BUG FILTER =====================
local function terrainSolidAt(pos)
    local ok, solid = pcall(function()
        local c = Vector3.new(math.floor(pos.X / 4) * 4 + 2, math.floor(pos.Y / 4) * 4 + 2, math.floor(pos.Z / 4) * 4 + 2)
        local region = Region3.new(c - Vector3.new(2, 2, 2), c + Vector3.new(2, 2, 2))
        local mats, occ = workspace.Terrain:ReadVoxels(region, 4)
        local m = mats[1][1][1]
        return m ~= Enum.Material.Air and m ~= Enum.Material.Water and occ[1][1][1] > 0.9
    end)
    return ok and solid == true
end

local function isEmbedded(inst, pos)
    local op = OverlapParams.new()
    op.FilterType = Enum.RaycastFilterType.Exclude
    local ex = { inst }
    local c = player.Character; if c then table.insert(ex, c) end
    op.FilterDescendantsInstances = ex
    local ok, parts = pcall(function() return workspace:GetPartBoundsInBox(CFrame.new(pos), Vector3.new(0.6, 0.6, 0.6), op) end)
    if ok and parts then
        for _, p in ipairs(parts) do
            if p.CanCollide and p.Size.Magnitude > 2 and p ~= workspace.Terrain then
                local owner = p.Parent
                if not (owner and owner:FindFirstChildOfClass("Humanoid")) then return true end
            end
        end
    end
    return terrainSolidAt(pos)
end

local function targetBugReason(inst)
    local now = os.clock()
    local v = S.verdict[inst]
    if v and now - v.t < 3 then return v.bad end
    local bad
    local pos = getPosition(inst)
    if not pos then bad = "nopos" else
        local _, height = getRadiusHeight(inst)
        local hit = workspace:Raycast(pos + Vector3.new(0, 4, 0), Vector3.new(0, -CFG.GroundProbe, 0), makeRayParams({ inst }))
        if not hit then bad = "sky/void"
        else
            local feetY = pos.Y - height * 0.5
            if feetY - hit.Position.Y > CFG.SkyMaxHeight then bad = "sky"
            elseif hit.Position.Y > pos.Y + 0.75 then bad = "buried"
            elseif CFG.CheckEmbedded and isEmbedded(inst, pos) then bad = "embedded" end
        end
    end
    S.verdict[inst] = { t = now, bad = bad }
    if bad and not S.bugSeen[inst] then S.bugSeen[inst] = true; S.bugCount += 1 end
    return bad
end

-- ============================ BOSS GATE ============================
local function readStat(container, names)
    if not container then return nil end
    for _, n in ipairs(names) do
        local a = container:GetAttribute(n)
        if type(a) == "number" then return a end
        local c = container:FindFirstChild(n)
        if c and c:IsA("ValueBase") and type(c.Value) == "number" then return c.Value end
    end
    return nil
end

local function myPower()
    return readStat(player:FindFirstChild("leaderstats"), CFG.PowerStatNames)
        or readStat(player, CFG.PowerStatNames)
        or readStat(player.Character, CFG.PowerStatNames)
end

local function canFightBoss(inst, engaged)
    local _, hum = getChar()
    local bh = inst:FindFirstChildOfClass("Humanoid")
    if not hum or not bh then return false end
    if not engaged and hum.Health < hum.MaxHealth * CFG.BossStartHealthPct then return false end
    local mine, theirs = myPower(), readStat(inst, CFG.PowerStatNames)
    if CFG.BossMinPower > 0 and (not mine or mine < CFG.BossMinPower) then return false end
    if CFG.BossPowerRatio > 0 then
        if mine and theirs then
            if mine < theirs * CFG.BossPowerRatio then return false end
        elseif hum.MaxHealth < bh.MaxHealth * CFG.BossPowerRatio then
            return false
        end
    end
    return true
end

local function canFightMob(inst, engaged)
    local _, hum = getChar()
    local mh = inst:FindFirstChildOfClass("Humanoid")
    if not hum or not mh then return false end
    if not engaged and hum.Health < hum.MaxHealth * (CFG.MobStartHealthPct or 0.5) then return false end
    local mine, theirs = myPower(), readStat(inst, CFG.PowerStatNames)
    if (CFG.MobMinPower or 0) > 0 and (not mine or mine < CFG.MobMinPower) then return false end
    local ratio = CFG.MobPowerRatio or 0.92
    if ratio > 0 then
        if mine and theirs then
            if mine < theirs * ratio then return false end
        else
            if hum.MaxHealth < mh.MaxHealth * (ratio * 0.95) then return false end
        end
    end
    return true
end

local function pickTarget()
    local _, hum, hrp = getChar()
    if not hrp or not hum then return nil, false end
    local now = os.clock()
    local myY = hrp.Position.Y
    local best, bestScore, bestBoss = nil, -math.huge, false
    local flatH = CFG.PreferFlatHeight or 16
    for _, t in ipairs(S.targets) do
        local inst = t.inst
        if inst.Parent and (S.blacklist[inst] or 0) <= now then
            local ih = inst:FindFirstChildOfClass("Humanoid")
            local pos = (ih and ih.Health > 0) and getPosition(inst) or nil
            if pos then
                local engaged = (inst == S.target)
                -- [WALK68:P3] ไม่ไล่เป้าที่อยู่ใน/ใกล้ safe zone (กันหนีแล้วเดินกลับเข้าไปใหม่)
                local inZone = false
                for _, z in ipairs(S.safeZones) do
                    if (z.pos - pos).Magnitude < CFG.SafeZoneRadius + (CFG.SafeZoneExitMargin or 15) then inZone = true; break end
                end
                local dist = (pos - hrp.Position).Magnitude
                local heightDiff = math.abs(pos.Y - myY)
                local allowed
                if t.boss then
                    allowed = S.bossOn and now >= S.bossCooldownUntil
                        and dist <= (engaged and CFG.BossLeashDist or CFG.BossEngageDist)
                        and canFightBoss(inst, engaged)
                else
                    allowed = S.mobOn
                        and dist <= (engaged and CFG.MobRange * 1.6 or CFG.MobRange)
                        and canFightMob(inst, engaged)
                        and heightDiff <= flatH * 1.7
                end
                if allowed and not inZone and not targetBugReason(inst) then
                    local score = -dist + (t.boss and 250 or 0) + (engaged and 80 or 0) - (heightDiff * 2.8)
                    if heightDiff > flatH then score = score - 50 end
                    if score > bestScore then best, bestScore, bestBoss = inst, score, t.boss end
                end
            end
        end
    end
    return best, bestBoss
end

-- ============================= MOVEMENT =============================
local agentPath = PathfindingService:CreatePath({ AgentRadius = 3, AgentHeight = 5, AgentCanJump = true, AgentCanClimb = false })
connect(agentPath.Blocked, function(blockedIndex)
    if S.pathPoints and blockedIndex >= S.pathIndex then S.pathBlocked = true end
end)

local function computePath(from, to)
    S.pathBlocked = false
    local ok = pcall(function() agentPath:ComputeAsync(from, to) end)
    if ok and agentPath.Status == Enum.PathStatus.Success then
        local w = agentPath:GetWaypoints()
        if #w > 1 then S.pathFailCount = 0; return w end
    end
    S.pathFailCount += 1
    return nil
end

local function getSmoothPoint(wps, si, fromPos, look)
    local rem = look; local prev = fromPos
    for i = si, #wps do
        local wp = wps[i].Position; local seg = (wp - prev).Magnitude
        if seg >= rem then return prev:Lerp(wp, rem / math.max(seg, 0.001)) end
        rem -= seg; prev = wp
    end
    return prev
end

local function walkTo(goal, ignore)
    local _, hum, hrp = getChar()
    if not hum or not hrp or hum.Health <= 0 then return false end
    local flat = (goal - hrp.Position) * Vector3.new(1, 0, 1)
    -- v6.6: ขยายเขตเดินตรงจาก 22 เป็น DirectWalkDist (45) ถนัดสายตายาวต่อเนื่อง
    -- ไม่ต้องเข้า pathfinding บ่อยๆ จนเดินเป็นช่วงสั้นๆ สะดุด
    if flat.Magnitude <= (CFG.DirectWalkDist or 45) and clearLine(hrp.Position, goal + Vector3.new(0, 2.5, 0), ignore) then
        S.pathPoints = nil
        S.pathFailCount = 0 -- v6.5: เดินตรงถึงได้ = รีเซ็ตตัวนับ fail กันค้าง
        driveTo(hum, hrp, goal)
        return true
    end
    local now = os.clock()
    local maxAge = S.target and CFG.PathRefresh or CFG.PathRefresh * 4
    local needNew = S.pathBlocked or (not S.pathPoints) or (now - S.pathTime > maxAge)
        or (not S.pathGoal) or (S.pathGoal - goal).Magnitude > (S.target and (CFG.PathGoalDriftEngaged or 22) or 12)
    if needNew then
        local w = computePath(hrp.Position, goal)
        if w then
            S.pathPoints = w; S.pathIndex = 1; S.pathTime = now; S.pathGoal = goal
            S.waypointStarted = now; S.pathBlocked = false
        else
            S.pathPoints = nil
            if flat.Magnitude > 1 and hasGroundAhead(hrp.Position, flat.Unit) then driveTo(hum, hrp, goal) end
            return S.pathFailCount < 3
        end
    end
    if not S.pathPoints then return true end
    while S.pathIndex < #S.pathPoints and (hrp.Position - S.pathPoints[S.pathIndex].Position).Magnitude < 4 do
        S.pathIndex += 1; S.waypointStarted = now
    end
    if now - S.waypointStarted > math.max(2, CFG.PathRefresh * 3) then
        S.pathPoints = nil; S.pathBlocked = true; return true
    end
    for i = S.pathIndex, math.min(S.pathIndex + 2, #S.pathPoints) do
        if S.pathPoints[i].Action == Enum.PathWaypointAction.Jump then
            if now - S.lastJump > 0.8 then hum.Jump = true; S.lastJump = now end
            break
        end
    end
    local look = math.max(CFG.LookAhead, hum.WalkSpeed * 0.3)
    driveTo(hum, hrp, getSmoothPoint(S.pathPoints, S.pathIndex, hrp.Position, look))
    if S.pathIndex >= #S.pathPoints and (hrp.Position - S.pathPoints[#S.pathPoints].Position).Magnitude < 6 then
        S.pathPoints = nil
        S.pathFailCount = 0 -- v6.5: ไปถึง waypoint สุดท้าย = รีเซ็ต fail count
    end
    return true
end

local function isSafeZoneAt(pos, margin)
    for _, z in ipairs(S.safeZones) do
        if (z.pos - pos).Magnitude < CFG.SafeZoneRadius + (margin or 0) then return true end
    end
    return false
end

local function escapeSafeZone(zone, hrp)
    local away = hrp.Position - zone.pos; away = Vector3.new(away.X, 0, away.Z)
    if away.Magnitude < 0.5 then away = Vector3.new(1, 0, 0) end
    walkTo(hrp.Position + away.Unit * (CFG.SafeZoneRadius + 10))
end

-- ============================== ROAM ==============================
local function pickRoamPoint()
    local _, hum, hrp = getChar(); if not hrp then return nil end
    local feetY = hrp.Position.Y - hrp.Size.Y * 0.5 - (hum and hum.HipHeight or 2)
    local now = os.clock()
    -- [WALK68:P3B] มีบัฟ/orb ใกล้ๆ → เดินไปเก็บก่อน (ไม่หนี ไม่อยู่ใน safe zone)
    local bestBuff, bestBD
    for _, b in ipairs(S.buffs or {}) do
        local d = (b.pos - hrp.Position).Magnitude
        if d <= 250 and not isSafeZoneAt(b.pos, 12)
            and (not S.fleeFrom or now >= S.fleeUntil or (b.pos - S.fleeFrom).Magnitude > 60) then
            if not bestBD or d < bestBD then bestBuff, bestBD = b.pos, d end
        end
    end
    if bestBuff then return bestBuff end
    -- v6.5: หมุนทิศแบบ golden angle 28 ทิศ/รอบ + จำทิศล่าสุด (roamLastDir)
    -- กันสุ่มซ้ำทิศเดิมจนเดินวนไม่ยอมไป bug / ไปถึงจุด
    local GOLD = math.pi * (3 - math.sqrt(5)) -- ~2.399 rad : ทิศไม่ซ้ำกันเลยใน 28 ทิศ
    local baseA
    if S.fleeFrom and now < S.fleeUntil then
        local away = hrp.Position - S.fleeFrom
        baseA = math.atan2(away.Z, away.X)
    else
        baseA = S.roamLastDir or math.random() * math.pi * 2
    end
    local bestPos, bestScore
    for pass = 1, 3 do
        local climb = (pass == 1) and CFG.RoamMaxClimb or (CFG.RoamMaxClimb + (pass - 1) * 10)
        local minNormal = (pass == 1) and 0.80 or (pass == 2 and 0.68 or 0.50)
        local dMin = (pass == 1) and CFG.RoamMinDist or math.max(30, CFG.RoamMinDist - 40 * (pass - 1))
        local dMax = (pass == 1) and CFG.RoamMaxDist or (CFG.RoamMaxDist + 60 * (pass - 1))
        for i = 1, 28 do
            local a = baseA + (i - 1) * GOLD + (math.random() - 0.5) * 0.35
            local d = dMin + math.random() * (dMax - dMin)
            local c = hrp.Position + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
            local hit = groundHit(c)
            if hit and hit.Normal.Y >= minNormal
                and math.abs(hit.Position.Y - feetY) <= climb
                and not isSafeZoneAt(c, 12)
                and hasGroundAhead(hit.Position, (hit.Position - hrp.Position).Unit) then
                S.roamLastDir = a + GOLD -- รอบหน้าเริ่มทิศใหม่ต่อจากรอบเก่า ครอบคลุมทั้งแมพ
                return hit.Position
            elseif hit then
                local score = -math.abs(hit.Position.Y - feetY) - (hit.Position - hrp.Position).Magnitude * 0.01
                if not bestScore or score > bestScore then bestScore, bestPos = score, hit.Position end
            end
        end
    end
    return bestPos -- v6.5: fallback จุดที่ดีที่สุดที่หาได้ ไม่คืน nil ให้ยืนเนี่ยม
end

local function doRoam(now, hrp)
    local arrived = S.roamPoint and ((S.roamPoint - hrp.Position) * Vector3.new(1, 0, 1)).Magnitude < CFG.RoamArriveDist
    if (not S.roamPoint) or now > S.roamExpire or arrived then
        S.roamPoint = pickRoamPoint(); S.roamExpire = now + CFG.RoamPointLife; S.pathPoints = nil
    end
    if not S.roamPoint then return false end
    if not walkTo(S.roamPoint) then
        -- [WALK68:P3] path ล้มเหลว: เดิน direct ต่อจนหมดอายุจุด กันเปลี่ยนทิศรัวๆ
        local hum = joyRig()
        if hum and (S.roamPoint - hrp.Position).Magnitude > CFG.RoamArriveDist * 2 then
            driveTo(hum, hrp, S.roamPoint)
            return true
        end
        S.roamPoint = nil
        return false
    end
    return true
end

-- ============================== COMBAT ==============================
local behindSide = weak()

local function behindPoint(inst, radius)
    local root = inst:FindFirstChild("HumanoidRootPart") or inst:FindFirstChildWhichIsA("BasePart")
    if not root then return nil end
    local look = root.CFrame.LookVector; look = Vector3.new(look.X, 0, look.Z)
    if look.Magnitude < 0.01 then look = Vector3.new(0, 0, 1) end
    look = look.Unit
    local dist = radius + CFG.BehindOffset
    local right = Vector3.new(-look.Z, 0, look.X)
    local side = behindSide[inst]
    if side == nil then
        side = (math.random() < 0.5) and -1 or 1
        behindSide[inst] = side
    end
    local sway = side * math.sin(os.clock() * 0.3) * radius * 0.3
    local p = root.Position - look * dist + right * sway
    local hit = groundHit(p, { inst })
    if hit then return hit.Position + Vector3.new(0, 0.5, 0) end
    local back = -look
    for _, ang in ipairs({ 40, -40, 80, -80 }) do
        local r = math.rad(ang)
        local rot = Vector3.new(back.X * math.cos(r) - back.Z * math.sin(r), 0, back.X * math.sin(r) + back.Z * math.cos(r))
        local q = root.Position + rot * dist
        local h = groundHit(q, { inst })
        if h then return h.Position + Vector3.new(0, 0.5, 0) end
    end
    return nil
end

local function engage(hrp)
    local inst = S.target
    local tPos = getPosition(inst)
    if not tPos then S.target = nil; return false end
    local radius = S.targetRadius
    local dist = (tPos - hrp.Position).Magnitude
    local goal
    -- [WALK68:P3] hysteresis เข้า/ออกโหมดยืนหลังเป้า (เดิมสลับโหมดทุก tick จนเดินวนไปมา)
    if dist > (S.behindMode and radius + (CFG.BehindHystOut or 14) or radius + (CFG.BehindHystIn or 6)) then
        S.behindMode = false
        -- v6.6: ไกลจากเป้า = เดินเข้าหาตัวมอนแบบยาวๆ ต่อเนื่อง (ไม่หักเป้าที่ behindPoint
        -- ทุก tick ซึ่งทำให้ขยับเข้าหาทีละนิดแล้วเดินไม่ถึง)
        goal = tPos
    else
        -- ใกล้แล้วค่อยเข้าตำแหน่งด้านหลังเพื่อตี
        S.behindMode = true
        goal = behindPoint(inst, radius)
        if not goal then
            S.blacklist[inst] = os.clock() + CFG.BlacklistTime; S.target = nil; return false
        end
    end
    -- [WALK68:P3] อยู่ในระยะตีแล้ว: หยุดเดิน ไม่ไล่จัดตำแหน่งต่อ (กันวนตัวรอบเป้า)
    if dist <= radius + (CFG.AttackRange or 6) then
        if JOY.channel == "MOVE" then JOY.dir = Vector3.zero end
        return false
    end
    if not walkTo(goal, inst) then
        S.blacklist[inst] = os.clock() + CFG.BlacklistTime; S.target = nil; S.pathPoints = nil; return false
    end
    return dist > radius + CFG.AttackRange
end

-- ============================ STUCK + POWER STALL ============================
local function requestGameReset(now)
    if now - S.lastReset < CFG.ResetCooldown then return end
    S.lastReset = now
    S.resetCount += 1
    S.stuckSince = nil; S.stuckLevel = 0; S.stuckRefPos = nil
    S.powerStallLevel = 0
    S.lastPower = nil
    S.powerGraceUntil = now + (CFG.PowerStallGrace or 12)
    S.target = nil; S.pathPoints = nil; S.roamPoint = nil
    JOY_RELEASE()
    if not fire("Respawn") then fire("Reset") end
end

local function detour(hrp, now)
    -- [WALK68:P3] cooldown + เลือกด้านข้าง (ตั้งฉากทิศเดิม) แทนสุ่ม 360 องศา
    if now - (S.lastDetour or 0) < (CFG.DetourCooldown or 6) then return end
    S.lastDetour = now
    for _ = 1, 8 do
        local a
        if S.roamLastDir then
            a = S.roamLastDir + (math.random() < 0.5 and 1 or -1) * math.pi * 0.5 + (math.random() - 0.5) * 0.6
        else
            a = math.random() * math.pi * 2
        end
        local c = hrp.Position + Vector3.new(math.cos(a) * 30, 0, math.sin(a) * 30)
        local hit = groundHit(c)
        if hit and hit.Normal.Y > 0.75 then
            S.roamPoint = hit.Position
            S.roamExpire = now + 5
            return
        end
    end
    S.roamPoint = nil
end

local function checkPowerStall(now, hum, hrp)
    if not S.fullAuto or S.inSafeZone then return end
    if now < (S.powerGraceUntil or 0) then return end
    if hum.Health <= 0 then return end
    local curPower = myPower()
    if not curPower then return end
    if S.lastPower == nil or curPower > (S.lastPower + 0.01) then
        S.lastPower = curPower
        S.lastPowerTime = now
        S.powerStallLevel = 0
        return
    end
    local stalled = now - (S.lastPowerTime or now)
    local softT = CFG.PowerStallSoft or 5
    local medT  = CFG.PowerStallMed or 8
    local hardT = CFG.PowerStallHard or 10
    if stalled >= hardT then
        if S.powerStallLevel < 3 then
            S.powerStallLevel = 3
            requestGameReset(now)
        end
    elseif stalled >= medT then
        if S.powerStallLevel < 2 then
            S.powerStallLevel = 2
            if S.target then
                S.blacklist[S.target] = now + CFG.BlacklistTime
                S.target = nil
            end
            S.pathPoints = nil
            detour(hrp, now)
        end
    elseif stalled >= softT then
        if S.powerStallLevel < 1 then
            S.powerStallLevel = 1
            hum.Jump = true
            S.pathPoints = nil
            S.roamPoint = nil
        end
    end
end

local function checkStuck(now, hum, hrp, moving)
    -- [WALK68:P3] กำลังยืนตีในระยะชิด = ไม่นับว่าติด (กัน detour วนไปๆ มาๆ ตอนต่อสู้)
    local tPos = S.target and getPosition(S.target) or nil
    local fighting = tPos ~= nil
        and (tPos - hrp.Position).Magnitude <= (S.targetRadius or 3) + (CFG.AttackRange or 6) + 4
    if fighting or not moving or hum.WalkSpeed < 1 then
        S.stuckRefPos = nil; S.stuckLevel = 0; S.stuckSince = nil
    else
        if not S.stuckRefPos then
            S.stuckRefPos = hrp.Position
            S.stuckRefTime = now
        elseif (hrp.Position - S.stuckRefPos).Magnitude >= CFG.ProgressMinGain then
            S.stuckRefPos = hrp.Position
            S.stuckRefTime = now
            S.stuckLevel = 0
            S.stuckSince = nil
        elseif now - S.stuckRefTime >= CFG.ProgressWindow then
            S.stuckLevel += 1
            S.stuckRefPos = hrp.Position
            S.stuckRefTime = now
            S.stuckSince = S.stuckSince or now
            S.pathPoints = nil
            S.pathGoal = nil
            if S.stuckLevel == 1 then
                hum.Jump = true
            else
                if S.target then
                    S.blacklist[S.target] = now + CFG.BlacklistTime
                    S.target = nil
                end
                detour(hrp, now)
            end
            if now - S.stuckSince >= CFG.HardStuckTime then
                requestGameReset(now)
            end
            
            -- v6.4 Watchdog: Recalibrate joystick if stuck while moving and last calib was >20s ago
            if S.stuckLevel == 2 and (os.clock() - (S.lastCalib or 0)) > math.max(45, CFG.RecalibBackoffBase or 30) then
                task.spawn(calibrateJoy)
            end
        end
    end
    checkPowerStall(now, hum, hrp)
end

-- ============================== THINK LOOP ==============================
local function think()
    local _, hum, hrp = getChar()
    if not hum or not hrp or hum.Health <= 0 then return end
    if JOY.calibrating then
        if os.clock() - (JOY.calibStart or 0) > CFG.JoyCalibTimeout then
            JOY.gen += 1
            JOY.calibrating = false
            JOY.dir = Vector3.zero
            JOY.channel, JOY.reason = "NONE", "calibration timeout"
        else
            return
        end
    end
    local now = os.clock()
    -- v6.5: ถ้า JOY.channel ยังค้าง "NONE" เกิน 6 วิ ให้ calibrate ใหม่ทันที
    -- (เดิม channel NONE จะโยนงานให้ MoveTo หรือ Move(zero) ทั้งคู่ไม่เข้าจอยสวิทช์ แล้วค้างเงียบ)
    -- [WALK68:P3] recalib backoff: กัน calibrate รัวๆ จนตัวละครสะดุ้งเดินทแยงเป็นจังหวะ
    local recalibWait = 6
    if JOY.channel == "BLOCKED" then
        recalibWait = math.min((CFG.RecalibBackoffBase or 30) * (2 ^ (S.recalibFails or 0)), 480)
    end
    if (JOY.channel == "NONE" or JOY.channel == "BLOCKED")
        and now - (S.lastCalib or 0) > recalibWait then
        task.spawn(calibrateJoy)
        return
    end
    if now - S.lastScan >= CFG.ScanInterval then scanTargets() end
    local zone, zd
    for _, z in ipairs(S.safeZones) do
        local d = (z.pos - hrp.Position).Magnitude
        local zmargin = S.inSafeZone and (CFG.SafeZoneExitMargin or 15) or 0
        if d < CFG.SafeZoneRadius + zmargin and (not zd or d < zd) then zone, zd = z, d end
    end
    S.inSafeZone = zone ~= nil
    local moving = false
    if zone then
        S.target = nil; S.state = "SAFE"
        escapeSafeZone(zone, hrp); moving = true
    else
        if S.target and S.targetIsBoss and hum.Health < hum.MaxHealth * CFG.BossRetreatHealthPct then
            S.bossCooldownUntil = now + CFG.BossRetreatCooldown
            S.blacklist[S.target] = now + CFG.BossRetreatCooldown
            S.fleeFrom, S.fleeUntil = getPosition(S.target), now + 8
            S.target = nil; S.pathPoints = nil; S.roamPoint = nil
            JOY_RELEASE()
        end
        if S.target and not targetAlive(S.target) then S.target = nil; S.pathPoints = nil end
        if now >= S.retargetAt then
            local cand, isBoss = pickTarget()
            if cand ~= S.target then S.pathPoints = nil; S.pathGoal = nil; S.behindMode = false end
            S.target, S.targetIsBoss = cand, isBoss
            if cand then S.targetRadius = (getRadiusHeight(cand)) end
            S.retargetAt = now + 1.0
        end
        if S.target then
            S.state = S.targetIsBoss and "BOSS" or "MOB"
            moving = engage(hrp)
        elseif S.roamOn then
            S.state = "ROAM"
            moving = doRoam(now, hrp)
        else
            S.state = "IDLE"
            JOY_RELEASE()
        end
    end
    checkStuck(now, hum, hrp, moving)
end

-- ============================ REMOTE LOOPS ============================
task.spawn(function()
    while S.running do
        if S.biteOn then
            local _, hum = getChar()
            if hum and hum.Health > 0 then fire("Bite") end
        end
        task.wait(CFG.BiteInterval)
    end
end)

task.spawn(function()
    while S.running do
        local _, hum, hrp = getChar()
        if hum and hrp and hum.Health > 0 then
            local now = os.clock()
            local tgt = S.target
            if tgt and targetAlive(tgt) then
                local tPos = getPosition(tgt)
                if tPos then
                    local d = tPos - hrp.Position
                    if S.abilityOn and now - (S.lastFire.Ability or 0) >= CFG.AbilityInterval
                        and d.Magnitude <= CFG.SkillRange + S.targetRadius then
                        S.lastFire.Ability = now; fire("Ability")
                    end
                    -- v6.5: เพิ่มลูปยิง Skill ที่หายไป (ปุ่ม SKILL เดิมกดแล้วไม่มีอะไรทำงาน)
                    if S.skillOn and now - (S.lastFire.Skill or 0) >= CFG.SkillInterval
                        and d.Magnitude <= CFG.SkillRange + S.targetRadius then
                        S.lastFire.Skill = now; fire("Skill")
                    end
                end
            end
            -- v6.6: Curse → Chain Lightning (มีเป้าหมาย) ยิงทุก 2 วิ
            -- ลองชื่อรีโมตที่พบบ่อยก่อน แล้วส่งตัวมอนเป้าหมายไปกับ shot
            if S.chainOn and now - (S.lastFire.Chain or 0) >= CFG.ChainInterval then
                S.lastFire.Chain = now
                local ctgt = S.target
                if ctgt and targetAlive(ctgt) then
                    if not (fire("ChainLightning", ctgt)
                        or fire("Chain_Lightning", ctgt)
                        or fire("ChainLightning2", ctgt)
                        or fire("Chain", ctgt)) then
                        fire("Curse", ctgt) -- สำรอง: ถ้าเกมยังใช้ชื่อรีโมตเดิม
                    end
                else
                    fire("ChainLightning")
                end
            end
            if S.fullAuto and now - (S.lastFire.Evolve or 0) >= CFG.EvolveInterval then
                S.lastFire.Evolve = now; fire("Evolve")
            end
        end
        task.wait(0.25)
    end
end)

local function tryRebirth()
    local r = getRemote("Rebirth")
    if not r then S.failReb += 1; return false end
    local now = os.clock()
    if now - (S.lastFire.Rebirth or 0) < CFG.RebirthInterval then return false end
    S.lastFire.Rebirth = now
    local ok, res
    if r:IsA("RemoteFunction") then
        ok, res = pcall(function() return r:InvokeServer() end)
    else
        ok = pcall(function() r:FireServer() end); res = ok and "sent" or nil
    end
    if not ok or res == nil or res == false then S.failReb += 1; return false end
    S.okReb += 1; return true
end

-- ================================= GUI =================================
local gui = Instance.new("ScreenGui")
gui.Name = "NEWTJ_FullAuto"; gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 9998; gui.Parent = parent

local panel = Instance.new("Frame")
panel.Size = UDim2.fromOffset(320, 352); panel.Position = UDim2.new(0.5, -160, 0.5, -176)
panel.BackgroundColor3 = Color3.fromRGB(22, 42, 24); panel.BorderSizePixel = 0; panel.Active = true; panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)
local stroke = Instance.new("UIStroke", panel); stroke.Color = Color3.fromRGB(90, 255, 35); stroke.Thickness = 2

local function lbl(text, pos, size, fs)
    local o = Instance.new("TextLabel"); o.BackgroundTransparency = 1; o.Position, o.Size = pos, size
    o.Font = Enum.Font.GothamBold; o.Text = text; o.TextSize = fs or 12; o.TextXAlignment = Enum.TextXAlignment.Left
    o.TextColor3 = Color3.new(1, 1, 1); o.TextStrokeTransparency = 0.5; o.Parent = panel; return o
end

local function btn(text, pos, size, color, cb, fs)
    local b = Instance.new("TextButton"); b.AutoButtonColor = false
    b.Position, b.Size = pos, size; b.BackgroundColor3 = color
    b.BorderSizePixel = 0; b.Font = Enum.Font.GothamBold; b.Text = text; b.TextSize = fs or 14
    b.TextColor3 = Color3.new(1, 1, 1); b.TextStrokeTransparency = 0.5; b.Parent = panel
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 7); connect(b.Activated, cb); return b
end

local C_ON, C_OFF, C_MASTER = Color3.fromRGB(25, 170, 45), Color3.fromRGB(60, 60, 60), Color3.fromRGB(120, 60, 180)

local toggleDefs = {
    { "biteOn", "BITE", C_ON }, { "skillOn", "SKILL", Color3.fromRGB(160, 60, 220) }, { "abilityOn", "ABIL", Color3.fromRGB(180, 60, 180) },
    { "mobOn", "MOB", Color3.fromRGB(200, 130, 20) }, { "bossOn", "BOSS", Color3.fromRGB(200, 50, 50) }, { "rebirthOn", "REBIRTH", Color3.fromRGB(60, 130, 200) },
    { "roamOn", "ROAM", C_ON }, { "chainOn", "CHAIN", Color3.fromRGB(90, 40, 200) },
}

local masterBtn, lockBtn
local toggleBtns = {}
local refreshUi

lbl("HUNT MODE v6.7 · RUN", UDim2.fromOffset(12, 6), UDim2.fromOffset(170, 26), 15)
lockBtn = btn("UNLOCK", UDim2.fromOffset(186, 6), UDim2.fromOffset(62, 26), Color3.fromRGB(90, 90, 90), function()
    S.locked = not S.locked; lockBtn.Text = S.locked and "LOCKED" or "UNLOCK"
    lockBtn.BackgroundColor3 = S.locked and Color3.fromRGB(60, 130, 60) or Color3.fromRGB(90, 90, 90)
end, 9)

btn("X", UDim2.fromOffset(282, 6), UDim2.fromOffset(28, 26), Color3.fromRGB(210, 45, 25), function()
    stop(); pcall(function() gui:Destroy() end)
end)

local function setFullAuto(enabled)
    S.fullAuto = enabled
    S.biteOn, S.skillOn, S.abilityOn, S.rebirthOn, S.roamOn = enabled, enabled, enabled, enabled, enabled
    S.mobOn = enabled and CFG.MobEnabled; S.bossOn = enabled and CFG.BossEnabled
    S.target = nil; S.pathPoints = nil; S.roamPoint = nil; S.lastScan = 0; S.retargetAt = 0
    S.stuckRefPos = nil; S.stuckLevel = 0; S.stuckSince = nil
    S.lastPower = nil; S.powerStallLevel = 0
    S.powerGraceUntil = os.clock() + (CFG.PowerStallGrace or 12)
    if not enabled then
        S.state = "IDLE"
        JOY_RELEASE()
    end
    refreshUi()
end

masterBtn = btn("FULL AUTO: OFF", UDim2.fromOffset(12, 40), UDim2.fromOffset(296, 40), C_MASTER, function()
    setFullAuto(not S.fullAuto)
end, 16)

for i, d in ipairs(toggleDefs) do
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    toggleBtns[d[1]] = btn(d[2], UDim2.fromOffset(12 + col * 100, 88 + row * 34), UDim2.fromOffset(96, 28), C_OFF, function()
        S[d[1]] = not S[d[1]]
        if d[1] == "roamOn" then S.roamPoint = nil end
        S.retargetAt = 0
        refreshUi()
    end, 11)
end

refreshUi = function()
    masterBtn.Text = S.fullAuto and "FULL AUTO: ON" or "FULL AUTO: OFF"
    masterBtn.BackgroundColor3 = S.fullAuto and C_ON or C_MASTER
    for _, d in ipairs(toggleDefs) do
        local b = toggleBtns[d[1]]
        b.Text = d[2] .. ": " .. (S[d[1]] and "ON" or "OFF")
        b.BackgroundColor3 = S[d[1]] and d[3] or C_OFF
    end
end

local L = {}
L.status = lbl("READY", UDim2.fromOffset(12, 194), UDim2.fromOffset(298, 16), 10)
L.target = lbl("Target: none", UDim2.fromOffset(12, 212), UDim2.fromOffset(298, 16), 10)
L.info = lbl("Targets: 0 | Safe: 0 | Skipped(bug): 0", UDim2.fromOffset(12, 230), UDim2.fromOffset(298, 16), 10)
L.boss = lbl("Boss: standby", UDim2.fromOffset(12, 248), UDim2.fromOffset(298, 16), 10)
L.skill = lbl("Chain: OFF", UDim2.fromOffset(12, 266), UDim2.fromOffset(298, 16), 10)
L.stuck = lbl("Stuck: 0 | Resets: 0", UDim2.fromOffset(12, 284), UDim2.fromOffset(298, 16), 10)
L.rb = lbl("Rebirth: 0 OK / 0 fail", UDim2.fromOffset(12, 302), UDim2.fromOffset(298, 16), 10)
L.joy = lbl("Joy: NONE", UDim2.fromOffset(12, 320), UDim2.fromOffset(298, 16), 10)

local titlebar = Instance.new("Frame"); titlebar.Size = UDim2.fromOffset(176, 32); titlebar.BackgroundTransparency = 1; titlebar.Active = true; titlebar.Parent = panel
local dragging, dragInput, dragStart, startPos
connect(titlebar.InputBegan, function(i)
    if S.locked then return end
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        dragging, dragStart, startPos, dragInput = true, i.Position, panel.Position, i
    end
end)
connect(titlebar.InputChanged, function(i)
    if i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch then dragInput = i end
end)
connect(UserInputService.InputChanged, function(i)
    if dragging and not S.locked and i == dragInput then
        local d = i.Position - dragStart
        panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end
end)
connect(UserInputService.InputEnded, function(i) if i == dragInput then dragging = false end end)
connect(gui.Destroying, stop)

-- ============================== STATUS / REBIRTH LOOP ==============================
local function updateStatus()
    local now = os.clock()
    local names = { ROAM = "ROAMING (วิ่งต่อเนื่อง)", MOB = "FIGHT MOB", BOSS = "FIGHT BOSS (อ้อมหลัง)", SAFE = "SAFE ZONE - ออกจากโซน", IDLE = "IDLE" }
    L.status.Text = (S.fullAuto and "FULL AUTO | " or "MANUAL | ") .. (names[S.state] or S.state)
    L.status.TextColor3 = S.inSafeZone and Color3.fromRGB(255, 90, 90) or Color3.new(1, 1, 1)
    if S.target and S.target.Parent then
        local tPos = getPosition(S.target); local _, _, hrp = getChar()
        if tPos and hrp then
            L.target.Text = ("Target: %s%s | %.0f"):format(S.target.Name, S.targetIsBoss and " (BOSS)" or "", (tPos - hrp.Position).Magnitude)
        end
    else
        L.target.Text = S.roamOn and "Target: none (roaming)" or "Target: none"
    end
    L.info.Text = ("Targets: %d | Safe: %d | Skipped(bug): %d"):format(#S.targets, #S.safeZones, S.bugCount)
    if not S.bossOn then L.boss.Text = "Boss: OFF"
    elseif now < S.bossCooldownUntil then L.boss.Text = ("Boss: cooldown %.0fs"):format(S.bossCooldownUntil - now)
    else L.boss.Text = "Boss: standby (พลังพอ + อยู่ใกล้ถึงเข้าตี)" end
    local crem = math.max(0, CFG.ChainInterval - (now - (S.lastFire.Chain or 0)))
    L.skill.Text = ("Chain: %s"):format(S.chainOn and (crem <= 0 and "ready" or ("%.1fs"):format(crem)) or "OFF")
    local stallTxt = S.powerStallLevel > 0 and (" | PStall: " .. S.powerStallLevel) or ""
    L.stuck.Text = ("Stuck lv: %d | Resets: %d%s"):format(S.stuckLevel, S.resetCount, stallTxt)
    L.rb.Text = ("Rebirth: %d OK / %d fail | Rejoin: %d"):format(S.okReb, S.failReb, S.rejoinCount or 0)
    L.joy.Text = ("Joy: %s%s%s"):format(
        JOY.channel == "MOVE" and "MOVE (HOLD)" or JOY.channel,
        JOY.calibrating and " (calibrating...)" or "",
        JOY.reason and (" [" .. JOY.reason .. "]") or "")
    L.joy.TextColor3 = JOY.channel == "MOVE" and Color3.fromRGB(120, 255, 120) or (JOY.channel == "BLOCKED" and Color3.fromRGB(255, 90, 90) or Color3.new(1, 1, 1))
end

local function rebirthScan()
    local pg = player:FindFirstChild("PlayerGui"); if not pg then return end
    for _, d in ipairs(pg:GetDescendants()) do
        if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Visible and d.TextTransparency < 0.95 and not d:IsDescendantOf(gui) then
            if matchKeyword(string.lower(d.Text), CFG.RebirthKeywords) then tryRebirth(); return end
        end
    end
end

local errCount = 0
task.spawn(function()
    while S.running and gui.Parent do
        if S.fullAuto then
            local ok, err = pcall(think)
            if not ok and errCount < 5 then warn("[NEWTJ] think: " .. tostring(err)); errCount += 1 end
        end
        task.wait(CFG.ThinkInterval)
    end
end)

local lastRb = 0
task.spawn(function()
    while S.running and gui.Parent do
        local now = os.clock()
        if S.rebirthOn and now - lastRb >= CFG.RebirthScan then lastRb = now; pcall(rebirthScan) end
        pcall(updateStatus)
        task.wait(CFG.UiInterval)
    end
end)

-- ============================== AUTO-REJOIN ==============================
local function tryRejoin(reason)
    if not CFG.AutoRejoin then return end
    S.rejoinCount = (S.rejoinCount or 0) + 1
    warn(("[NEWTJ] Rejoining (reason: %s) count=%d"):format(tostring(reason), S.rejoinCount))
    task.spawn(function()
        task.wait(1.5)
        local ok, err = pcall(function() TeleportService:Teleport(PLACE_ID, player) end)
        if not ok then
            warn("[NEWTJ] Teleport failed: " .. tostring(err))
            pcall(function() TeleportService:Teleport(PLACE_ID) end)
        end
    end)
end

pcall(function()
    local GuiService = game:GetService("GuiService")
    connect(GuiService.ErrorMessageChanged, function()
        local msg = tostring(GuiService:GetErrorMessage() or "")
        if msg ~= "" then tryRejoin("ErrorMessage: " .. msg:sub(1, 60)) end
    end)
end)

task.spawn(function()
    local lastOk = os.clock()
    while S.running do
        local ok = pcall(function() return player.Parent ~= nil and game.JobId ~= "" end)
        if ok then
            lastOk = os.clock()
        elseif os.clock() - lastOk > 8 then
            tryRejoin("connection lost")
            lastOk = os.clock() + 15
        end
        task.wait(3)
    end
end)

connect(player.CharacterRemoving, function()
    -- [WALK68:P3B] เลื่อน 25 → 60 วิ และถ้าเพิ่งขอ Respawn ไป ให้รอก่อนตัดสิน rejoin
    task.delay(60, function()
        if S.running and not player.Character and CFG.AutoRejoin
            and os.clock() - (S.lastRespawnReq or 0) > 45 then
            tryRejoin("character missing too long")
        end
    end)
end)

refreshUi()

task.spawn(function()
    if not player.Character then
        local ok = pcall(function() player.CharacterAdded:Wait() end)
        if not ok then return end
    end
    task.wait(1.2)
    calibrateJoy()
    local c1, h1 = getChar()
    if h1 then
        connect(h1.Died, function() requestRespawn("died") end)
    end
end)

-- [WALK68:P3B] telemetry: รายชื่อรีโมตใน AntRemotes ทั้งหมด (ดู log หารีโมตคำสั่งที่ใช้ประโยชน์ได้)
task.spawn(function()
    local folder = ReplicatedStorage:FindFirstChild("AntRemotes")
    if not folder then return end
    local names = {}
    for _, r in ipairs(folder:GetChildren()) do
        names[#names + 1] = r.Name .. "(" .. r.ClassName .. ")"
    end
    print("[NEWTJ] AntRemotes: " .. table.concat(names, ", "))
end)

if CFG.AutoStart then setFullAuto(true) end
print("[NEWTJ HUNT MODE v6.7] Loaded! (Joy HOLD-walk + Chain Lightning 2s + continuous chase | PowerStall | Auto-Rejoin)")
