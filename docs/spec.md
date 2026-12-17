# LaraOCI: Specification

**Status:** Draft v3, 2026-12-17. Restart from scratch. No image is published yet.
**Companion:** `docs/decisions.md` holds the decisions, the reasons and the evidence. IDs like D13 point there.
**History:** `docs/archive/spec-v2-retired.md` is the spec of the first, retired implementation (July to August 2026). Figures marked *(2026-08)* were measured there. Figures marked *(2026-12)* come from throwaway tests for this draft.

---

## 1. Purpose

LaraOCI publishes OCI images that run Laravel applications in production: web (PHP-FPM), queue workers, the scheduler, and one-off Artisan commands. A matching `builder` image produces the application's `vendor/` and frontend assets.

It is a community open-source project, built out of interest. It has no revenue goal.

**The contract:** you bring your code and `vendor/`. The images bring a correct PHP runtime, correct signal handling, correct logging, and a maintained security posture.

### 1.1 Why this exists next to serversideup/php

`serversideup/php` is the default choice in this space: about 2,570 GitHub stars and 8.7M Docker Hub pulls. Checked on 2026-12-17, it already has:

- PHP 8.2 to 8.6, Debian and Alpine, amd64 and arm64
- Nginx, Apache and FrankenPHP variants
- weekly rebuilds and an hourly check for new PHP patches
- cosign signatures, SPDX SBOMs and SLSA provenance
- a non-root user, health checks and settings from environment variables

So signing, SBOMs and weekly rebuilds are the entry ticket here, not a reason to switch. LaraOCI must not compete on breadth.

**Proposed position (open, see §15):** the smallest-privilege Laravel runtime.

| Property | LaraOCI | serversideup/php |
|---|---|---|
| Composer and extension installer in production images | No, `builder` only | Yes, both included |
| C compiler in production images | No | Yes, `gcc` and `make` |
| PHP and FPM config the app user can change | None | Three files, including `php-fpm.conf` |
| `imagick`, when added | Web formats only, no Ghostscript | No policy added: SVG and PostScript are read, Ghostscript is installed |
| Compressed size of `fpm` | About 118 MB (PHP 8.4 test build) | 187 MB (PHP 8.5) |

Checked on 2026-12-17 against `serversideup/php:8.5-fpm`. The LaraOCI column is the design target until the images exist. **No difference:** both run with a read-only root filesystem, both leave `imagick` out by default, and both let the scheduler finish running tasks on current Laravel. The README turns this into an honest guide: who should use LaraOCI, and who is better served by serversideup/php.

### 1.2 Non-goals

- Web server configuration, TLS, databases, Redis, secrets, or Supervisor
- A replacement for Compose, Kubernetes or a deployment platform
- Every PHP extension
- PDF and PostScript rasterisation, which needs Ghostscript
- Bit-for-bit reproducible builds. The claim is immutability and verifiability.

---

## 2. Principles

1. **Production first.** Nothing is in a production image unless a production Laravel workload needs it.
2. **The app cannot change its own runtime.** PHP, FPM and ImageMagick configuration is owned by root and read-only to the app user.
3. **One shared layer.** Every image descends from `runtime`.
4. **One source of truth.** `config/images.yml` drives the build matrix, labels and docs.
5. **Claims are tested.** Every example and guarantee in this spec has a test in §10.

---

## 3. Image catalog

```
php:X.Y-fpm-trixie          official upstream, pinned by digest
        |
        v   extensions, config, compiler removed, flattened to one layer
laraoci/runtime
        |
        +-- laraoci/cli
        |       +-- laraoci/queue
        |       +-- laraoci/scheduler
        +-- laraoci/fpm
        +-- laraoci/builder
```

| Image | Parent | Purpose | Adds to its parent |
|---|---|---|---|
| `runtime` | upstream | Shared layer, published so users can extend it | Extensions, user, config, entrypoint |
| `cli` | `runtime` | Artisan commands, migrations | `ENV`, `CMD` |
| `fpm` | `runtime` | PHP-FPM behind any web server | Pool file, health check |
| `builder` | `runtime` | Composer, Node and compilers for build stages | Build tools. Not for production. |
| `queue` | `cli` | Queue worker | `CMD` |
| `scheduler` | `cli` | Laravel scheduler | `CMD` |

`runtime` uses the upstream `-fpm` variant because it contains both the `php` and `php-fpm` binaries (D18).

After v1, FrankenPHP comes first. It needs its own design note because it cannot descend from `runtime` (D16).

---

## 4. Versions and configuration file

| PHP | Status at launch |
|---|---|
| 8.3, 8.4, 8.5 | Supported |
| 8.6 | Waiting. 8.6.0 is released, but `install-php-extensions` does not list `redis` for it yet (checked 2026-12-17). |

**Rule for adding a version:** every extension in the core set installs and passes the tests. No per-version extension sets.

All images use Debian trixie (D5).

```yaml
version: 1

defaults:
  registry: ghcr.io/laraoci
  user: { name: laravel, uid: 1000, gid: 1000 }
  workdir: /var/www/html
  debian: trixie
  platforms: [linux/amd64, linux/arm64]

php:
  "8.3": { status: supported }
  "8.4": { status: supported }
  "8.5": { status: supported, default: true }

extensions:
  core: [bcmath, exif, gd, intl, opcache, pcntl,
         pdo_mysql, pdo_pgsql, redis, sockets, zip]

# Compressed MB. null = not measured yet.
size_budgets:
  runtime: null
  cli: null
  fpm: null
  builder: null
  queue: null
  scheduler: null

images:
  runtime:   { dockerfile: images/runtime/Dockerfile }
  cli:       { parent: runtime }
  fpm:       { parent: runtime, exposes: [9000] }
  builder:   { parent: runtime }
  queue:     { parent: cli }
  scheduler: { parent: cli }
```

Schema rules:

- `status` is `supported` or `deprecated`. A deprecated version also needs `deprecated_on`, the date its rolling tag froze.
- Exactly one version has `default: true`. It backs `:latest`.
- `php.<version>.debian` overrides the default during a Debian migration. Normally unset.
- `parent` defines build order. CI sorts it.
- A `null` budget is allowed only until the milestone that first builds the image ends. From then on CI fails without a number.
- Budget formula: largest measured size across PHP versions, plus 10%, rounded up to 5 MB. Measure with `docker save | gzip`, always the same tool.

The matrix is 3 PHP versions x 6 images x 2 architectures = 36 build legs.

---

## 5. Runtime contract

This is the public API. Breaking it is a major version.

### 5.1 Filesystem and identity

| Property | Value |
|---|---|
| User and group | `laravel`, 1000:1000, in every image |
| Working directory | `/var/www/html` |
| Paths the app may write | `storage/`, `bootstrap/cache/`, `/tmp` |
| PHP, FPM and ImageMagick config | Owned by root, not writable by `laravel` |
| Init | `tini` is PID 1 |

**Read-only root filesystem is supported.** The container needs writable mounts only for the three paths above.

### 5.2 Configuration from environment variables

Config files are static and baked into the image. PHP expands the variables itself when it reads them:

```ini
memory_limit = ${PHP_MEMORY_LIMIT:-256M}
```

Nothing is rendered at start, so nothing needs to be writable (D48). This syntax works in both `php.ini` and FPM pool files on PHP 8.3, our oldest version *(2026-12)*.

**Empty is not the same as unset.** With `PHP_MEMORY_LIMIT=` PHP does not use the default. It warns and falls back to its own 128M *(2026-12)*. The entrypoint therefore refuses to start if a variable in this table is set but empty.

| Variable | Default | Images |
|---|---|---|
| `PHP_MEMORY_LIMIT` | `256M`, or `512M` on cli, queue, scheduler, builder | all |
| `PHP_MAX_EXECUTION_TIME` | `30`. The PHP CLI always uses `0`. | all |
| `PHP_UPLOAD_MAX_FILESIZE` | `16M` | all |
| `PHP_POST_MAX_SIZE` | `16M` | all |
| `PHP_OPCACHE_ENABLE` | `1` | all |
| `PHP_OPCACHE_VALIDATE_TIMESTAMPS` | `0` | all |
| `PHP_OPCACHE_MEMORY_CONSUMPTION` | `192` | all |
| `PHP_OPCACHE_MAX_ACCELERATED_FILES` | `20000` | all |
| `PHP_FPM_PM` | `dynamic` | fpm |
| `PHP_FPM_MAX_CHILDREN` | `20` | fpm |
| `PHP_FPM_START_SERVERS` | `4` | fpm |
| `PHP_FPM_MIN_SPARE_SERVERS` | `2` | fpm |
| `PHP_FPM_MAX_SPARE_SERVERS` | `6` | fpm |
| `PHP_FPM_MAX_REQUESTS` | `500` | fpm |
| `PHP_FPM_PROCESS_CONTROL_TIMEOUT` | `10s` | fpm |
| `MAGICK_THREAD_LIMIT` | `1` | all |
| `MAGICK_TMPDIR` | `/tmp` | all |
| `COMPOSER_HOME` | `/home/laravel/.composer` | builder |
| `NPM_CONFIG_CACHE` | `/home/laravel/.npm` | builder |

These may be unset, and are covered in §6.6: `PHP_OPCACHE_PRELOAD`, `LARAOCI_PRELOAD_FORCE`, `LARAOCI_PRELOAD_ROOT`, `LARAOCI_PRELOAD_PATHS`, `LARAOCI_PRELOAD_IGNORE`.

`LARAOCI_DEFAULT_BINARY` is an internal signal, not a setting (§5.4).

A consumer who needs a setting outside this list adds their own `.ini` file that sorts after `90-laraoci.ini`.

### 5.3 PHP baseline

Fixed values, next to the variables in §5.2:

```ini
expose_php = Off
display_errors = Off
display_startup_errors = Off
log_errors = On
error_log = /proc/self/fd/2
date.timezone = UTC
realpath_cache_size = 4096K
realpath_cache_ttl = 600
opcache.enable_cli = 1
opcache.revalidate_freq = 0
opcache.interned_strings_buffer = 16
opcache.jit = disable
```

- `validate_timestamps = 0` means a code change needs a new container. Say this loudly in the docs for anyone who bind-mounts source.
- `disable_functions` is not set. Laravel uses `proc_open` and `exec` legitimately.

### 5.4 Entrypoint

`tini -- laraoci-entrypoint <command>`. The entrypoint writes no files. It:

1. Fails if a variable from §5.2 is set but empty.
2. If the first argument starts with `-`, puts `LARAOCI_DEFAULT_BINARY` in front. That is `php-fpm` on `fpm` and `php` everywhere else. Without this, upstream's script would start FPM on every image (D23).
3. Adds the preload flag when it applies (§6.6).
4. Hands over to upstream's `docker-php-entrypoint` with `exec`.

### 5.5 Signals

| Image | `STOPSIGNAL` | On stop |
|---|---|---|
| `fpm` | `SIGQUIT` | Finishes in-flight requests, up to `PHP_FPM_PROCESS_CONTROL_TIMEOUT` |
| `queue` | `SIGTERM` | Finishes the current job |
| `scheduler` | `SIGTERM` | Starts nothing new, finishes running tasks (Laravel 13.18 or later) |
| all others | `SIGTERM` | Default behaviour |

- `ENTRYPOINT` and `CMD` are always in exec form.
- **The orchestrator's grace period must be longer than the longest request, job or task.** Docker's default is 10 s and Laravel's default job timeout is 60 s, so the defaults kill jobs.
- On `fpm`, `SIGQUIT` alone is not enough. With FPM's default timeout of 0 the response was still cut off; with 10 s it completed *(2026-08)*.

### 5.6 Logging

Everything goes to stdout or stderr. No log files in the container.

Upstream's FPM image already sets `clear_env = no`, `daemonize = no`, `catch_workers_output = yes`, `decorate_workers_output = no` and the log redirections. LaraOCI does not repeat them. It tests that they are still there.

---

## 6. Per-image specification

### 6.1 `runtime`

Contains: CA certificates, `tini`, the core extensions, the `laravel` user, static config, the preload script, the entrypoint and `laraoci-add-extension`. The ImageMagick policy is included as a file for that script to install.

Does not contain: a compiler or `-dev` toolchain, Composer, git, Node, ImageMagick, Ghostscript, or `procps`.

```dockerfile
ARG PHP_VERSION
ARG DEBIAN_RELEASE=trixie
ARG BASE_DIGEST

FROM php:${PHP_VERSION}-fpm-${DEBIAN_RELEASE}@${BASE_DIGEST} AS assemble
ARG REBUILD_STAMP=""
COPY --from=mlocati/php-extension-installer:2@sha256:<digest> \
  /usr/bin/install-php-extensions /usr/local/bin/
# REBUILD_STAMP is referenced so the weekly rebuild re-runs this step (§9.3).
RUN set -eux; \
  echo "rebuild: ${REBUILD_STAMP}"; \
  apt-get update; \
  apt-get -y upgrade; \
  install-php-extensions bcmath exif gd intl opcache pcntl \
    pdo_mysql pdo_pgsql redis sockets zip; \
  apt-get update; \
  apt-get install -y --no-install-recommends ca-certificates tini; \
  apt-get purge -y --auto-remove $(compiler_packages); \
  rm -rf /var/lib/apt/lists/* /usr/local/bin/install-php-extensions; \
  groupadd -g 1000 laravel; \
  useradd -u 1000 -g laravel -m -s /bin/sh laravel; \
  chown laravel:laravel /var/www/html
COPY config/imagemagick/policy.xml /usr/local/share/laraoci/imagemagick-policy.xml
COPY config/php/90-laraoci.ini     /usr/local/etc/php/conf.d/
COPY config/php/preload.php        /usr/local/share/laraoci/
COPY --chmod=0755 bin/entrypoint.sh /usr/local/bin/laraoci-entrypoint
COPY --chmod=0755 bin/add-extension.sh /usr/local/bin/laraoci-add-extension

FROM scratch
COPY --from=assemble / /
# FROM scratch drops all upstream image config. Restate what is needed.
ENV PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    PHP_INI_DIR=/usr/local/etc/php \
    PHPIZE_DEPS="autoconf dpkg-dev file g++ gcc libc-dev make pkg-config re2c" \
    LARAOCI_DEFAULT_BINARY=php \
    MAGICK_THREAD_LIMIT=1 MAGICK_TMPDIR=/tmp
WORKDIR /var/www/html
USER laravel
STOPSIGNAL SIGTERM
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/laraoci-entrypoint"]
CMD ["php", "-v"]
```

*A sketch, not tested as one file. `$(compiler_packages)` stands for the explicit list described below. Its parts were tested separately. `PHP_VERSION`, `PHP_CFLAGS`, `PHP_CPPFLAGS`, `PHP_LDFLAGS` and the OCI labels must also be carried over.*

**Why flatten (D49).** The compiler lives in upstream's own layer, so deleting it in a later layer hides it and saves nothing:

| PHP 8.4, amd64 *(2026-12)* | Compressed | On disk |
|---|---|---|
| Extensions installed, compiler kept | 235.0 MB | 638 MB |
| Compiler purged in a later layer | 235.4 MB | 537 MB |
| Purged, then flattened | 200.3 MB | 537 MB |
| Compiler fully removed, flattened | 148.3 MB | not measured |
| The same, without `imagick` (what we ship) | **117.9 MB** | not measured |

The first four rows include `imagick`. The third row used `apt-get purge --auto-remove $PHPIZE_DEPS`, which leaves `gcc-14`, `cpp-14` and `binutils` behind: the extension installer marks them as manually installed, so apt never reclaims them. They must be purged by name.

The cost: `runtime` is one large layer, so each weekly update re-downloads all of it instead of only the changed part.

**Extending it.** Adding an extension needs a compiler, and removing that compiler again is easy to get wrong. The image ships a small script, `laraoci-add-extension`, that does both (D59):

```dockerfile
FROM ghcr.io/laraoci/fpm:8.5
USER root
RUN --mount=type=bind,from=mlocati/php-extension-installer:2,source=/usr/bin/install-php-extensions,target=/usr/local/bin/install-php-extensions \
    laraoci-add-extension apcu
USER laravel
```

It lists packages before and after installing `$PHPIZE_DEPS`, installs the extensions, purges exactly the packages it added, and fails if an extension does not load. For `imagick` it also purges Ghostscript and applies our policy (§6.2). Adding `apcu` this way cost 6 MB *(2026-12)*.

### 6.2 ImageMagick (opt-in)

`imagick` is not in the images (D61). GD is, and it reads and writes JPEG, PNG, GIF, WebP and AVIF *(2026-12)*. Intervention Image works with either.

Apps that need `imagick` add it:

```dockerfile
USER root
RUN --mount=type=bind,from=mlocati/php-extension-installer:2,source=/usr/bin/install-php-extensions,target=/usr/local/bin/install-php-extensions \
    laraoci-add-extension imagick
USER laravel
```

The result is 155 MB *(2026-12)*. Two things to tell users:

- **They must rebuild their own image regularly.** Our weekly rebuild does not patch ImageMagick in their layer.
- If a Composer package requires `ext-imagick`, `composer install` in `builder` fails too. Add the extension there as well, or pass `--ignore-platform-req=ext-imagick`.

`laraoci-add-extension` installs this policy. It denies everything, then allows the common web formats (D50):

```xml
<policymap>
  <policy domain="delegate" rights="none" pattern="*"/>
  <policy domain="filter"   rights="none" pattern="*"/>
  <policy domain="path"     rights="none" pattern="@*"/>
  <policy domain="coder"    rights="none" pattern="*"/>
  <policy domain="coder"    rights="read|write" pattern="{JPEG,JPG,PNG,GIF,WEBP,AVIF}"/>
  <policy domain="resource" name="memory" value="256MiB"/>
  <policy domain="resource" name="map"    value="512MiB"/>
  <policy domain="resource" name="width"  value="16KP"/>
  <policy domain="resource" name="height" value="16KP"/>
  <policy domain="resource" name="area"   value="128MP"/>
  <policy domain="resource" name="disk"   value="1GiB"/>
  <policy domain="resource" name="time"   value="60"/>
  <policy domain="resource" name="thread" value="1"/>
</policymap>
```

Order matters: the allow line must come after the deny line.

Tested *(2026-12)*:

- All six names read and write. Drawing, text, compositing and thumbnails work.
- Intervention Image 4.4.3 passes create, fill, resize, cover, rotate and blur.
- SVG, PDF, PS, TIFF, BMP, ICO, PSD, EXR, DjVu, DNG and MVG are refused.

**Limits to document:**

- SVG, HEIC, TIFF and BMP do not work by default. To allow one, copy your own file to `/etc/ImageMagick-7/policy.xml` after adding the extension. Reading HEIC this way is tested *(2026-12)*; writing it is not possible, as there is no encoder.
- Pseudo-images such as `xc:` and `gradient:` are refused too. Use `newImage()`.
- This is ImageMagick 7. Bookworm images had 6, and some Imagick calls behave differently.
- The ImageMagick command-line tools are not installed.

The policy reduces attack surface. It does not remove it: the allowed decoders still parse untrusted files, which is why regular rebuilds matter.

**Ghostscript** is installed by `install-php-extensions imagick` and the script purges it by name. `--auto-remove` alone leaves most of it *(2026-08)*. Keep `fonts-urw-base35`, which ImageMagick needs for default text.

### 6.3 `cli`

```dockerfile
ENV PHP_MEMORY_LIMIT=512M
CMD ["php", "artisan", "list"]
```

### 6.4 `fpm`

Adds `libfcgi-bin` for the health check, `LARAOCI_DEFAULT_BINARY=php-fpm`, `EXPOSE 9000`, `STOPSIGNAL SIGQUIT`, `CMD ["php-fpm"]`, and one root-owned pool file, `zz-laraoci.conf`:

```ini
[global]
process_control_timeout = ${PHP_FPM_PROCESS_CONTROL_TIMEOUT:-10s}

[www]
user = laravel
group = laravel
pm = ${PHP_FPM_PM:-dynamic}
pm.max_children = ${PHP_FPM_MAX_CHILDREN:-20}
pm.start_servers = ${PHP_FPM_START_SERVERS:-4}
pm.min_spare_servers = ${PHP_FPM_MIN_SPARE_SERVERS:-2}
pm.max_spare_servers = ${PHP_FPM_MAX_SPARE_SERVERS:-6}
pm.max_requests = ${PHP_FPM_MAX_REQUESTS:-500}
ping.path = /fpm-ping
ping.response = pong
pm.status_path = /fpm-status
```

- Both section headers are required. FPM section headers carry over from one file to the next.
- `user` and `group` do nothing when FPM runs as `laravel`, and FPM logs a notice saying so. They stay so that `--user 0` does not run workers as `www-data`.
- **Health check:** `cgi-fcgi` against `/fpm-ping`. FPM answers it itself, so it does not depend on the application.

### 6.5 `builder`

`runtime` plus Composer, git, unzip, Node LTS, npm, `python3` and `$PHPIZE_DEPS`. Composer and Node are copied from digest-pinned images. The image returns to `USER laravel` before its `ENV` and `CMD`, and the two cache directories are created as 1000:1000.

Compilers come back here because `runtime` no longer has them. With `python3` added, npm packages that compile native code should build. M2 must prove that.

**The reference Dockerfile.** CI builds this exact file (§10.2):

```dockerfile
# syntax=docker/dockerfile:1
FROM ghcr.io/laraoci/builder:8.5 AS build
COPY --chown=laravel:laravel composer.json composer.lock ./
RUN --mount=type=cache,target=/home/laravel/.composer,uid=1000,gid=1000 \
    composer install --no-dev --no-scripts --no-autoloader --prefer-dist --no-interaction
COPY --chown=laravel:laravel package.json package-lock.json ./
RUN --mount=type=cache,target=/home/laravel/.npm,uid=1000,gid=1000 npm ci
COPY --chown=laravel:laravel . .
RUN composer dump-autoload --no-dev --classmap-authoritative \
 && npm run build \
 && rm -rf node_modules

FROM ghcr.io/laraoci/fpm:8.5
USER root
COPY --from=build --chown=root:root /var/www/html /var/www/html
RUN chown -R laravel:laravel storage bootstrap/cache
USER laravel
```

**Application code is owned by root (D57).** The app can write only to `storage/` and `bootstrap/cache/`, so a compromised app cannot change its own code. Use `RUN chown` for those two. A second `COPY --chown` does not change the owner of a directory that already exists, and `config:cache` then fails.

It needs this `.dockerignore`. Without it, `COPY . .` puts `.env` in the image and overwrites the fresh `vendor/` with the one on your machine:

```
.git
.env
.env.*
!.env.example
node_modules
vendor
public/build
public/hot
storage/logs/*
bootstrap/cache/*.php
tests
```

In the build stage, `--chown=laravel:laravel` is required on every `COPY`. Docker copies files as root even after `USER laravel`. Against a new Laravel 13 app the old example failed at `composer dump-autoload`, and then at `npm run build` once the first error was bypassed. This version builds and boots *(2026-12, with stand-in images)*.

#### Caching at start

The images never run Artisan commands on their own (D58). `config:cache` stores environment values, so it belongs at container start, not in the build. Users who want it set their own command:

```dockerfile
CMD ["sh", "-c", "mkdir -p storage/logs storage/framework/cache/data storage/framework/sessions storage/framework/views && php artisan config:cache && php artisan route:cache && php artisan view:cache && exec laraoci-entrypoint php-fpm"]
```

- End with `exec laraoci-entrypoint`, so signals reach FPM and preload still works.
- The `mkdir` is for empty mounts, such as a Kubernetes `emptyDir` over `storage/`. Docker volumes start with the image's content and do not need it.
- Tested with a normal filesystem, read-only with volumes, and read-only with empty mounts *(2026-12, with upstream's entrypoint in place of ours)*.

### 6.6 Preload

Off by default. Opt in with:

```
PHP_OPCACHE_PRELOAD=/usr/local/share/laraoci/preload.php
PHP_OPCACHE_MEMORY_CONSUMPTION=320
```

**Only the long-lived process preloads (D51).** The entrypoint adds `-d opcache.preload=<script>` to the command line:

- always, when the command is `php-fpm`
- for `php`, only if `LARAOCI_PRELOAD_FORCE=1`

`queue` sets `LARAOCI_PRELOAD_FORCE=1`, which does nothing until `PHP_OPCACHE_PRELOAD` is set. Because the setting is on the command line and not in a file, child processes and `docker exec ... php artisan` do not preload *(2026-12)*.

```php
<?php
declare(strict_types=1);

$root   = getenv('LARAOCI_PRELOAD_ROOT') ?: '/var/www/html';
$paths  = getenv('LARAOCI_PRELOAD_PATHS')
    ?: 'vendor/laravel/framework/src/Illuminate,vendor/composer';
$ignore = getenv('LARAOCI_PRELOAD_IGNORE')
    ?: '/tests/,/Tests/,/stubs/,/Stubs/,/Testing/,/migrations/,/resources/,/Console/';

$ignores  = array_filter(explode(',', $ignore));
$compiled = $skipped = 0;

foreach (array_filter(explode(',', $paths)) as $relative) {
    $dir = rtrim($root, '/') . '/' . trim($relative, '/');
    if (! is_dir($dir)) {
        continue;
    }

    $files = new RegexIterator(
        new RecursiveIteratorIterator(
            new RecursiveDirectoryIterator($dir, FilesystemIterator::SKIP_DOTS)
        ),
        '/\.php$/'
    );

    foreach ($files as $file) {
        $path = $file->getPathname();
        foreach ($ignores as $needle) {
            if (str_contains($path, $needle)) {
                $skipped++;
                continue 2;
            }
        }
        try {
            opcache_compile_file($path) ? $compiled++ : $skipped++;
        } catch (Throwable) {
            $skipped++;
        }
    }
}

// Not STDERR: that constant does not exist yet during preload, and the error stops FPM.
error_log(sprintf('laraoci: preloaded %d files, skipped %d', $compiled, $skipped));
```

- A missing `vendor/` is not an error. The script logs zero and PHP starts.
- `opcache_compile_file()` does not autoload. Classes whose parents are outside the path list are skipped with a warning. About 45 such warnings are normal with the defaults *(2026-08)*.
- Changing preloaded code needs a container restart.

### 6.7 `queue`

```dockerfile
ENV LARAOCI_PRELOAD_FORCE=1
CMD ["php", "artisan", "queue:work", "--no-interaction", "--tries=3", "--max-time=3600"]
```

- `--max-time=3600` ends the worker every hour, so leaks do not build up. **The container needs a restart policy.**
- There is no `--rest`. Laravel sleeps that long after every job, so `--rest=0.1` capped each worker below 10 jobs per second (D52).
- There is no `HEALTHCHECK`. A worker has no honest synchronous health signal. The docs point to `queue:monitor` or Horizon.

### 6.8 `scheduler`

```dockerfile
CMD ["php", "artisan", "schedule:work", "--no-interaction"]
```

Since Laravel 13.18, `schedule:work` stops cleanly: it starts nothing new and waits for running tasks. It needs `pcntl`, which `runtime` has. Stopped 4 s into a 12 s task, it waited 8 s and exited with code 0 *(2026-12, Laravel 13.48, in serversideup's `cli` image)*.

Limits to document:

- **Laravel 12 and 13.0 to 13.17 have no signal handling here.** Running tasks are killed on every deploy. The fix is to upgrade Laravel.
- Tasks using `runInBackground()` are detached and are not waited for.
- Sub-minute tasks keep `schedule:run` alive until the end of the minute, so allow at least 60 s of grace.
- **Run exactly one replica.** During a rolling deploy two overlap for a moment, so tasks that must not run twice need `onOneServer()` or `withoutOverlapping()` with a shared cache.

---

## 7. Tags

One GHCR package per image: `ghcr.io/laraoci/{runtime,cli,fpm,builder,queue,scheduler}`.

| Form | Example | Moves? | Use |
|---|---|---|---|
| PHP minor | `:8.4` | Yes | Development |
| PHP and Debian | `:8.4-trixie` | Yes | Explicit OS |
| Dated | `:8.4-trixie-20270115` | Never | Production |
| Patch and dated | `:8.4.28-trixie-20270115` | Never | Strict pinning |
| Digest | `@sha256:...` | Never | Strictest |
| `:latest` | | Yes | Default PHP version |

- Dated tags are never overwritten. A second build on the same day gets `-2`. The date and suffix are computed once per release.
- "Never" is our rule, enforced by our pipeline. Only a digest is guaranteed by the registry.
- The README recommends dated tags or digests, with tested Renovate and Dependabot examples.

---

## 8. Supply chain

Every published image has OCI labels, an SPDX SBOM, SLSA provenance (`mode=max`) and a keyless cosign signature. The README gives the full `cosign verify` command with the expected identity and issuer.

- Base images, the extension installer, Composer and Node are pinned by digest. Renovate updates them.
- Trivy and cosign are downloaded and checked against committed checksums. Marketplace actions for them are not used (D37).
- Third-party actions are pinned by commit SHA.
- `base.name` and `base.digest` name the real parent. Because `runtime` is flattened, it must state its upstream image explicitly.

---

## 9. Build pipeline

### 9.1 Pull requests

- Builds only affected images, following `parent`, on amd64. Nothing is pushed.
- Each job builds its own chain of parents into the local Docker daemon, because unpublished parents exist in no registry.
- The vulnerability scan is advisory.

### 9.2 Releases

- All 36 legs, on native amd64 and arm64 runners. Each leg pushes by digest, then a merge job creates the manifest list.
- Child images resolve their parent by this release's dated tag, never a rolling tag.
- **Gate:** any CRITICAL or HIGH vulnerability with a fix available blocks the release. Size budgets and all tests block too.
- Rolling tags move only after every leg passes.

### 9.3 Weekly rebuilds

Every supported version is rebuilt weekly, gets a new dated tag, and its rolling tags move.

**Two things make a rebuild real. Both are needed:**

1. `apt-get -y upgrade` in `runtime`. Without it, packages in the upstream image never move.
2. `REBUILD_STAMP` set to the date. Without it, the build cache returns last week's layer. Releases leave it empty.

**The gate asks "is this better than what is published?" (D54).** The release gate would hold back ten fixes because an eleventh is missing, leaving users on the older and worse image. For rebuilds:

- Scan the candidate and the currently published image with the same Trivy database, in the same run.
- Publish if the candidate has no fixable CRITICAL or HIGH that the published image does not also have.
- If fixable findings remain, publish anyway and report them in the issue.
- If the candidate adds a new one, do not publish.
- Failing tests always block.

**Each PHP version passes or fails as a unit.** A broken 8.5 does not hold back fixes for 8.3. Within a version all six images and both architectures move together, so `:8.4` is never half-updated.

**Reporting:** one issue, found by its label, updated weekly and closed when a run is clean. A blocked rebuild also fails the workflow.

**Acceptance test:** compare installed package lists between the old and new image. Never compare digests: they change on every build, even when nothing inside did *(2026-08)*.

### 9.4 Cache

`type=gha` needs a separate `scope` per image, PHP version and architecture. Without one the legs overwrite each other and nothing is ever restored *(2026-08)*.

---

## 10. Tests

Static checks cover what can be read from the image. Smoke tests cover what only shows up when it runs.

### 10.1 Structure tests, every image

- Runs as 1000:1000, `tini` is PID 1, the working directory is owned by `laravel`
- **`laravel` cannot write to `/usr/local/etc` or `/usr/local/share/laraoci`**
- All core extensions, `pcntl` and `posix` are loaded
- Each variable in §5.2 changes its setting, and a set-but-empty one stops the container from starting
- **No compiler** (`gcc`, `g++`, `cc`, `cpp`, `ld`, `make`) except in `builder`
- No ImageMagick and no `gs`. No Composer, git or Node except in `builder`.
- GD reads and writes JPEG, PNG, GIF, WebP and AVIF
- `clear_env = no` and the other upstream FPM settings from §5.6 are still in effect
- Size is within budget

### 10.2 Smoke tests, against a real Laravel app

1. **The §6.5 Dockerfile and `.dockerignore` are built exactly as written.** The result contains no `.env` and no `node_modules`, and `laravel` cannot write outside `storage/` and `bootstrap/cache/`.
2. `cli` runs migrations on SQLite.
3. `fpm` behind Nginx returns 200, and `/fpm-ping` returns `pong`.
4. `fpm`, `queue` and `scheduler` run with a read-only root filesystem, with volumes and with empty mounts. The caching command in §6.5 works in both.
5. A container environment variable is visible through `env()` in a web request.
6. `fpm`: a slow request completes when the container is stopped.
7. `queue`: a running job completes when the container is stopped.
8. `scheduler`: a running task completes when the container is stopped, and an idle container stops within 2 s.
9. `scheduler`: in a 60 s window that starts 5 s before a minute boundary, a per-minute task runs exactly once.
10. Preload: FPM logs a non-zero count and still serves. `php artisan` in the same container does not preload. An empty `vendor/` still starts.
11. The §6.1 extension recipe builds, the extension loads, and no compiler is left.
12. `laraoci-add-extension imagick` gives ImageMagick 7 and no `gs`. Each allowed format reads and writes. SVG, PDF, MVG, EXR, DjVu and DNG are refused. `laravel` cannot write the policy. Tested through PHP, because the command-line tools are absent.
13. `builder` compiles an npm package with native code.

### 10.3 Pipeline tests

- A rebuild with a new `REBUILD_STAMP` runs the apt step. The same stamp uses the cache.
- The §9.3 gate, using saved scan results: fewer findings publishes, the same findings publishes and reports, a new finding blocks.

---

## 11. Repository layout

```
config/
  images.yml
  imagemagick/policy.xml
  php/90-laraoci.ini  zz-laraoci.conf  preload.php
images/<name>/Dockerfile
bin/
  entrypoint.sh  add-extension.sh
  matrix.sh  affected.sh  build-chain.sh
  size-check.sh  structure-test.sh  scan-gate.sh
  fetch-tools.sh  release-tags.sh  deprecate.sh  docs-gen.sh
tests/
  unit/  structure/  smoke/  fixtures/app/
docs/
  decisions.md  runbook.md
docs-site/
.github/workflows/
```

- This spec says what the images do. Reasons go in `docs/decisions.md`. Incidents and operating steps go in `docs/runbook.md`.
- When something changes, edit the rule here and add an entry there. Do not add dated corrections to this file.

---

## 12. Support policy

- A PHP version is supported while upstream ships security fixes, then deprecated.
- A deprecated version keeps its dated tags, gets no rebuilds, and its rolling tags freeze. The README shows the date.
- SemVer applies to §5. Changing the UID, working directory, entrypoint behaviour, a default, or removing an allowed image format is a major version. Removing an extension is also major. Adding one is minor.

---

## 13. Roadmap

Nothing is started.

| Milestone | Content | Done when |
|---|---|---|
| **M0: Decide and set up** | Repository, `images.yml`, matrix scripts, PR workflow, comparison with serversideup/php. | The README says who should choose LaraOCI and who should not; matrix scripts are tested |
| **M1: Runtime** | `runtime` with static config, compiler removal, flattening and `laraoci-add-extension` | Structure tests pass on all PHP versions, budget set |
| **M2: Web and build** | `cli`, `fpm`, `builder` | Smoke tests 1 to 3, 5, 6 and 11 to 13 pass, and 4 for `fpm` |
| **M3: Workers** | `queue`, `scheduler`, preload | Smoke tests 4 and 7 to 10 pass |
| **M4: Release** | Multi-arch, SBOM, provenance, signing, gates, tags | First release verified with `cosign verify` |
| **M5: Maintenance** | Weekly rebuild, rebuild gate, deprecation, docs site | One scheduled rebuild publishes a moved package |
| **M6: FrankenPHP** | Design note, then build | §5 holds on the second base |

---

## 14. Standing cost

Weekly rebuilds do not end. Once anyone depends on these images, stopping leaves them on unpatched software. Before M4, decide who responds when a rebuild is blocked and how quickly.

---

## 15. Open questions

1. **Position.** Is "smallest-privilege Laravel runtime" the right one-line description? The comparison in §1.1 supports it.
2. **Ready-made `-imagick` tags.** Only if users ask for them. They would double the build matrix.
