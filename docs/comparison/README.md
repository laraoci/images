# Comparison with serversideup/php

Checked on 2026-12-17 with `docs/comparison/run.sh`, against:

- `serversideup/php:8.5-fpm` (`sha256:1c7134fbb49d...`)
- `serversideup/php:8.5-cli` (`sha256:2c68cd76ff8e...`)

LaraOCI has no published images yet, so its column is the design target.

|                                                           | LaraOCI (planned)                 | serversideup/php                                      |
|-----------------------------------------------------------|-----------------------------------|-------------------------------------------------------|
| Compiler in the production image                          | No                                | Yes, `gcc` and `make`                                 |
| Composer and extension installer in it                    | No                                | Yes                                                   |
| PHP and FPM config the app user can change                | None                              | Three files                                           |
| `imagick` included                                        | No                                | No                                                    |
| `imagick`, once added                                     | Web formats only, no Ghostscript  | SVG and PostScript are read, Ghostscript is installed |
| Read-only root filesystem                                 | Yes                               | Yes                                                   |
| Settings from environment variables                       | Yes                               | Yes                                                   |
| Scheduler finishes running tasks (Laravel 13.18 or later) | Yes                               | Yes                                                   |
| Signed, with SBOM and provenance                          | Yes                               | Yes                                                   |
| Weekly rebuilds                                           | Yes                               | Yes                                                   |
| Compressed size of `fpm`                                  | About 118 MB (PHP 8.4 test build) | 187 MB                                                |

## Where serversideup/php is the better choice

- You want the web server in the same image. It has Nginx, Apache and FrankenPHP variants.
- You want Alpine.
- You need PHP 8.2 or 8.6.
- You want migrations and caching to run at startup without writing it yourself.
- You want `install-php-extensions` ready to use in the image.
- You want something proven. It has years of use and millions of downloads.
