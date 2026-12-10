# Development

## Tests

`bash tests/run.sh` runs every `tests/test_*.sh`, or the files it is given. `test_cleanup.sh` stops real processes, so
it is skipped, named or not, unless `OH_CLEANUP_TEST=1` is set: the owner runs it, watching.

Before asking for review, run `tests/test_names.sh` together with the tests of the area you changed. It reads every file in
`bin/`, `.opencode/plugins/`, `.opencode/skills/` and `tests/` for a folder, path or command name spelled outside its constants, so a change that passes its
own test file can still fail it.

The server plugin compiles clean with `npx tsc --noEmit` in `.opencode/plugins/openhouse`.

## Evals

There are no evals in this release. What the plugin does is pinned by the test files only.
