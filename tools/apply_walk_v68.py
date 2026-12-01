#!/usr/bin/env python3
"""TJHUNT - WALK CORE v6.8 patcher (idempotent, indentation-agnostic).
  python tools/apply_walk_v68.py --phase p1 [--file Main.lua] [--check]
P1 = hold core (RenderStep+Heartbeat) + cached rig + calibrate guard
P2..P6 = planned (see docs/PLAN-v6.8-WALK.md)
"""
import argparse, datetime, pathlib, re, sys, textwrap

MARK = {p: "-- [WALK68:%s]" % p.upper() for p in ("p1", "p2", "p3", "p4", "p5", "p6")}

def sub1(src, pattern, build, tag):
    hits = list(re.finditer(pattern, src, re.M | re.S))
    if len(hits) != 1:
        raise ValueError("[FAIL] " + tag + ": expected 1 anchor, found " + str(len(hits)))
    m = hits[0]
    return src[:m.start()] + build(m) + src[m.end():]

def block(base, body):
    lines = textwrap.dedent(body).strip("\n").split("\n")
    return "\n".join(base + ln if ln.strip() else "" for ln in lines)

CFG_KEYS = '''
-- ===== WALK68 (v6.8) =====
JoyHoldPriority = 3000,
JoyUseHeartbeat = true,
JoyUsePreSim = false,
JoyCalibTimeout = 8,
'''

CFG_CLAMP = '''
cfg.JoyHoldPriority = clampNumber(cfg.JoyHoldPriority, 301, 100000, 3000)
cfg.JoyCalibTimeout = clampNumber(cfg.JoyCalibTimeout, 3, 30, 8)
cfg.JoyUseHeartbeat = cfg.JoyUseHeartbeat ~= false
cfg.JoyUsePreSim = cfg.JoyUsePreSim == true
'''

JOY_BLOCK = '''
-- ============ HUMAN JOYSTICK LAYER (v6.8 WALK CORE) ============
-- [WALK68:P1] hold core: cached rig + dual writer (RenderStep + Heartbeat)
local JOY = {
  dir = Vector3.zero, channel = "NONE", calibrating = false, reason = nil,
  gen = 0, calibStart = 0,
}
function JOY_RELEASE() JOY.dir = Vector3.zero end

local rigChar, rigHum, rigRoot = nil, nil, nil
local function joyRig()
  local c = player.Character
  if c ~= rigChar then
    rigChar = c
    rigHum = c and c:FindFirstChildOfClass("Humanoid") or nil
    rigRoot = c and c:FindFirstChild("HumanoidRootPart") or nil
  end
  if rigHum and not rigHum.Parent then
    rigChar, rigHum, rigRoot = nil, nil, nil
    return nil, nil
  end
  return rigHum, rigRoot
end

local function applyHold()
  if not S.running or not S.fullAuto or JOY.channel ~= "MOVE" then return end
  local hum = joyRig()
  if not hum or hum.Health <= 0 or hum.PlatformStand or hum.Sit then return end
  hum:Move(JOY.dir, false)
end

RunService:BindToRenderStep("NEWTJ_Joy", CFG.JoyHoldPriority, applyHold)
if CFG.JoyUseHeartbeat then connect(RunService.Heartbeat, applyHold) end
if CFG.JoyUsePreSim then
  local okPre, preSig = pcall(function() return RunService.PreSimulation end)
  if okPre and preSig then connect(preSig, applyHold) end
end
'''

CALIB_WRAPPER = '''
-- [WALK68:P1] calibrate guard: single-flight + pcall + clear flag every exit
local function calibrateJoy()
  local now = os.clock()
  if JOY.calibrating and now - (JOY.calibStart or 0) < CFG.JoyCalibTimeout then return JOY.channel end
  JOY.gen += 1
  JOY.calibrating = true
  JOY.calibStart = now
  S.joyCalStart = now
  JOY_RELEASE()
  local ok, res = pcall(calibrateJoyRaw)
  JOY.calibrating = false
  if not ok then
    JOY.channel, JOY.reason = "NONE", "calib error"
    JOY_RELEASE()
    warn("[NEWTJ] calibrate failed: " .. tostring(res))
    return JOY.channel
  end
  return res
end
'''

THINK_GUARD = '''
if JOY.calibrating then
  if os.clock() - (JOY.calibStart or 0) > CFG.JoyCalibTimeout then
    JOY.calibrating = false
    JOY.channel, JOY.reason = "NONE", "calib timeout"
  else
    return
  end
end
'''

S_KEYS = 'joyCalStart = 0, joyOvr = 0, joyWall = 0, joySw = 0,'

def phase_p1(src):
    src = sub1(src, r"^([ \t]*)DirectWalkDist\s*=\s*45,[ \t]*$",
               lambda m: m.group(0) + "\n" + block(m.group(1), CFG_KEYS), "cfg keys")
    src = sub1(src, r"^([ \t]*)cfg\.DirectWalkDist\s*=\s*clampNumber\(cfg\.DirectWalkDist,\s*10,\s*120,\s*45\)[ \t]*$",
               lambda m: m.group(0) + "\n" + block(m.group(1), CFG_CLAMP), "cfg clamp")
    src = sub1(src, r"^([ \t]*)lastCalib\s*=\s*0,\s*roamLastDir\s*=\s*nil,[ \t]*$",
               lambda m: m.group(0) + "\n" + m.group(1) + S_KEYS, "S keys")
    src = sub1(src, r"^([ \t]*)local JOY\s*=\s*\{.*?(?=^[ \t]*local function driveTo\()",
               lambda m: block(m.group(1), JOY_BLOCK) + "\n\n", "joy region")
    src = sub1(src, r"^([ \t]*)local function calibrateJoy\(\)[ \t]*$",
               lambda m: m.group(1) + "local function calibrateJoyRaw()", "calib rename")
    src = sub1(src, r"^([ \t]*)-- =+ WORLD INDEX =+[ \t]*$",
               lambda m: block(m.group(1), CALIB_WRAPPER) + "\n\n" + m.group(0), "calib wrapper")
    src = sub1(src, r"^([ \t]*)if JOY\.calibrating then return end[ \t]*$",
               lambda m: block(m.group(1), THINK_GUARD), "think guard")
    for a, b in (("HUNT MODE v6.7 · RUN", "HUNT MODE v6.8 · WALK"),
                 ("[NEWTJ HUNT MODE v6.7] Loaded!", "[NEWTJ HUNT MODE v6.8] Loaded!")):
        src = src.replace(a, b, 1)
    return src

PHASES = {"p1": phase_p1}

def handoff(root, phase, name, dry):
    p = root / "docs" / "HANDOFF.md"
    if dry:
        return
    p.parent.mkdir(parents=True, exist_ok=True)
    if not p.exists():
        p.write_text("# HANDOFF - TJHUNT WALK CORE v6.8\n\n| UTC | phase | file | note |\n|---|---|---|---|\n", encoding="utf-8")
    stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M")
    with p.open("a", encoding="utf-8") as f:
        f.write("| %s | %s | %s | applied by tools/apply_walk_v68.py |\n" % (stamp, phase.upper(), name))

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--phase", required=True, choices=sorted(MARK))
    ap.add_argument("--file", default="Main.lua")
    ap.add_argument("--check", action="store_true", help="dry run, no write")
    a = ap.parse_args()
    if a.phase not in PHASES:
        print("[TODO] phase %s not implemented yet (see docs/PLAN-v6.8-WALK.md)" % a.phase)
        return 0
    path = pathlib.Path(a.file)
    if not path.exists():
        print("[FAIL] file not found: %s" % path)
        return 1
    src = path.read_text(encoding="utf-8").replace("\r\n", "\n")
    if MARK[a.phase] in src:
        print("[SKIP] %s already applied to %s" % (a.phase.upper(), path.name))
        return 0
    try:
        out = PHASES[a.phase](src)
    except ValueError as e:
        print(str(e))
        return 1
    if MARK[a.phase] not in out or len(out) <= len(src):
        print("[FAIL] sanity check failed")
        return 1
    print("[OK] %s: %d -> %d chars, %d anchors patched" % (a.phase.upper(), len(src), len(out), out.count(MARK[a.phase])))
    if a.check:
        print("[CHECK] dry run, nothing written")
        return 0
    bak = path.with_suffix(path.suffix + ".bak")
    if not bak.exists():
        bak.write_text(src, encoding="utf-8")
    path.write_text(out, encoding="utf-8", newline="\n")
    handoff(path.parent, a.phase, path.name, a.check)
    print("[WRITE] %s (+ backup %s)" % (path, bak.name))
    return 0

if __name__ == "__main__":
    sys.exit(main())
