# TJHUNT — WALK CORE v6.8

Repository setup for the staged WALK CORE upgrade from v6.7 to v6.8.

## Current status

- P1–P6 workflow definition: staged in `.github/workflows/apply-walk-v68.yml`.
- Implementation files under `tools/`: pending verified source.
- `NEWTJ-HUNT-MODE.lua`: upload the exact `NEWTJ-HUNT-MODE-v6.7-FIXED.txt` source as this filename; do not edit its contents before patching.

## Safety

Run P1 with `dry_run=true` first. Do not run a write/commit execution until the patch implementation has been reviewed and the dry run passes.

See `docs/PLAN-v6.8-WALK.md` for phase scope and constraints.
