#!/usr/bin/env python3
"""TJHUNT WALK CORE v6.8 P1 patcher. Safe dry-run, exact-anchor and idempotent."""
import argparse
import datetime
import pathlib
import re
import sys

MARK = "-- [WALK68:P1]"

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
    ap.add_argument("--phase", required=True, choices=("p1", "p2", "p3", "p4", "p5", "p6"))
    ap.add_argument("--file", default="Main.lua")
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()
    if args.phase != "p1":
        print(f"[TODO] phase {args.phase} is not implemented yet")
        return 0
    path = pathlib.Path(args.file)
    if not path.is_file():
        print(f"[FAIL] file not found: {path}", file=sys.stderr)
        return 2
    original = path.read_text(encoding="utf-8")
    try:
        updated = patch_p1(original)
    except ValueError as exc:
        print(str(exc), file=sys.stderr)
        return 1
    if updated == original:
        print("[SKIP] P1 already applied; no changes")
        return 0
    print(f"[OK] P1: {len(original)} -> {len(updated)} chars, 5 anchors patched")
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
        stream.write(f"| {stamp} | P1 | {path.name} | applied by patcher |\n")
    print(f"[WRITE] {path} (backup: {backup.name})")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
