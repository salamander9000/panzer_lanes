# data_snapshot

A frozen copy of `data/` taken at commit 62d5982 (after the progression overhaul data flip: the new format with hull steps, XP + fee
gun lines, rounds, and no kits, no engines and no tier timers) for GUT **rule tests**
(`EconomyTestUtil.snapshot_db()` / `snapshot_edited_db()` / `snapshot_edited_load()`). A rule test (bounty formula, wave gold
split, price check, ...) pins numbers; those numbers come from here, so tuning `data/` never breaks it.

Kept in step with the **schema** (a new required key or a renamed key lands here as well, by hand), **not with the tuning**:
never refresh it from retuned data. It replaced the pre-overhaul copy (80c16f0, with kits, engines and tier timers) in the task
`cleanup-old-paths`. `tools/validate_data.sh tests/fixtures/data_snapshot` must stay green. Tests that pin the live
files on purpose (ids, structure, relations) use `EconomyTestUtil.load_db()` and carry a `# live data on purpose: <why>` comment.
