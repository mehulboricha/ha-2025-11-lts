## Summary

<!-- Briefly describe what this PR adds or fixes. -->

## Related Issue / Upstream Reference

<!-- Link to the issue, CVE advisory, or upstream Home Assistant Core PR/commit. -->

## Checklist

- [ ] Patch is idempotent (exit code `10` when already applied) and honors `HA_LTS_DRY_RUN=1`
- [ ] Core Python edits use `patches/_patch_utils.py` (`py_compile` + `.ha-lts.bak` rollback)
- [ ] Added/updated a real PoC or functional check in `tests/verify.py`
- [ ] Updated `README.md`, `CHANGELOG.md`, and `AGENTS.md`
