# LaraOCI

OCI images that run Laravel applications in production: web (PHP-FPM), queue workers, the scheduler and one-off Artisan commands. A matching `builder` image prepares your `vendor/` folder and frontend assets.

You bring your code and `vendor/`. The images bring a correct PHP runtime, clean shutdowns, logs on stdout, and regular security rebuilds.

**Status:** early development. There are no images to use yet.

## Should you use this?

Not yet: there are no images. Once there are, choose **LaraOCI** if you want:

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
