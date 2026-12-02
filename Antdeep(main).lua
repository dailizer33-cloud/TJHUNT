--[[
NEWTJ HUNT MODE v5.7 | [🐜] Ant Evolution (Optimized)
================================================================================
Changelog v5.6 -> v5.7
  - Noclip: event-driven (CharacterAdded + DescendantAdded) แทน Heartbeat scan
  - Rebirth GUI: DescendantAdded + one-time initial scan (ไม่วน GetDescendants)
  - huntTick แยกเป็น updateScan/updateMovementDecision/updateCombat
  - ลบ dead config: SkyWarpDuration, bossOnly
  - CFG.Remotes = centralized remote paths
  - canFire() helper = strict rate-limit
  - findNearestTarget กรอง safe zone + escapeSafeZone ตรงทิศเดียว
]]
local CFG = {
    MoveSpeed = 60, AttackRange = 4, ScanRadius = 600, TeleportMode = false,
    PathRefresh = 1.0, LookAhead = 10,
    NoclipDefault = true, NoclipKeepRootCollide = true,
    SafeZoneRadius = 85, EdgeCheckDist = 10,
    RoamMinDist = 180, RoamMaxDist = 250, RoamArriveDist = 15, RoamPointLife = 25,
    StuckClearTime = 2.5, RespawnTime = 4.0, RespawnCooldown = 6.0,
    IdleRespawnTime = 8.0,
    BiteInterval = 0.52, MoveInterval = 5.0, EvolveInterval = 8.0, RebirthInterval = 3.0,
    CollectInterval = 0.5, AbilityInterval = 2.0, FlyInterval = 3.0, AimLockInterval = 2.0,
    ChainLightInterval = 2.0,
    SkillRange = 60, BehindOffset = 3,
    MaxSlopeAngle = 18,
    JumpObstacleHeight = 4.5,

    -- Centralized remote paths (v5.7)
    Remotes = {
        Bite     = { "ReplicatedStorage", "AntRemotes", "Bite" },
        Move     = { "ReplicatedStorage", "AntRemotes", "Move" },
        Evolve   = { "ReplicatedStorage", "AntRemotes", "Evolve" },
        Collect  = { "ReplicatedStorage", "AntRemotes", "Collect" },
        Respawn  = { "ReplicatedStorage", "AntRemotes", "Respawn" },
        Reset    = { "ReplicatedStorage", "AntRemotes", "Reset" },
        Rebirth  = { "ReplicatedStorage", "AntRemotes", "Rebirth" },
        Fly      = { "ReplicatedStorage", "AntRemotes", "Fly" },
        AimLock  = { "ReplicatedStorage", "AntRemotes", "AimLock" },
        -- ลำดับ fallback ของ Ability/Skill
        Abilities = {
            { "ReplicatedStorage", "AntRemotes", "Ability" },
            { "ReplicatedStorage", "AntRemotes", "Skill" },
            { "ReplicatedStorage", "AntRemotes", "Lightning" },
            { "ReplicatedStorage", "AntRemotes", "Zap" },
            { "ReplicatedStorage", "AntRemotes", "Static" },
        },
    },

    HuntKeywords = {
        "aphid", "ladybug", "worm", "beetle", "spider", "wasp", "bee",
        "caterpillar", "scorpion", "mosquito", "termite", "locust", "cicada",
        "cricket", "grasshopper", "dragonfly", "tarantula", "leech", "firefly",
        "stinkbug", "centipede", "millipede", "roach", "cockroach",
        "gold", "TREASURE_HUNT", "ACORN", "stampede", "nest"
    },
    BossKeywords = {
        "HORNET", "TITAN", "GOLDEN_MANTIS", "ORCHID_MANTIS", "MEGA", "STANKING",
        "GIANT", "KING", "QUEEN", "ELDER", "ALPHA", "COLOSSAL", "OVERLORD",
        "ANCIENT", "APEX", "ANTEATER", "VOID", "MANTIS"
    },
    SafeKeywords = {
        "safe", "spawn", "shield", "lobby", "base", "shop", "npc", "villager",
        "merchant", "quest", "home", "trainer", "guide", "citizen"
    },
    BuffKeywords = {
        "magnet", "boost", "powerup", "power_up", "power-up", "gem", "chest",
        "crate", "pickup", "token", "energy", "rage", "speed", "damage",
        "attack", "defense", "shield", "health", "heal", "luck", "critical",
        "haste", "exp", "xp", "honey", "nectar", "fruit", "drop",
        "frenzy", "jaws"
    },
    RebirthKeywords = { "REBIRTH" },
    ScanDelay = 0.5, TargetScanInterval = 1.0, DebugScan = false,
}

local function clampNumber(value, minimum, maximum, fallback)
    value = tonumber(value); if not value then return fallback end
    return math.clamp(value, minimum, maximum)
end
local function normalizeKeywords(list)
    local out, seen = {}, {}
    for _, value in ipairs(list or {}) do
        local keyword = string.lower(tostring(value))
        if keyword ~= "" and not seen[keyword] then
            seen[keyword] = true; table.insert(out, keyword)
        end
    end
    return out
end
local function validateConfig(cfg)
    cfg.MoveSpeed          = clampNumber(cfg.MoveSpeed, 60, 80, 70)
    cfg.AttackRange        = clampNumber(cfg.AttackRange, 1, 20, 4)
    cfg.ScanRadius         = clampNumber(cfg.ScanRadius, 50, 3000, 600)
    cfg.PathRefresh        = clampNumber(cfg.PathRefresh, 0.2, 10, 1)
    cfg.LookAhead          = clampNumber(cfg.LookAhead, 2, 50, 10)
    cfg.TargetScanInterval = clampNumber(cfg.TargetScanInterval, 0.1, 10, 1)
    cfg.ScanDelay          = clampNumber(cfg.ScanDelay, 0.1, 10, 0.5)
    cfg.StuckClearTime     = clampNumber(cfg.StuckClearTime, 0.5, 20, 2.5)
    cfg.RespawnTime        = math.max(clampNumber(cfg.RespawnTime, 1, 60, 4), cfg.StuckClearTime + 0.1)
    cfg.RespawnCooldown    = clampNumber(cfg.RespawnCooldown, 1, 120, 6)
    cfg.HuntKeywords    = normalizeKeywords(cfg.HuntKeywords)
    cfg.BossKeywords    = normalizeKeywords(cfg.BossKeywords)
    cfg.SafeKeywords    = normalizeKeywords(cfg.SafeKeywords)
    cfg.BuffKeywords    = normalizeKeywords(cfg.BuffKeywords)
    cfg.RebirthKeywords = normalizeKeywords(cfg.RebirthKeywords)
    return cfg
end

CFG = validateConfig(CFG)
local ENV = (getgenv and getgenv()) or _G
if type(ENV.NEWTJ_FARM_STOP) == "function" then pcall(ENV.NEWTJ_FARM_STOP) end

local Players            = game:GetService("Players")
local UserInputService   = game:GetService("UserInputService")
local RunService         = game:GetService("RunService")
local PathfindingService = game:GetService("PathfindingService")
local player             = Players.LocalPlayer

local parent
pcall(function() if type(gethui) == "function" then parent = gethui() end end)
parent = parent or (player and player:FindFirstChild("PlayerGui")) or game:GetService("CoreGui")
local old = parent:FindFirstChild("NEWTJ_FullAuto")
if old then pcall(function() old:Destroy() end) end

local S = {
    running = true, fullAuto = false, huntOn = false, biteOn = true, skillOn = true, autoRb = false,
    locked = false, teleport = CFG.TeleportMode, noclip = CFG.NoclipDefault, roamOn = true,
    autoCollect = false, autoAbility = false, autoFly = false, autoAimLock = false,
    lastFire = {}, lastPos = Vector3.zero, stuckTime = 0, lastJump = 0, noActTime = 0,
    recovering = false, recoverStart = 0,
    respawnCount = 0, lastRespawn = 0, okReb = 0, failReb = 0, remotes = {},
    targets = {}, safeZones = {}, lastScan = 0, target = nil, inSafeZone = false,
    pathPoints = nil, pathIndex = 1, pathTime = 0, pathGoal = nil,
    roamPoint = nil, roamExpire = 0, moveDir = nil,
    targetLockUntil = 0, targetFailUntil = {}, pathFailCount = 0,
    pathBlocked = false, pathGeneration = 0, waypointStarted = 0,
}

-- =========================================================
-- NOCLIP (v5.7: event-driven, ไม่ scan ทุก Heartbeat)
-- =========================================================
local noclipParts = {}
local function applyNoclipPart(d)
    if not S.noclip then return end
    if d:IsA("BasePart") and not (CFG.NoclipKeepRootCollide and d.Name == "HumanoidRootPart") then
        if noclipParts[d] == nil then noclipParts[d] = d.CanCollide end
        if d.CanCollide then d.CanCollide = false end
    end
end
local function applyNoclip() -- initial + toggled ON
    local char = player.Character; if not char then return end
    for _, d in ipairs(char:GetDescendants()) do applyNoclipPart(d) end
end
local function restoreNoclip()
    for part, orig in pairs(noclipParts) do
        if part and part.Parent then pcall(function() part.CanCollide = orig end) end
    end
    noclipParts = {}
end

local conns = {}
local function connect(sig, cb) local c = sig:Connect(cb); table.insert(conns, c); return c end

-- =========================================================
-- WORLD INDEX (event-driven incremental)
-- =========================================================
local WorldIndex = { enemies = {}, safeZones = {}, collectibles = {} }
local matchKeyword
local function indexRemove(inst)
    WorldIndex.enemies[inst] = nil
    WorldIndex.safeZones[inst] = nil
    WorldIndex.collectibles[inst] = nil
end
local function indexCandidate(inst)
    if not inst or not inst.Parent then return end
    local char = player.Character
    if char and inst:IsDescendantOf(char) then return end
    if inst:IsA("Model") then
        if Players:GetPlayerFromCharacter(inst) then return end
        local name = string.lower(inst.Name)
        local hum = inst:FindFirstChildOfClass("Humanoid")
        if matchKeyword and matchKeyword(name, CFG.SafeKeywords)  then WorldIndex.safeZones[inst]   = true end
        local isHunt = matchKeyword and matchKeyword(name, CFG.HuntKeywords)
        local isBoss = matchKeyword and matchKeyword(name, CFG.BossKeywords)
        if hum and (isHunt or isBoss) then WorldIndex.enemies[inst] = true end
        if matchKeyword and matchKeyword(name, CFG.BuffKeywords)  then WorldIndex.collectibles[inst] = true end
    elseif inst:IsA("BasePart") then
        local name = string.lower(inst.Name)
        if matchKeyword and matchKeyword(name, CFG.SafeKeywords) then WorldIndex.safeZones[inst]   = true end
        if matchKeyword and matchKeyword(name, CFG.BuffKeywords) then WorldIndex.collectibles[inst] = true end
    end
end
local function stop()
    S.running = false; S.huntOn = false; restoreNoclip()
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    table.clear(conns)
    if ENV.NEWTJ_FARM_STOP then ENV.NEWTJ_FARM_STOP = nil end
end
ENV.NEWTJ_FARM_STOP = stop

-- =========================================================
-- UTILS
-- =========================================================
local function getChar()
    local c = player.Character; if not c then return nil, nil, nil end
    return c, c:FindFirstChildOfClass("Humanoid"), c:FindFirstChild("HumanoidRootPart")
end
local function resolve(segments)
    local key = table.concat(segments, ".")
    local cached = S.remotes[key]; if cached and cached.Parent then return cached end
    local n = game
    for _, seg in ipairs(segments) do n = n:FindFirstChild(seg); if not n then return nil end end
    S.remotes[key] = n; return n
end
local function fireRemote(remote, args)
    args = args or {}
    if remote:IsA("RemoteFunction") then return true, remote:InvokeServer(unpack(args))
    else remote:FireServer(unpack(args)); return true, "sent" end
end
local function canFire(key, interval)
    local now = os.clock()
    if now - (S.lastFire[key] or 0) < interval then return false end
    S.lastFire[key] = now
    return true
end
local function getPosition(inst)
    if inst:IsA("BasePart") then return inst.Position end
    if inst:IsA("Model") then
        local p = inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart")
        if p then return p.Position end
        local pv = inst:GetPivot(); if pv then return pv.Position end
    end
    return nil
end
matchKeyword = function(name, kws)
    local l = string.lower(tostring(name))
    for _, k in ipairs(kws) do
        if string.find(l, string.lower(tostring(k)), 1, true) then return true end
    end
    return false
end
local function getTargetId(inst)
    if not inst or not inst.Parent then return nil end
    local id = inst:GetAttribute("ID") or inst:GetAttribute("Id")
        or inst:GetAttribute("NetworkId") or inst:GetAttribute("networkId")
    id = tonumber(id)
    if id and id < 0 then return id end
    return nil
end

for _, inst in ipairs(workspace:GetDescendants()) do indexCandidate(inst) end
connect(workspace.DescendantAdded, function(inst)
    indexCandidate(inst)
    if inst.Parent and inst.Parent:IsA("Model") then indexCandidate(inst.Parent) end
end)
connect(workspace.DescendantRemoving, function(inst)
    indexRemove(inst)
    if inst.Parent and inst.Parent:IsA("Model") then indexCandidate(inst.Parent) end
end)

local function faceTowards(hrp, pos)
    local d = pos - hrp.Position; d = Vector3.new(d.X, 0, d.Z)
    if d.Magnitude > 0.1 then pcall(function() hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + d.Unit) end) end
end
local function makeRayParams(extra)
    local rp = RaycastParams.new(); rp.FilterType = Enum.RaycastFilterType.Exclude
    local list = {}; local char = player.Character
    if char then table.insert(list, char) end
    if extra then for _, e in ipairs(extra) do table.insert(list, e) end end
    rp.FilterDescendantsInstances = list; rp.IgnoreWater = true; return rp
end
local function hasLineOfSight(fromPos, inst)
    local root = inst:FindFirstChild("HumanoidRootPart") or inst:FindFirstChildWhichIsA("BasePart")
    if not root then return false end
    local d = root.Position - fromPos; local dist = d.Magnitude
    if dist < 1 then return true end
    d = d.Unit
    local res = workspace:Raycast(fromPos + d * 2, d * math.max(dist - 3, 0.5), makeRayParams({ inst }))
    if not res then return true end
    return res.Instance:IsDescendantOf(inst)
end
local function hasGroundAhead(fromPos, dirFlat)
    local start = fromPos + dirFlat * CFG.EdgeCheckDist + Vector3.new(0, 3, 0)
    return workspace:Raycast(start, Vector3.new(0, -50, 0), makeRayParams(nil)) ~= nil
end

-- =========================================================
-- TERRAIN
-- =========================================================
local BAD_GROUND_WORDS = {
    "tree", "rock", "stone", "sign", "npc", "mountain", "cliff", "hole", "pit",
    "bush", "log", "stump", "fence", "wall", "boulder", "crate", "box", "prop"
}
local function isFlatGround(pos, maxAngle)
    maxAngle = maxAngle or CFG.MaxSlopeAngle
    local ray = workspace:Raycast(pos + Vector3.new(0, 5, 0), Vector3.new(0, -15, 0), makeRayParams(nil))
    if not ray then return false end
    local angle = math.deg(math.acos(math.clamp(ray.Normal:Dot(Vector3.yAxis), -1, 1)))
    return angle <= maxAngle
end
local function isBadObstacleName(name)
    name = string.lower(tostring(name or ""))
    for _, w in ipairs(BAD_GROUND_WORDS) do
        if string.find(name, w, 1, true) then return true end
    end
    return false
end
local function hasSafeFlatGroundAhead(fromPos, dirFlat, dist)
    dist = dist or CFG.EdgeCheckDist
    local checkPos = fromPos + dirFlat * dist + Vector3.new(0, 3, 0)
    local ray = workspace:Raycast(checkPos, Vector3.new(0, -50, 0), makeRayParams(nil))
    if not ray then return false end
    if not isFlatGround(ray.Position) then return false end
    if isBadObstacleName(ray.Instance.Name) then return false end
    return true
end
local function tryJumpObstacle(hrp, hum, dirFlat)
    if not hrp or not hum then return false end
    if os.clock() - (S.lastJump or 0) < 0.7 then return false end

    local origin = hrp.Position + Vector3.new(0, 1.5, 0)
    local forward = dirFlat.Unit * 6
    local gapRay = workspace:Raycast(origin + forward * 0.4, Vector3.new(0, -8, 0), makeRayParams(nil))
    local farRay = workspace:Raycast(origin + forward, Vector3.new(0, -8, 0), makeRayParams(nil))
    local needJumpGap = (not gapRay) and farRay ~= nil

    local obstacleRay = workspace:Raycast(origin, forward + Vector3.new(0, 0.5, 0), makeRayParams(nil))
    local needJumpObstacle = false
    if obstacleRay and obstacleRay.Instance then
        local heightDiff = obstacleRay.Position.Y - (hrp.Position.Y - 2)
        if heightDiff > 0.4 and heightDiff < CFG.JumpObstacleHeight then
            if isBadObstacleName(obstacleRay.Instance.Name) or heightDiff < 3.2 then
                needJumpObstacle = true
            end
        end
    end
    if needJumpGap or needJumpObstacle then
        hum.Jump = true; S.lastJump = os.clock(); return true
    end
    return false
end

-- =========================================================
-- SCAN + TARGET
-- =========================================================
local function scanTargets()
    S.targets = {}; S.safeZones = {}
    local _, _, hrp = getChar()
    local origin = hrp and hrp.Position or Vector3.zero
    for inst in pairs(WorldIndex.safeZones) do
        if not inst.Parent then indexRemove(inst) else
            local pos = getPosition(inst)
            if pos and (pos - origin).Magnitude <= 300 then
                table.insert(S.safeZones, { pos = pos, name = inst.Name })
            end
        end
    end
    for inst in pairs(WorldIndex.enemies) do
        if not inst.Parent then indexRemove(inst) else
            local hum = inst:FindFirstChildOfClass("Humanoid")
            local pos = getPosition(inst)
            if hum and hum.Health > 0 and pos and (pos - origin).Magnitude <= CFG.ScanRadius then
                table.insert(S.targets, { inst = inst, boss = matchKeyword(inst.Name, CFG.BossKeywords) })
            end
        end
    end
    S.lastScan = os.clock()
end
local function pickTarget()
    local _, _, hrp = getChar(); if not hrp then return nil end
    local now, best, bestScore = os.clock(), nil, -math.huge
    for _, t in ipairs(S.targets) do
        local inst = t.inst
        if inst and inst.Parent and (S.targetFailUntil[inst] or 0) <= now then
            local hum = inst:FindFirstChildOfClass("Humanoid")
            local pos = hum and hum.Health > 0 and getPosition(inst) or nil
            if pos then
                local dist = (pos - hrp.Position).Magnitude
                local visible = hasLineOfSight(hrp.Position, inst)
                local score = -dist + (t.boss and 250 or 0) + (visible and 35 or 0)
                if inst == S.target then score += 80 end
                if score > bestScore then best, bestScore = inst, score end
            end
        end
    end
    if best then S.targetLockUntil = now + 2 end
    return best
end
local function targetAlive(inst)
    if not inst or not inst.Parent then return false end
    local hum = inst:FindFirstChildOfClass("Humanoid")
    return hum ~= nil and hum.Health > 0
end
local function isSafeZoneAt(pos, margin)
    for _, z in ipairs(S.safeZones) do
        if (z.pos - pos).Magnitude < CFG.SafeZoneRadius + (margin or 0) then return true end
    end
    return false
end

-- =========================================================
-- MOVEMENT
-- =========================================================
local function getBehindPoint(inst)
    local root = inst:FindFirstChild("HumanoidRootPart") or inst:FindFirstChildWhichIsA("BasePart")
    if not root then return nil end
    local radius = CFG.BehindOffset
    pcall(function() local e = inst:GetExtentsSize(); radius = math.max(e.X, e.Z) * 0.5 + CFG.BehindOffset end)
    local look = root.CFrame.LookVector; look = Vector3.new(look.X, 0, look.Z)
    if look.Magnitude < 0.01 then look = Vector3.new(0, 0, 1) end
    look = look.Unit
    local right = Vector3.new(-look.Z, 0, look.X)
    local sway = math.sin(os.clock() * 0.6) * (radius * 0.4)
    return root.Position - look * radius + right * sway
end
local agentPath = PathfindingService:CreatePath({ AgentRadius = 3, AgentHeight = 5, AgentCanJump = true, AgentCanClimb = false })
local function computePath(from, to)
    S.pathGeneration += 1; S.pathBlocked = false
    local ok = pcall(function() agentPath:ComputeAsync(from, to) end)
    if ok and agentPath.Status == Enum.PathStatus.Success then
        local w = agentPath:GetWaypoints()
        if #w > 1 then S.pathFailCount = 0; return w end
    end
    S.pathFailCount += 1
    return nil
end
connect(agentPath.Blocked, function(blockedIndex)
    if S.pathPoints and blockedIndex >= S.pathIndex then S.pathBlocked = true end
end)
local function getSmoothPoint(wps, si, fromPos)
    local rem = CFG.LookAhead; local prev = fromPos
    for i = si, #wps do
        local wp = wps[i].Position; local seg = (wp - prev).Magnitude
        if seg >= rem then return prev:Lerp(wp, rem / math.max(seg, 0.001)) end
        rem -= seg; prev = wp
    end
    return prev
end
local function directMoveTo(goal)
    local _, hum, hrp = getChar(); if not hum or not hrp then return end
    local flat = goal - hrp.Position; flat = Vector3.new(flat.X, 0, flat.Z)
    if flat.Magnitude < 0.5 then return end
    local dir = flat.Unit
    if S.moveDir then local b = S.moveDir:Lerp(dir, 0.25); if b.Magnitude > 0.01 then dir = b.Unit end end
    local chosen, bestScore = nil, -math.huge
    for _, ang in ipairs({ 0, 20, -20, 40, -40, 60, -60, 90, -90, 120, -120 }) do
        local r = math.rad(ang)
        local rot = Vector3.new(dir.X * math.cos(r) - dir.Z * math.sin(r), 0, dir.X * math.sin(r) + dir.Z * math.cos(r))
        local score = 0
        if hasSafeFlatGroundAhead(hrp.Position, rot, CFG.EdgeCheckDist) then
            score = 100 - math.abs(ang) * 0.4
        elseif hasGroundAhead(hrp.Position, rot) then
            score = 40 - math.abs(ang) * 0.3
        end
        if score > bestScore then bestScore = score; chosen = rot end
    end
    if chosen then
        S.moveDir = chosen
        tryJumpObstacle(hrp, hum, chosen)
        hum:MoveTo(hrp.Position + chosen * 25)
    else
        S.moveDir = nil
    end
end
local function followPathTo(goal)
    local _, hum, hrp = getChar(); if not hum or not hrp or hum.Health <= 0 then return end
    if S.teleport then pcall(function() hrp.CFrame = CFrame.new(goal + Vector3.new(0, 4, 0)) end); return end
    if S.noclip then directMoveTo(goal); return end
    local now = os.clock()
    local needNew = S.pathBlocked or (not S.pathPoints) or (now - S.pathTime > CFG.PathRefresh)
        or (not S.pathGoal) or (S.pathGoal - goal).Magnitude > 12
    if needNew then
        local w = computePath(hrp.Position, goal)
        if w then
            S.pathPoints = w; S.pathIndex = 1; S.pathTime = now; S.pathGoal = goal
            S.waypointStarted = now; S.pathBlocked = false
        else
            S.pathPoints = nil
            if S.target and S.pathFailCount >= 3 then S.targetFailUntil[S.target] = now + 8; S.target = nil end
            local f = goal - hrp.Position; f = Vector3.new(f.X, 0, f.Z)
            if f.Magnitude > 1 and hasGroundAhead(hrp.Position, f.Unit) then hum:MoveTo(goal) end
            return
        end
    end
    if not S.pathPoints then return end
    while S.pathIndex < #S.pathPoints and (hrp.Position - S.pathPoints[S.pathIndex].Position).Magnitude < 4 do
        S.pathIndex += 1; S.waypointStarted = now
    end
    if now - S.waypointStarted > math.max(2, CFG.PathRefresh * 3) then
        S.pathPoints = nil; S.pathBlocked = true; return
    end
    for i = S.pathIndex, math.min(S.pathIndex + 2, #S.pathPoints) do
        if S.pathPoints[i].Action == Enum.PathWaypointAction.Jump then
            if os.clock() - S.lastJump > 0.8 then hum.Jump = true; S.lastJump = os.clock() end
            break
        end
    end
    hum:MoveTo(getSmoothPoint(S.pathPoints, S.pathIndex, hrp.Position))
    if S.pathIndex >= #S.pathPoints and (hrp.Position - S.pathPoints[#S.pathPoints].Position).Magnitude < 6 then
        S.pathPoints = nil
    end
end
local function escapeSafeZone(zone)
    -- v5.7: ตรงทิศเดียว ไม่ใช้ pathfinder ที่อาจวกกลับเข้า safe zone
    local _, hum, hrp = getChar(); if not hrp or not hum then return end
    local away = hrp.Position - zone.pos; away = Vector3.new(away.X, 0, away.Z)
    if away.Magnitude < 0.5 then away = Vector3.new(1, 0, 0) end
    local dir = away.Unit
    local target = hrp.Position + dir * (CFG.SafeZoneRadius + 12)
    if S.teleport then
        pcall(function() hrp.CFrame = CFrame.new(target + Vector3.new(0, 4, 0)) end)
    else
        hum:MoveTo(target)
    end
end

-- =========================================================
-- ROAM
-- =========================================================
local function groundExistsAt(pos)
    return workspace:Raycast(pos + Vector3.new(0, 15, 0), Vector3.new(0, -60, 0), makeRayParams(nil)) ~= nil
end
local function pickRoamPoint()
    local _, _, hrp = getChar(); if not hrp then return nil end
    for _ = 1, 14 do
        local a = math.random() * math.pi * 2
        local d = math.random(CFG.RoamMinDist, CFG.RoamMaxDist)
        local c = hrp.Position + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
        if groundExistsAt(c) and not isSafeZoneAt(c, 10) and isFlatGround(c) then
            local check = workspace:Raycast(c + Vector3.new(0, 6, 0), Vector3.new(0, -20, 0), makeRayParams(nil))
            if not (check and isBadObstacleName(check.Instance.Name)) then return c end
        end
    end
    return nil
end
local function doRoam()
    local _, _, hrp = getChar(); if not hrp then return false end
    local now = os.clock()
    if (not S.roamPoint) or (now > S.roamExpire) or ((S.roamPoint - hrp.Position).Magnitude < CFG.RoamArriveDist) then
        S.roamPoint = pickRoamPoint(); S.roamExpire = now + CFG.RoamPointLife; S.pathPoints = nil
    end
    if S.roamPoint then followPathTo(S.roamPoint); return true end
    return false
end

-- =========================================================
-- STUCK RECOVERY (v5.7: กรอง safe zone)
-- =========================================================
local function findNearestTarget(origin)
    local nearest, nearestDist = nil, math.huge
    for _, entry in ipairs(S.targets) do
        local inst = entry.inst
        local pos = getPosition(inst)
        if targetAlive(inst) and pos and not isSafeZoneAt(pos, 0) then
            local dist = (pos - origin).Magnitude
            if dist < nearestDist then nearest, nearestDist = inst, dist end
        end
    end
    return nearest
end

local respawn
local function startStuckRecovery()
    if S.recovering then return end
    S.recovering = true; S.recoverStart = os.clock(); S.stuckTime = 0
    local _, _, hrp = getChar()
    if not hrp then S.recovering = false; return end
    if os.clock() - S.lastScan >= CFG.TargetScanInterval then scanTargets() end
    local target = findNearestTarget(hrp.Position)
    if target then
        local warpPos = getBehindPoint(target) or getPosition(target)
        if warpPos then
            pcall(function()
                local flatTarget = getPosition(target)
                local lookAt = flatTarget and Vector3.new(flatTarget.X, warpPos.Y, flatTarget.Z) or warpPos + Vector3.new(0, 0, -1)
                hrp.CFrame = CFrame.lookAt(warpPos + Vector3.new(0, 2.5, 0), lookAt)
                hrp.AssemblyLinearVelocity = Vector3.zero
            end)
            S.target = target; S.pathPoints = nil; S.pathGoal = nil
            S.moveDir = nil; S.noActTime = 0; S.recovering = false
            return
        end
    end
    S.recovering = false
    respawn()
end

-- =========================================================
-- RESPAWN
-- =========================================================
respawn = function()
    local now = os.clock()
    if now - S.lastRespawn < CFG.RespawnCooldown then return end
    S.lastRespawn = now; S.respawnCount += 1
    S.stuckTime = 0; S.noActTime = 0; S.target = nil; S.pathPoints = nil
    S.moveDir = nil; S.roamPoint = nil; S.recovering = false
    local char = getChar(); if not char then return end
    local r = resolve(CFG.Remotes.Respawn) or resolve(CFG.Remotes.Reset)
    if r then pcall(fireRemote, r, {}) end
    task.delay(0.5, function()
        local c, h, root = getChar()
        if root and h and h.Health > 0 then
            local spawn = workspace:FindFirstChildOfClass("SpawnLocation")
            if spawn then root.CFrame = spawn.CFrame + Vector3.new(0, 5, 0)
            else root.CFrame = root.CFrame + Vector3.new(0, 50, 0) end
            S.pathPoints = nil; S.moveDir = nil
        end
    end)
end

local function checkStuck(dt, active)
    if S.recovering then return end
    local _, _, hrp = getChar(); if not hrp then return end
    local moved = (hrp.Position - S.lastPos).Magnitude; S.lastPos = hrp.Position
    if not active then S.stuckTime = 0; return end
    if moved < 0.3 then
        S.stuckTime += dt
        if S.stuckTime >= CFG.RespawnTime then startStuckRecovery()
        elseif S.stuckTime >= CFG.StuckClearTime then
            S.pathPoints = nil; S.pathGoal = nil; S.moveDir = nil
        end
    else S.stuckTime = 0 end
end

-- =========================================================
-- AUTO COLLECT
-- =========================================================
local function autoCollectTick()
    local c = resolve(CFG.Remotes.Collect); if not c then return end
    local _, _, hrp = getChar()
    local origin = hrp and hrp.Position or nil
    local ids, seen = {}, {}
    for v in pairs(WorldIndex.collectibles) do
        if not v.Parent then indexRemove(v) else
            local pos = getPosition(v)
            local inRange = not origin or (pos and (pos - origin).Magnitude <= CFG.ScanRadius)
            if inRange then
                local id = v:GetAttribute("ID") or v:GetAttribute("Id") or v:GetAttribute("id")
                id = tonumber(id) or tonumber(v.Name) or tonumber(string.match(v.Name, "%d+"))
                if id and not seen[id] then seen[id] = true; table.insert(ids, id) end
            end
        end
    end
    if #ids > 0 then pcall(fireRemote, c, { ids }) end
end

-- =========================================================
-- AI: แยกเป็น sub-functions (v5.7)
-- =========================================================
local function updateMovementDecision(dt, hum, hrp)
    pcall(function() hum.WalkSpeed = CFG.MoveSpeed end)
    if os.clock() - S.lastScan >= CFG.TargetScanInterval then scanTargets() end

    local moving = false
    if S.fullAuto or S.huntOn then
        local zone, zd
        for _, z in ipairs(S.safeZones) do
            local d = (z.pos - hrp.Position).Magnitude
            if d < CFG.SafeZoneRadius and (not zd or d < zd) then zone, zd = z, d end
        end
        S.inSafeZone = zone ~= nil
        if zone then
            S.target = nil; escapeSafeZone(zone); moving = true
        else
            if not targetAlive(S.target) then
                S.target = pickTarget(); S.pathPoints = nil
            elseif os.clock() >= S.targetLockUntil then
                local candidate = pickTarget()
                if candidate and candidate ~= S.target then S.target = candidate; S.pathPoints = nil end
            end
            if S.target then
                local tPos = getPosition(S.target)
                if tPos then
                    if (tPos - hrp.Position).Magnitude <= CFG.AttackRange then
                        hum:MoveTo(hrp.Position); faceTowards(hrp, tPos)
                    else
                        moving = true; followPathTo(getBehindPoint(S.target) or tPos)
                    end
                end
            elseif S.roamOn then moving = doRoam() end
        end
        checkStuck(dt, moving)
        if not moving and not S.target and not S.inSafeZone then
            S.noActTime += dt
            if S.noActTime >= CFG.IdleRespawnTime then respawn() end
        else S.noActTime = 0 end
    else
        S.target = nil; S.inSafeZone = false
        if S.roamOn then checkStuck(dt, doRoam()) else checkStuck(dt, false) end
    end
end

local function updateCombat(hum, hrp)
    -- Bite
    if (S.fullAuto or S.biteOn) and canFire("Bite", CFG.BiteInterval) then
        local b = resolve(CFG.Remotes.Bite)
        if b then
            local targetId = getTargetId(S.target)
            pcall(function()
                if targetId then b:FireServer(targetId) else b:FireServer(nil) end
            end)
        end
    end

    -- Move Skill
    if (S.fullAuto or S.skillOn) and canFire("Move", CFG.MoveInterval) then
        local m = resolve(CFG.Remotes.Move)
        if m and targetAlive(S.target) then
            local tPos = getPosition(S.target)
            if tPos and (tPos - hrp.Position).Magnitude <= CFG.SkillRange then
                faceTowards(hrp, tPos)
                local d = tPos - hrp.Position; d = Vector3.new(d.X, 0, d.Z)
                local direction
                if d.Magnitude > 0.1 then direction = d.Unit
                else
                    local look = hrp.CFrame.LookVector
                    direction = Vector3.new(look.X, 0, look.Z)
                    if direction.Magnitude > 0.01 then direction = direction.Unit
                    else direction = Vector3.new(0, 0, -1) end
                end
                local targetId = getTargetId(S.target)
                pcall(function()
                    if targetId then m:FireServer(direction, targetId)
                    else m:FireServer(direction, nil) end
                end)
            end
        end
    end

    -- Evolve
    if canFire("Evolve", CFG.EvolveInterval) then
        local e = resolve(CFG.Remotes.Evolve)
        if e then task.spawn(function() pcall(function() e:InvokeServer() end) end) end
    end

    -- Collect
    if (S.fullAuto or S.autoCollect) and canFire("Collect", CFG.CollectInterval) then
        autoCollectTick()
    end

    -- Chain Light / Ability
    if (S.fullAuto or S.autoAbility) and canFire("ChainLight", CFG.ChainLightInterval) then
        for _, path in ipairs(CFG.Remotes.Abilities) do
            local r = resolve(path)
            if r then pcall(fireRemote, r, {}); break end
        end
    end

    -- Fly
    if (S.fullAuto or S.autoFly) and canFire("Fly", CFG.FlyInterval) then
        local f = resolve(CFG.Remotes.Fly)
        if f then pcall(fireRemote, f, {}) end
    end

    -- AimLock
    if (S.fullAuto or S.autoAimLock) and canFire("AimLock", CFG.AimLockInterval) then
        local al = resolve(CFG.Remotes.AimLock)
        if al then pcall(fireRemote, al, {}) end
    end
end

-- =========================================================
-- REBIRTH
-- =========================================================
local function tryRebirth()
    local r = resolve(CFG.Remotes.Rebirth)
    if not r then S.failReb += 1; return false end
    if not canFire("Rebirth", CFG.RebirthInterval) then return false end
    local ok, res = pcall(function() return r:InvokeServer() end)
    if not ok or res == nil or res == false then S.failReb += 1; return false end
    S.okReb += 1; return true
end

-- =========================================================
-- GUI
-- =========================================================
local gui = Instance.new("ScreenGui")
gui.Name = "NEWTJ_FullAuto"; gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true
gui.DisplayOrder = 9998; gui.Parent = parent
local panel = Instance.new("Frame")
panel.Size = UDim2.fromOffset(320, 380); panel.Position = UDim2.new(0.5, -160, 0.5, -190)
panel.BackgroundColor3 = Color3.fromRGB(22, 42, 24); panel.BorderSizePixel = 0; panel.Active = true; panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)
local stroke = Instance.new("UIStroke", panel); stroke.Color = Color3.fromRGB(90, 255, 35); stroke.Thickness = 2
local function lbl(text, pos, size, fs)
    local o = Instance.new("TextLabel"); o.BackgroundTransparency = 1; o.Position, o.Size = pos, size
    o.Font = Enum.Font.GothamBold; o.Text = text; o.TextSize = fs or 12
    o.TextColor3 = Color3.new(1, 1, 1); o.TextStrokeTransparency = 0.5; o.Parent = panel; return o
end
local function btn(text, pos, size, color, cb, fs)
    local b = Instance.new("TextButton"); b.AutoButtonColor = false
    b.Position, b.Size = pos, size; b.BackgroundColor3 = color
    b.BorderSizePixel = 0; b.Font = Enum.Font.GothamBold; b.Text = text; b.TextSize = fs or 14
    b.TextColor3 = Color3.new(1, 1, 1); b.TextStrokeTransparency = 0.5; b.Parent = panel
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 7); connect(b.Activated, cb); return b
end

lbl("HUNT MODE v5.7", UDim2.fromOffset(12, 6), UDim2.fromOffset(240, 26), 15)
btn("X", UDim2.fromOffset(282, 6), UDim2.fromOffset(28, 26), Color3.fromRGB(210, 45, 25),
    function() stop(); pcall(function() gui:Destroy() end) end)

local lockBtn, huntBtn, biteBtn, skillBtn, tpBtn, spdBtn, modeBtn, autoBtn, roamBtn, noclipBtn
local buffBtn, abilityBtn, flyBtn, aimBtn

lockBtn = btn("UNLOCK", UDim2.fromOffset(222, 36), UDim2.fromOffset(88, 26), Color3.fromRGB(90, 90, 90), function()
    S.locked = not S.locked; lockBtn.Text = S.locked and "LOCKED" or "UNLOCK"
    lockBtn.BackgroundColor3 = S.locked and Color3.fromRGB(60, 130, 60) or Color3.fromRGB(90, 90, 90)
end)
huntBtn = btn("HUNT OFF", UDim2.fromOffset(12, 36), UDim2.fromOffset(200, 42), Color3.fromRGB(190, 55, 20), function()
    S.huntOn = not S.huntOn; huntBtn.Text = S.huntOn and "HUNT ON" or "HUNT OFF"
    huntBtn.BackgroundColor3 = S.huntOn and Color3.fromRGB(25, 170, 45) or Color3.fromRGB(190, 55, 20)
    if not S.huntOn then local _, h, r = getChar(); if h and r then h:MoveTo(r.Position) end; S.pathPoints = nil end
end)
biteBtn = btn("BITE: ON", UDim2.fromOffset(12, 84), UDim2.fromOffset(92, 28), Color3.fromRGB(25, 170, 45), function()
    S.biteOn = not S.biteOn; biteBtn.Text = "BITE: " .. (S.biteOn and "ON" or "OFF")
    biteBtn.BackgroundColor3 = S.biteOn and Color3.fromRGB(25, 170, 45) or Color3.fromRGB(60, 60, 60)
end)
skillBtn = btn("SKILL: ON", UDim2.fromOffset(112, 84), UDim2.fromOffset(92, 28), Color3.fromRGB(160, 60, 220), function()
    S.skillOn = not S.skillOn; skillBtn.Text = "SKILL: " .. (S.skillOn and "ON" or "OFF")
    skillBtn.BackgroundColor3 = S.skillOn and Color3.fromRGB(160, 60, 220) or Color3.fromRGB(60, 60, 60)
end)
tpBtn = btn("TP: OFF", UDim2.fromOffset(212, 84), UDim2.fromOffset(96, 28), Color3.fromRGB(60, 60, 60), function()
    S.teleport = not S.teleport; tpBtn.Text = "TP: " .. (S.teleport and "ON" or "OFF")
    tpBtn.BackgroundColor3 = S.teleport and Color3.fromRGB(200, 130, 20) or Color3.fromRGB(60, 60, 60)
end)
local speedOpts = { 60, 70, 80 }
spdBtn = btn("SPEED: " .. CFG.MoveSpeed, UDim2.fromOffset(12, 116), UDim2.fromOffset(148, 28), Color3.fromRGB(35, 145, 55), function()
    local idx = 1; for i, v in ipairs(speedOpts) do if v == CFG.MoveSpeed then idx = i; break end end
    idx = (idx % #speedOpts) + 1; CFG.MoveSpeed = speedOpts[idx]; spdBtn.Text = "SPEED: " .. CFG.MoveSpeed
end)

local function setNoclip(enabled)
    S.noclip = enabled
    if enabled then applyNoclip() else restoreNoclip() end
    S.pathPoints = nil; S.moveDir = nil
    if noclipBtn then
        noclipBtn.Text = "NC: " .. (enabled and "ON" or "OFF")
        noclipBtn.BackgroundColor3 = enabled and Color3.fromRGB(25, 170, 45) or Color3.fromRGB(60, 60, 60)
    end
end

local function setFullAuto(enabled)
    S.fullAuto = enabled
    S.huntOn = enabled; S.biteOn = enabled; S.skillOn = enabled
    S.autoRb = enabled; S.roamOn = enabled
    S.autoCollect = enabled; S.autoAbility = enabled
    S.autoFly = enabled; S.autoAimLock = enabled
    S.target = nil; S.pathPoints = nil; S.roamPoint = nil; S.lastScan = 0
    setNoclip(enabled or CFG.NoclipDefault)
    if not enabled then
        S.huntOn = false; S.autoRb = false; S.roamOn = false
        S.autoCollect = false; S.autoAbility = false
        S.autoFly = false; S.autoAimLock = false
        setNoclip(false)
        local _, h, r = getChar(); if h and r then h:MoveTo(r.Position) end
    end
    modeBtn.Text = enabled and "FULL AUTO: ON" or "FULL AUTO: OFF"
    modeBtn.BackgroundColor3 = enabled and Color3.fromRGB(25, 170, 45) or Color3.fromRGB(120, 60, 180)
    huntBtn.Text = enabled and "HUNT ON" or "HUNT OFF"
    huntBtn.BackgroundColor3 = enabled and Color3.fromRGB(25, 170, 45) or Color3.fromRGB(190, 55, 20)
    biteBtn.Text = "BITE: " .. (S.biteOn and "ON" or "OFF")
    biteBtn.BackgroundColor3 = S.biteOn and Color3.fromRGB(25, 170, 45) or Color3.fromRGB(60, 60, 60)
    skillBtn.Text = "SKILL: " .. (S.skillOn and "ON" or "OFF")
    skillBtn.BackgroundColor3 = S.skillOn and Color3.fromRGB(160, 60, 220) or Color3.fromRGB(60, 60, 60)
    autoBtn.Text = "REBIRTH: " .. (S.autoRb and "ON" or "OFF")
    autoBtn.BackgroundColor3 = S.autoRb and Color3.fromRGB(60, 130, 200) or Color3.fromRGB(120, 60, 180)
    roamBtn.Text = "ROAM: " .. (S.roamOn and "ON" or "OFF")
    roamBtn.BackgroundColor3 = S.roamOn and Color3.fromRGB(25, 170, 45) or Color3.fromRGB(60, 60, 60)
    buffBtn.Text = enabled and "BUFF: ON" or "BUFF: OFF"
    buffBtn.BackgroundColor3 = enabled and Color3.fromRGB(200, 150, 20) or Color3.fromRGB(60, 60, 60)
    abilityBtn.Text = enabled and "ABIL: ON" or "ABIL: OFF"
    abilityBtn.BackgroundColor3 = enabled and Color3.fromRGB(180, 60, 180) or Color3.fromRGB(60, 60, 60)
    flyBtn.Text = enabled and "FLY: ON" or "FLY: OFF"
    flyBtn.BackgroundColor3 = enabled and Color3.fromRGB(60, 180, 180) or Color3.fromRGB(60, 60, 60)
    aimBtn.Text = enabled and "AIMLOCK: ON" or "AIMLOCK: OFF"
    aimBtn.BackgroundColor3 = enabled and Color3.fromRGB(200, 50, 50) or Color3.fromRGB(60, 60, 60)
end

modeBtn = btn("FULL AUTO: OFF", UDim2.fromOffset(160, 116), UDim2.fromOffset(148, 28), Color3.fromRGB(120, 60, 180), function()
    setFullAuto(not S.fullAuto)
end, 12)
autoBtn = btn("REBIRTH: OFF", UDim2.fromOffset(12, 148), UDim2.fromOffset(96, 28), Color3.fromRGB(120, 60, 180), function()
    S.autoRb = not S.autoRb; autoBtn.Text = "REBIRTH: " .. (S.autoRb and "ON" or "OFF")
    autoBtn.BackgroundColor3 = S.autoRb and Color3.fromRGB(60, 130, 200) or Color3.fromRGB(120, 60, 180)
end, 12)
roamBtn = btn("ROAM: ON", UDim2.fromOffset(114, 148), UDim2.fromOffset(96, 28), Color3.fromRGB(25, 170, 45), function()
    S.roamOn = not S.roamOn; roamBtn.Text = "ROAM: " .. (S.roamOn and "ON" or "OFF")
    roamBtn.BackgroundColor3 = S.roamOn and Color3.fromRGB(25, 170, 45) or Color3.fromRGB(60, 60, 60); S.roamPoint = nil
end, 12)
noclipBtn = btn("NC: ON", UDim2.fromOffset(216, 148), UDim2.fromOffset(92, 28), Color3.fromRGB(25, 170, 45), function()
    setNoclip(not S.noclip)
end, 12)
buffBtn = btn("BUFF: OFF", UDim2.fromOffset(12, 180), UDim2.fromOffset(96, 28), Color3.fromRGB(60, 60, 60), function()
    S.autoCollect = not S.autoCollect; buffBtn.Text = "BUFF: " .. (S.autoCollect and "ON" or "OFF")
    buffBtn.BackgroundColor3 = S.autoCollect and Color3.fromRGB(200, 150, 20) or Color3.fromRGB(60, 60, 60)
end, 12)
abilityBtn = btn("ABILITY: OFF", UDim2.fromOffset(114, 180), UDim2.fromOffset(96, 28), Color3.fromRGB(60, 60, 60), function()
    S.autoAbility = not S.autoAbility; abilityBtn.Text = "ABIL: " .. (S.autoAbility and "ON" or "OFF")
    abilityBtn.BackgroundColor3 = S.autoAbility and Color3.fromRGB(180, 60, 180) or Color3.fromRGB(60, 60, 60)
end, 12)
flyBtn = btn("FLY: OFF", UDim2.fromOffset(216, 180), UDim2.fromOffset(92, 28), Color3.fromRGB(60, 60, 60), function()
    S.autoFly = not S.autoFly; flyBtn.Text = "FLY: " .. (S.autoFly and "ON" or "OFF")
    flyBtn.BackgroundColor3 = S.autoFly and Color3.fromRGB(60, 180, 180) or Color3.fromRGB(60, 60, 60)
end, 12)
aimBtn = btn("AIMLOCK: OFF", UDim2.fromOffset(12, 212), UDim2.fromOffset(296, 28), Color3.fromRGB(60, 60, 60), function()
    S.autoAimLock = not S.autoAimLock; aimBtn.Text = "AIMLOCK: " .. (S.autoAimLock and "ON" or "OFF")
    aimBtn.BackgroundColor3 = S.autoAimLock and Color3.fromRGB(200, 50, 50) or Color3.fromRGB(60, 60, 60)
end, 12)

local L = {}
L.status = lbl("READY", UDim2.fromOffset(12, 246), UDim2.fromOffset(298, 16), 10)
L.target = lbl("Target: none", UDim2.fromOffset(12, 264), UDim2.fromOffset(298, 16), 10)
L.safe   = lbl("Safe: 0 | Targets: 0", UDim2.fromOffset(12, 282), UDim2.fromOffset(298, 16), 10)
L.skill  = lbl("Move Skill: Ready", UDim2.fromOffset(12, 300), UDim2.fromOffset(298, 16), 10)
L.stuck  = lbl(("Stuck: 0.0s/%.1fs | Respawn: 0"):format(CFG.RespawnTime), UDim2.fromOffset(12, 318), UDim2.fromOffset(298, 16), 10)
L.rb     = lbl("Rebirth: 0 OK / 0 fail", UDim2.fromOffset(12, 336), UDim2.fromOffset(298, 16), 10)

local titlebar = Instance.new("Frame"); titlebar.Size = UDim2.fromOffset(200, 32)
titlebar.BackgroundTransparency = 1; titlebar.Active = true; titlebar.Parent = panel
local dragging, dragInput, dragStart, startPos
connect(titlebar.InputBegan, function(i)
    if S.locked then return end
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        dragging, dragStart, startPos, dragInput = true, i.Position, panel.Position, i
    end
end)
connect(titlebar.InputChanged, function(i)
    if i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch then
        dragInput = i
    end
end)
connect(UserInputService.InputChanged, function(i)
    if dragging and not S.locked and i == dragInput then
        local d = i.Position - dragStart
        panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end
end)
connect(UserInputService.InputEnded, function(i) if i == dragInput then dragging = false end end)
connect(gui.Destroying, stop)

-- =========================================================
-- CHARACTER EVENT: NOCLIP + reset state
-- =========================================================
connect(player.CharacterAdded, function(char)
    noclipParts = {}
    S.pathPoints = nil; S.moveDir = nil; S.roamPoint = nil
    S.stuckTime = 0; S.noActTime = 0; S.recovering = false
    if S.noclip then applyNoclip() end
    -- catch accessories/parts ที่เพิ่มทีหลัง
    connect(char.DescendantAdded, function(d) applyNoclipPart(d) end)
end)
-- apply noclip ทันทีถ้ามี character อยู่แล้ว
if player.Character and S.noclip then applyNoclip() end

-- =========================================================
-- REBIRTH GUI SCANNER (v5.7: event-driven)
-- =========================================================
local function checkRebirthGui(inst)
    if not (S.fullAuto or S.autoRb) then return end
    if inst:IsA("TextLabel") or inst:IsA("TextButton") then
        if inst.Visible and inst.TextTransparency < 0.95 and not inst:IsDescendantOf(gui) then
            local t = string.lower(inst.Text or "")
            for _, kw in ipairs(CFG.RebirthKeywords) do
                if string.find(t, kw, 1, true) then tryRebirth(); break end
            end
        end
    end
end
local function initialRebirthScan()
    if not (S.fullAuto or S.autoRb) then return end
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return end
    for _, d in ipairs(pg:GetDescendants()) do checkRebirthGui(d) end
end
local pgConn
local function bindRebirthScanner()
    local pg = player:FindFirstChild("PlayerGui")
    if pg and not pgConn then
        pgConn = pg.DescendantAdded:Connect(checkRebirthGui)
        initialRebirthScan()
    end
end
connect(player.ChildAdded, function(c)
    if c.Name == "PlayerGui" then bindRebirthScanner() end
end)
bindRebirthScanner()

-- =========================================================
-- MAIN LOOPS
-- =========================================================
local lastTick = os.clock()
connect(RunService.Heartbeat, function()
    if not S.running or not gui.Parent then return end
    local now = os.clock(); local dt = now - lastTick; lastTick = now
    pcall(function()
        local _, hum, hrp = getChar()
        if not hum or not hrp or hum.Health <= 0 then return end
        updateMovementDecision(dt, hum, hrp)
        updateCombat(hum, hrp)
    end)
end)

local errCount = 0
task.spawn(function()
    while S.running and gui.Parent do
        local ok, err = pcall(function()
            -- initial rebirth scan ทุกครั้งที่เปิด full auto (ไม่ซ้ำบ่อย — ใช้ event หลัก)
            if S.fullAuto and not pgConn then bindRebirthScanner() end

            local ncTag = S.noclip and " | NC" or ""
            if L.status then
                if S.recovering then
                    L.status.Text = "!! RECOVERING (SKY WARP) !!"; L.status.TextColor3 = Color3.fromRGB(255, 150, 50)
                elseif S.inSafeZone then
                    L.status.Text = "!! SAFE ZONE - ESCAPING"; L.status.TextColor3 = Color3.fromRGB(255, 90, 90)
                elseif S.fullAuto then
                    L.status.Text = (S.target and "FULL AUTO" or "FULL AUTO + ROAM") .. " | Spd " .. CFG.MoveSpeed .. ncTag
                    L.status.TextColor3 = Color3.new(1, 1, 1)
                elseif S.huntOn then
                    L.status.Text = (S.target and "HUNTING" or (S.roamOn and "HUNT+ROAM" or "HUNTING")) .. " | Spd " .. CFG.MoveSpeed .. ncTag
                    L.status.TextColor3 = Color3.new(1, 1, 1)
                else
                    L.status.Text = (S.roamOn and "ROAMING" or "IDLE") .. " | Hunt OFF" .. ncTag
                    L.status.TextColor3 = Color3.new(1, 1, 1)
                end
            end
            if L.target then
                if S.target then
                    local tPos = getPosition(S.target); local _, _, hrp = getChar()
                    if tPos and hrp then
                        local tag = matchKeyword(string.lower(S.target.Name), CFG.BossKeywords) and " (BOSS)" or ""
                        L.target.Text = ("Target: %s%s | %.0f"):format(S.target.Name, tag, (tPos - hrp.Position).Magnitude)
                    end
                else
                    L.target.Text = S.roamOn and "Target: roaming..." or "Target: none"
                end
            end
            if L.safe  then L.safe.Text  = ("Safe: %d | Targets: %d"):format(#S.safeZones, #S.targets) end
            if L.stuck then
                if S.recovering then L.stuck.Text = "Recovery: warping to nearby target"
                else L.stuck.Text = ("Stuck: %.1fs/%.1fs | Respawn: %d"):format(S.stuckTime, CFG.RespawnTime, S.respawnCount) end
            end
            if L.skill then
                local rem = math.max(0, CFG.MoveInterval - (os.clock() - (S.lastFire.Move or 0)))
                L.skill.Text = ("Move Skill: %.1fs"):format(rem)
                L.skill.TextColor3 = rem <= 0 and Color3.fromRGB(100, 255, 100) or Color3.new(1, 1, 1)
            end
            if L.rb then L.rb.Text = ("Rebirth: %d OK / %d fail"):format(S.okReb, S.failReb) end
        end)
        if not ok and errCount < 3 then warn("[NEWTJ] status: " .. tostring(err)); errCount += 1 end
        task.wait(CFG.ScanDelay)
    end
end)
print("[NEWTJ HUNT MODE v5.7] Loaded! (Event-driven Noclip / Rebirth · Split AI loops · Centralized Remotes)")