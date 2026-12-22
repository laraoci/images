# LaraOCI: Runbook

Operating steps. The rules behind them are in `spec.md` §7 to §9 and `decisions.md`.

## Rehearse a release

A manual run of the release workflow on a branch publishes everything to `ghcr.io/laraoci/rehearsal/<image>`: built, tested, scanned, signed and verified (D72).

```bash
gh workflow run release.yml --ref main
gh run watch "$(gh run list --workflow release.yml --limit 1 --json databaseId --jq '.[0].databaseId')"
```

To rehearse a fix before it is merged, use its branch: `--ref <branch>`. The workflow file must already be on `main`.

Check the result:

```bash
cosign verify ghcr.io/laraoci/rehearsal/fpm:8.5 \
  --certificate-identity-regexp '^https://github\.com/laraoci/images/\.github/workflows/release\.yml@refs/heads/main$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
docker buildx imagetools inspect ghcr.io/laraoci/rehearsal/fpm:8.5
```

## Release

1. Rehearse the commit you want to release, and let it pass.
2. On the same day, tag that commit and push the tag. The tag must be on `main`:

   ```bash
   git tag -s v0.1.0 <commit> -m v0.1.0 && git push origin v0.1.0
   ```

3. Watch the run. When it passes, verify with the command in the README, then write the release notes:

   ```bash
   gh release create v0.1.0 --verify-tag --title v0.1.0 --notes-file <notes file>
   ```

## When a release fails

`v*` tags are never moved or deleted (D76).

- **Nothing was tagged yet** (a build, test, scan or smoke job failed):
  - If a re-run can fix it, such as a runner problem or a download that timed out, start a new run on the same tag: `gh workflow run release.yml --ref v0.1.0`.
  - The first release of a new image can fail with `failed to push ghcr.io/laraoci/<image>: denied`. GHCR is still creating the package when the first leg pushes to it, and the legs that push a few seconds later succeed. This is a re-run case. It happened to `queue` in the first `v0.1.0` run.
  - If it needs a code change, merge the fix, rehearse it, and release it as the next patch version, such as `v0.1.1`. The failed tag stays, without a GitHub Release.
- **`publish` failed after some dated tags were made:** start a new run on the same tag, as above. It computes the next date suffix (`-2`), so no dated tag is reused, and it moves the rolling tags only when everything is signed. The dated tags of the failed run stay and are never rolled to.
- Do not use "Re-run failed jobs" once `publish` has started. It reuses the old date, and `publish` stops because its dated tags exist.

## A fixable finding blocks the release

The gate blocks any CRITICAL or HIGH finding with a fix available (D38). The scan job's summary names each one, and its `scan-reports` artifact has the details.

1. Prefer the fix: update the pin that brings the package in (base image, Node, Composer or the extension installer) and rehearse.
2. If no fixed release exists, add an entry to `.trivyignore.yaml`: the ID, the path of the package, an `expired_at` date at most three months ahead, and why. Record the reason in `decisions.md`.

## When an exception expires

On its `expired_at` date, an entry stops applying and the gate blocks again.

1. Check whether a fixed version exists. For D73, run `npm view npm@latest dependencies.tar`; a fix needs `tar` 8, and then a Node image that bundles that npm.
2. If it does: update the pin, remove the entries and rehearse.
3. If not: move `expired_at` up to three months ahead, and say so in the decision entry.

## Packages

Packages are linked to `laraoci/images` when the workflow first pushes them. Check their visibility after the first push of a new package:

```bash
gh auth refresh -h github.com -s read:packages
gh api orgs/laraoci/packages/container/fpm --jq '.visibility, .repository.full_name'
```

Make a package public in its settings: `https://github.com/orgs/laraoci/packages/container/<name>/settings`, "Change visibility".

Remove the rehearsal packages when they are no longer needed:

```bash
gh auth refresh -h github.com -s read:packages,delete:packages
for name in runtime cli fpm builder queue scheduler; do gh api -X DELETE "orgs/laraoci/packages/container/rehearsal%2F$name"; done
```
