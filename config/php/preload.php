<?php
// Compiles the framework into OPcache. The entrypoint uses it only when
// PHP_OPCACHE_PRELOAD names it, see docs/spec.md §6.6.
declare(strict_types=1);

$root = getenv('LARAOCI_PRELOAD_ROOT') ?: '/var/www/html';
$paths = getenv('LARAOCI_PRELOAD_PATHS')
    ?: 'vendor/laravel/framework/src/Illuminate,vendor/composer';
$ignore = getenv('LARAOCI_PRELOAD_IGNORE')
    ?: '/tests/,/Tests/,/stubs/,/Stubs/,/Testing/,/migrations/,/resources/,/Console/';

$ignores = array_filter(explode(',', $ignore));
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
