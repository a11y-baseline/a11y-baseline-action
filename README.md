# A11y Baseline for WordPress

A GitHub Action that checks a WordPress theme or plugin for accessibility issues on every push and pull request. It fails only on **new** issues: the ones already listed in your committed baseline file are reported, but they don't break the build.

On each run, the Action:
- starts a throwaway WordPress site (SQLite, PHP built-in server) with your theme or plugin;
- scans the home page and the latest posts and pages, or the pages you list;
- reports each new issue as an annotation on the changed code, with a summary in the job;
- writes JUnit, SARIF and a white-label HTML report, and uploads them as a workflow artifact.

This Action requires an A11y Baseline Pro license key ($99/year, see [a11y-baseline.edevsh.com](https://a11y-baseline.edevsh.com)). The checks themselves come from the free [A11y Baseline](https://github.com/a11y-baseline/a11y-baseline) plugin, which you can also run in any other CI with WP-CLI.

## Usage

1. Add your license key as a repository secret named `A11Y_BASELINE_LICENSE` (Settings → Secrets and variables → Actions).
2. Create the baseline once on a WordPress site with the free plugin installed, and commit the file:
   ```bash
   # until the plugin is listed on wordpress.org, install it from GitHub
   git clone https://github.com/a11y-baseline/a11y-baseline.git wp-content/plugins/a11y-baseline
   wp plugin activate a11y-baseline

   wp a11y scan --baseline=a11y-baseline.json --update-baseline
   git add a11y-baseline.json && git commit -m "Accessibility baseline"
   ```
   You can skip this step: without a baseline, every issue counts as new.
3. Add `.github/workflows/a11y.yml`:

```yaml
name: Accessibility

on:
  pull_request:
  push:
    branches: [main]

jobs:
  a11y:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: a11y-baseline/a11y-baseline-action@v1
        with:
          license-key: ${{ secrets.A11Y_BASELINE_LICENSE }}
          project-type: theme   # or plugin
```

When you fix old issues, run the `--update-baseline` command again and commit the smaller file. A [sample HTML report](https://a11y-baseline.edevsh.com/#report) is on the website.

### Inputs

| Input | Default | What it does |
| --- | --- | --- |
| `license-key` | (required) | Your A11y Baseline Pro license key. Pass it from a secret. |
| `project-type` | `theme` | `theme`, `plugin` or `none` |
| `project-path` | `.` | Path of the theme or plugin |
| `baseline` | `a11y-baseline.json` | Baseline file. Issues listed in it are ignored. |
| `pages` | (empty) | Paths or URLs to scan, separated by commas or new lines. Empty scans the home page and the latest posts and pages. |
| `content` | (empty) | A WXR export to import as test content |
| `skip` | (empty) | Comma-separated rule ids to leave out |
| `fail-on-new` | `true` | Fail the step when there are new issues |
| `junit`, `sarif`, `html` | `a11y-junit.xml`, `a11y.sarif`, `a11y-report.html` | Report paths. An empty value writes no report. |
| `branding` | (empty) | JSON file with `{"name", "client", "logo", "color", "url"}` for the HTML report |
| `artifact` | `true` | Upload the reports as the `a11y-baseline-reports` artifact |
| `upload-sarif` | `false` | Send the SARIF report to GitHub code scanning. Needs `security-events: write`, and GitHub Code Security on private repositories. |
| `php-version` | `8.3` | PHP version for the test site |
| `free-version`, `pro-version` | `latest` | Pin the plugin versions |

### Outputs

`exit-code`:
- `0`: no new issues;
- `1`: new issues;
- `2`: the scan could not run.

The other outputs are `sarif`, `junit` and `html`: the paths of the reports.

## License key

At the start of each run, the Action downloads the Pro add-on from `dl.edevsh.com` with your key. The key is masked in the logs and is never stored.

- **Rejected key** (expired, disabled or wrong): the step fails and says why.
- **License server unreachable:** the run continues with the free plugin only. Issues appear in the log as a table, but no Pro reports are written, and the job summary says so. An outage on our side never blocks your pipeline.

## Versions

- `@v1` follows the latest 1.x release.
- To pin an exact version, use a tag such as `@v1.0.0`. You can also pin to a commit SHA.

## Development

```bash
tests/fetch-plugins.test.sh
tests/scan.test.sh
```

The end-to-end job in `.github/workflows/test.yml` needs a Dodo Payments test-mode key in the `DODO_TEST_LICENSE_KEY` secret.

License: GPL-2.0-or-later.
