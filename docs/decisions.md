# LaraOCI: Decisions

Reasons behind `docs/spec.md` v3. D1 to D47 keep the numbers they had in the retired project. The original text is not published. D48 onwards are new.

Evidence dates: **2026-08** is the retired implementation. **2026-12** is throwaway container tests on 2026-12-17, amd64 only.

---

## New in v3

### D48: Configuration is static, not rendered at start
**Replaces** the `envsubst` templates.
**Why:** the entrypoint runs as `laravel`, so rendered files had to be writable by the app. A compromised app could add `auto_prepend_file` and survive a PHP restart. It also ruled out a read-only root filesystem.
**Evidence (2026-12):** on PHP 8.3.37, `${VAR:-default}` expands in `php.ini` and in FPM pool files, as UID 1000 with `--read-only`. FPM starts and an invalid value stops it. A set-but-empty variable does not fall back to the default, so the entrypoint checks for that.

### D49: The compiler is removed and `runtime` is flattened
**Replaces** D40, which kept the compiler.
**Why:** D40 claimed that purging would save 87 MB on each image. That is disk space, not download size: the compiler sits in an upstream layer, and deleting it later only hides it.
**Evidence (2026-12):** 235.0 MB kept, 235.4 MB purged, 200.3 MB purged and flattened. `gcc-14`, `cpp-14` and `binutils` survived that purge because the extension installer marks them as manually installed. Purging them by name gives 148.3 MB.
**Also gained:** no `linux-libc-dev`, so kernel-header CVEs stop blocking releases.
**Cost:** one large layer, downloaded in full on every update. Upstream image config must be restated. Adding an extension needs the compiler back for one step (D59).
**Rejected:** purging without flattening. It quiets scanners but saves no download.

### D50: The ImageMagick policy is an allowlist
**Replaces** the denylist in D13.
**Why:** the denylist left every format nobody had thought of enabled, including EXR, DjVu and RAW decoders that the installer pulls in. ImageMagick registers 271 formats; Laravel apps need a handful.
**Evidence (2026-12):** see §6.2 of the spec.
**Cost:** SVG, HEIC, TIFF and BMP need an override.

### D51: Preload is passed on the command line
**Replaces** the separate ini file in D22. The rule is the same: only FPM by default.
**Why:** an ini file applies to every PHP process in the container, including `docker exec`, and had to be written at start.
**Evidence (2026-12):** with `php-fpm -d opcache.preload=...`, FPM preloaded. A `php` child process and a `docker exec` one did not.

### D52: `queue:work` runs without `--rest`
**Why:** `Worker::daemon()` sleeps for that time after every job. At 0.1 s that is a hard cap below 10 jobs per second per worker, which nobody asked for. Checked in Laravel 13.1.1.

### D53: The scheduler uses `schedule:work` (D10 stands)
**Why:** an earlier v3 draft replaced it with our own loop, because a test showed running tasks being killed. That test image had no `pcntl`, and the source checked was Laravel 13.1.1. Laravel 13.18 added signal handling to `schedule:work`, and with `pcntl` it finishes running tasks.
**Evidence (2026-12):** Laravel 13.48 stopped 4 s into a 12 s task: task finished, 8 s, exit code 0.
**Cost:** Laravel 12 and 13.0 to 13.17 still lose running tasks. Documented, not worked around.

### D54: Weekly rebuilds use a relative gate, per PHP version
**Narrows** D38, which still applies to releases.
**Why:** the release gate compares against perfect. For a rebuild the alternative is not a perfect image but last week's image. Blocking on one remaining CVE holds back every other fix. Making all 36 legs pass together also let one broken PHP version block the others.

### D55: A PHP version waits for the full extension set
**Why:** 8.6.0 is out, but the installer does not list `redis` for it (2026-12-17). Different extensions per version would break the idea that only the tag changes.

### D56: Community project, all six images in v1
**Decided by Vasileios, 2026-12-17.** He wants to build it out of interest and offer it to the community.
**Rejected:** starting with `fpm`, `cli` and `builder` only.

### D57: Application code is owned by root
**Decided by Vasileios, 2026-12-17.** Only `storage/` and `bootstrap/cache/` belong to `laravel`.
**Why:** the same reason as D48. A compromised app must not be able to rewrite itself.
**Evidence (2026-12):** Laravel 13 serves a page and caches config, routes and views, also with a read-only root filesystem.

### D58: The images do not run Artisan at start
**Decided by Vasileios, 2026-12-17.** Caching is documented, not automatic, so nothing unexpected happens at startup.

### D59: `runtime` ships `laraoci-add-extension`
**Why:** the obvious Dockerfile recipe leaves most of the compiler behind. With it, adding `imagick` grew a test image from 118 to 232 MB. With the script, `runtime` grows from 93 to 118 MB.
**Cost:** about 45 lines of shell to own.

### D60: `:latest` is PHP 8.5
**Decided by Vasileios, 2026-12-17.** Active support for 8.4 ends on 2026-12-31.

### D61: `imagick` is opt-in
**Decided by Vasileios, 2026-12-17. Replaces** D13, which built it in.
**Why:** it was the largest source of vulnerabilities in the image, GD already covers the five formats our policy allows, and it was one of two extensions holding back PHP 8.6.
**Evidence (2026-12):** 117.9 MB and 167 packages without it, 148.3 MB and 232 packages with it. Added later by script: 154.7 MB.
**Cost:** apps that use `Imagick` need a few extra Dockerfile lines, a slower build, and their own rebuilds for ImageMagick fixes.

### D62: The base image is pinned in `images.yml`
**Why:** the digest decides what is in the image, so it belongs in the one file that drives the build. The full version, such as `8.5.13`, is also needed for the `PHP_VERSION` variable, the labels and the patch tags in §7.
**Cost:** three lines to update for each round of PHP releases, until Renovate does it.

### D63: Packages are kept by rule, not removed by name
**Replaces** the list of compiler packages in D49.
**Why:** names like `gcc-14-x86-64-linux-gnu` differ between amd64 and arm64 and change with every Debian release. A forgotten name ships a compiler. The rule is the one upstream's own Dockerfile uses: keep what was installed on purpose and what `ldd` finds under `/usr/local`.
**Evidence (2026-12):** 134 packages and 92.8 MB on PHP 8.5. The list of names gave 167 packages and 117.9 MB on PHP 8.4.
**Cost:** a library that PHP loads without linking to it has to be named in the script.

### D64: No setuid or setgid programs
**Decided by Vasileios, 2026-12-17.**
**Why:** Debian ships 11 of them, such as `su`, `mount` and `passwd`. A bug in one is a way from `laravel` to root, and no Laravel workload needs them.
**Limit:** the bits come back if a user's own image installs or upgrades a package that has them.

### D65: The application folder belongs to root too
**Extends** D57.
**Why:** the first example only gave `storage/` and `bootstrap/cache/` to `laravel` and left `/var/www/html` itself with it. Whoever owns a folder can replace the files in it.
**Evidence (2026-12):** with that example, `laravel` deleted `artisan` and put its own file there, which then ran. With `chown root:root .` both are refused.

### D66: The example is a set of files that CI builds
**Replaces** the code blocks in the spec.
**Why:** users copy files, and a test that builds the same files cannot drift from them.

### D67: The entrypoint also sets `opcache.preload_user`
**Extends** D51.
**Why:** the pool file supports `--user 0`, and PHP refuses to preload as root without a user to switch to. As `laravel` the setting does nothing.
**Evidence (2026-12):** FPM as root with only `opcache.preload` stopped at once: `"opcache.preload" requires "opcache.preload_user" when running under uid 0`. With both flags it started and served.

### D68: Worker smoke tests use Redis and jobs that wait in a loop
**Why:** Redis needs no migration, so the workers run unchanged on a read-only filesystem and on empty mounts. The loop is because a signal cuts PHP's `sleep()` short.
**Evidence (2026-12):** a 6 s job that called `sleep()` was stopped after 1 s and still reported `DONE`. A test built on `sleep()` would pass even if the worker killed every job.

### D69: A release starts with a version tag, and stays below 1.0 until M5
**Decided by Vasileios, 2026-12-22.** Pushing `vX.Y.Z` on `main` publishes. The first release is `v0.1.0`.
**Why:** a tag gives SemVer (§12) a home in GitHub Releases, and it matches how he releases his other projects. Weekly rebuilds are part of what the images promise, and they arrive in M5, so `v1.0.0` waits for them.
**Rejected:** a manual run from `main`, which keeps the version only in a changelog; `v1.0.0` first.

### D70: Children build from their parent's digest
**Replaces** D35.
**Why:** with the dated tag, the parent had to be tagged before its children were built, so a failure in a later wave left a half release under a dated tag. A digest needs no tag and cannot move. Each child leg uses the digest that its parent's leg pushed on the same platform.
**Evidence (2026-12-22):** with buildx 0.39.1 and a local registry, a parent pushed by digest with SBOM and provenance, and a child built `FROM parent@digest`, both untagged.

### D71: What is published is what was tested
**Why:** building once to test and again to push gives two builds that might differ. Each leg pushes by digest first, then pulls that digest, tags it as the local image, and runs the unchanged structure tests and size check. The smoke tests pull the same digests. Nothing is tagged until every leg, scan and smoke test has passed, and no dated tag of the release may exist beforehand.

### D72: Rehearsals publish to their own namespace, chosen by the ref
**Decided by Vasileios, 2026-12-22.** A manual run on a branch publishes everything to `ghcr.io/laraoci/rehearsal/<image>`, signed and verified. A run on a `v*` tag publishes to `ghcr.io/laraoci`; a manual run on such a tag re-runs that release.
**Why:** arm64, the multi-arch merge, attestations and keyless signing never run in pull requests. The namespace follows the git ref, never an input, so a rehearsal cannot write to the real packages.
**Rejected:** a rehearsal that pushes nothing, leaving signing untested until release day.

### D73: `builder` ships with expiring exceptions for npm's own `tar`
**Decided by Vasileios, 2026-12-22.** `.trivyignore.yaml` lists 22 HIGH findings in `usr/local/lib/node_modules/npm/node_modules/tar` until 2027-02-28.
**Why:** most are fixed only in `tar` 8. No npm release has it: npm 11.21.3, in Node 26.15.0 and 26.15.1, and npm 12.2.3 both need `tar ^7.5.22`. `builder` runs only in build stages. The production images had no fixable CRITICAL or HIGH on 2026-12-22.
**Evidence (2026-12-22):** with `tar` 8.1.12 copied into npm 11.21.3, `npm install bcrypt@6` exits 1 with no usable error. Trivy 0.77.0 applies an entry only to its path, and stops applying it after `expired_at`.
**Rejected:** a first release without `builder`, which the README example needs.

### D74: Releases build without a cache
**Why:** a release is rare, a clean build is easier to trust, and a cache shared between refs is a way to poison a tagged build. M5 decides whether weekly rebuilds use one.

### D75: Who responds to a blocked rebuild
**Decided by Vasileios, 2026-12-22,** answering §14: he does, within 7 days. A blocked rebuild publishes nothing, so users keep the last good image meanwhile.

### D76: A failed release that needs a code fix skips its number
**Decided by Vasileios, 2026-12-22.** `v*` tags are never moved or deleted. If a gate fails and the fix needs a new commit, the fix is released as the next patch version. The failed tag stays, with no GitHub Release and no images. A failure that needs no code change is run again on the same tag.

---

## Kept from the retired project

| ID | Decision | Reason |
|---|---|---|
| D1 | `fpm` descends from `runtime` | It is a sibling of `cli`, not a worker |
| D2 | `runtime` is published | Users extend it instead of forking |
| D3 | `builder` ships in v1, on both architectures | Native ARM runners exist, and Apple Silicon users build locally |
| D4 | `queue` and `scheduler` are `cli` plus a `CMD` | Almost free |
| D5 | One Debian release, trixie | One set of package CVEs, one ImageMagick version |
| D6, D7 | Composer and Node only in `builder` | Smaller attack surface in production |
| D8 | UID and GID 1000 everywhere | Shared `storage/` volumes |
| D9 | `tini` in every image | Signal forwarding and zombie cleanup |
| D10 | `schedule:work`, not cron | One foreground process that logs to stdout. See D53. |
| D11 | JIT off | No gain for typical Laravel work |
| D12 | `install-php-extensions` | Much less to maintain than custom builds |
| D14 | Preload script shipped, off by default | Useful for FPM, too fragile to force |
| D16 | FrankenPHP is the first later variant, on its own base | It is a SAPI, but cannot descend from `runtime` |
| D17 | Size budgets in CI | Makes the size claim testable |
| D18 | `runtime` uses the upstream `-fpm` variant | It has both binaries. FPM cannot be added to a `-cli` image without recompiling PHP. |
| D19 | Extension installer pinned by digest | It decides the whole extension layer |
| D20 | Our entrypoint chains upstream's | Nothing to reimplement |
| D21 | No `procps` | One process per container. Use `kubectl debug`. |
| D23 | `LARAOCI_DEFAULT_BINARY` | Upstream's script treats `-x` as a `php-fpm` argument on every image |
| D24 | Static tests where possible, smoke tests where needed | `clear_env` is checked both ways on purpose |
| D25 | `builder` returns to `laravel` before its `ENV` | Cache mounts must be writable by the user that runs |
| D27 | PR jobs build their own parent chain | Unpublished parents exist in no registry |
| D29 | `queue` sets `LARAOCI_PRELOAD_FORCE=1` | Does nothing until a script is named |
| D30 | The preload script lives in `runtime` | One copy for `fpm` and `queue` |
| D31 | Scheduler test window is 60 s, anchored to a minute | A 70 s window can see two correct runs. |
| D32 | Preload logs with `error_log()` | `STDERR` does not exist during preload, and the error stops FPM |
| D33 | `/Console/` is not preloaded | Its Symfony parents are outside the path list |
| D34 | One platform per leg, pushed by digest | Both architectures are tested on real hardware. Merge with `imagetools create`, which keeps attestations. |
| D36 | Date and suffix computed once per release | Otherwise images in one release get different tags |
| D37 | Trivy and cosign fetched by checksum | `trivy-action` tags were hijacked in March 2026 |
| D38 | Releases block on any fixable CRITICAL or HIGH | No exemption for the base image. Ignore entries carry an expiry date. |
| D39 | Size measured with `docker save \| gzip` | Budgets and checks must use the same tool |
| D41, D44 | Weekly rebuild sets `REBUILD_STAMP` | Otherwise the cache returns last week's packages |
| D42 | `builder` may upgrade npm in place | npm's bundled packages had a CRITICAL the Node pin could not fix. Check whether it is still needed. |
| D43 | `apt-get -y upgrade` in `runtime` | Nothing else moves packages already in the base |
| D45 | Rebuilds move rolling tags, set by an explicit input | A scheduled run has no tag to infer it from |
| D46 | One reusable issue for rebuild problems | A new issue every week stops being read |
| D47 | Docs site generated from `images.yml` by a script | Version facts cannot drift |

## Changed or dropped

| ID | Was | Now |
|---|---|---|
| D13 | `imagick` in every image | Opt-in (D61). Ghostscript is still purged when it is added. |
| D26 | `builder` keeps the ImageMagick policy | Applies only when `imagick` is added |
| D15 | 8.3, 8.4 and 8.5 | Same versions, plus the rule in D55 |
| D22 | Preload written to an ini file | Command line (D51) |
| D28 | Base labels wrong until M4 | Gone. Labels are correct from the first release. |
| D35 | Children use the parent's dated tag | Children use the parent's digest (D70) |
| D40 | Keep the compiler, suppress its CVEs | Compiler removed (D49) |
