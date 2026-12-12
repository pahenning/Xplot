# Xplot development

- Start from the latest `develop` and target pull requests at `develop`.
  Keep source changes out of `main`, `develop-dist` and `develop-released`.
  The existing distribution workflow manages generated update files.
- Read the affected modules and regression tests before editing. Preserve
  existing tests and API compatibility. Add focused regression cases for
  fixes and new behavior. Keep www/xplot/themes.yaml as the sole shipped theme file.
- Install the test dependencies listed in README.md. Run `bash tools/test.sh`
  before and after changes. Record the baseline, final totals and any failures.
  Investigate failures separately. Do not mask failures or change production
  behavior solely to satisfy tests.
- Put new TAP tests in `lib/Xplot/tests/test*.pl` with Test::More and a plan
  or done_testing. The runner discovers these automatically. Keep the two
  standalone exit-status scripts in the full run. Demo scripts generate
  examples and are separate from the regression suite.
- Keep CI and local execution on the same runner. When changing dependencies
  or discovery, update the workflow and README together. Check the GitHub
  Actions result for the latest PR commit before reporting CI success.
