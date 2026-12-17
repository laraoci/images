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

## Documents

- [Specification](docs/spec.md)
- [Decisions and their reasons](docs/decisions.md)

## Licence

MIT
