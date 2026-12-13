# garage fixtures

`playground.json`: a frozen copy of `data/garage/playground.json` for the rule tests of `ModularPlayground`
(`tests/sim/test_modular_playground.gd`), so a retune of the live numbers does not break them. A schema change (new required
key) updates both; a retune updates neither. The live file is checked by `tools/validate_data.sh` and by one content test.
