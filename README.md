# LaraOCI

OCI images that run Laravel applications in production: web (PHP-FPM), queue workers, the scheduler and one-off Artisan commands. A matching `builder` image prepares your `vendor/` folder and frontend assets.

You bring your code and `vendor/`. The images bring a correct PHP runtime, clean shutdowns, logs on stdout, and regular security rebuilds.

**Status:** first release, `v0.1.0`. The images are new: try them on your application before you depend on them.

## Should you use this?

Choose **LaraOCI** if you want:

- no compiler, Composer or extension installer in production
- PHP and FPM settings that your application cannot change
- application code that your application cannot rewrite
- a ready-made image each for web, queue and scheduler, with your own web server in front

Choose [serversideup/php](https://github.com/serversideup/docker-php) if you want:

- Nginx, Apache or FrankenPHP in the same image
- Alpine, PHP 8.2 or PHP 8.6
- migrations and caching handled at startup
- a mature project with a large community

Both are signed, rebuilt weekly and run without root. See the [full comparison](docs/comparison/README.md).

## Using the images

| Image | For |
|---|---|
| `fpm` | Web requests, behind your own Nginx, Caddy or Apache |
| `cli` | Artisan commands and migrations |
| `queue` | A queue worker, `queue:work` |
| `scheduler` | The Laravel scheduler, `schedule:work` |
| `builder` | Build stages only: Composer, Node, npm and a compiler |
| `runtime` | The shared base, if you want to build your own image |

Copy [`Dockerfile`](examples/laravel/Dockerfile) and [`.dockerignore`](examples/laravel/.dockerignore) from `examples/laravel` to the root of your application. The result has no Composer, Node or compiler, and your app can write only to `storage/` and `bootstrap/cache/`.

For a worker, change `fpm` in the last `FROM` line to `queue` or `scheduler`. Both finish their current job or task when they stop, so give them a grace period longer than your longest one. Docker's default is 10 s. The queue worker restarts every hour, so it needs a restart policy. Run one scheduler only. It needs Laravel 13.18 or later to finish running tasks.

To preload the framework into OPcache on `fpm` and `queue`, set `PHP_OPCACHE_PRELOAD=/usr/local/share/laraoci/preload.php` and `PHP_OPCACHE_MEMORY_CONSUMPTION=320`.

## Tags

Every image is at `ghcr.io/laraoci/<image>`, for PHP 8.3, 8.4 and 8.5, on amd64 and arm64.

| Tag | Example | Moves? |
|---|---|---|
| PHP version | `fpm:8.5`, `fpm:8.5-trixie` | Yes, with every release and rebuild |
| Dated | `fpm:8.5-trixie-20270115` | Never |
| PHP patch and date | `fpm:8.5.13-trixie-20270115` | Never |
| `latest` | `fpm:latest` | Yes, it is PHP 8.5 |

In production, use a dated tag or a digest (`fpm@sha256:...`), and let Renovate or Dependabot move it. A second build on the same day gets `-2`.

## Verifying an image

Every image is signed in the release workflow, without a key. To check that an image came from this repository:

```bash
cosign verify ghcr.io/laraoci/fpm:8.5 \
  --certificate-identity-regexp '^https://github\.com/laraoci/images/\.github/workflows/release\.yml@refs/tags/v[0-9]+\.[0-9]+\.[0-9]+$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

Each image also has an SPDX SBOM and SLSA provenance:

```bash
docker buildx imagetools inspect ghcr.io/laraoci/fpm:8.5 --format '{{ json .SBOM }}'
docker buildx imagetools inspect ghcr.io/laraoci/fpm:8.5 --format '{{ json .Provenance }}'
```

## Adding a PHP extension

Compilers are not in the images. `laraoci-add-extension` installs one, builds the extension and removes it again:

```dockerfile
FROM ghcr.io/laraoci/fpm:8.5
USER root
RUN --mount=type=bind,from=mlocati/php-extension-installer:2,source=/usr/bin/install-php-extensions,target=/usr/local/bin/install-php-extensions \
    laraoci-add-extension imagick
USER laravel
```

`imagick` gets a policy that allows JPEG, PNG, GIF, WebP and AVIF, and nothing else. Rebuild your image regularly: our rebuilds do not update packages that you add.

## Documents

- [Specification](docs/spec.md)
- [Decisions and their reasons](docs/decisions.md)

## Licence

MIT
