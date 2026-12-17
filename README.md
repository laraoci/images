# LaraOCI

OCI images that run Laravel applications in production: web (PHP-FPM), queue workers, the scheduler and one-off Artisan commands. A matching `builder` image prepares your `vendor/` folder and frontend assets.

You bring your code and `vendor/`. The images bring a correct PHP runtime, clean shutdowns, logs on stdout, and regular security rebuilds.

**Status:** early development. There are no images to use yet.

## Documents

- [Specification](docs/spec.md)
- [Decisions and their reasons](docs/decisions.md)

## Licence

MIT
