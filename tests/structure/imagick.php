<?php
// Exits 1 and names the problem if the ImageMagick policy is too strict or too loose.
$failed = [];

foreach (['jpeg', 'jpg', 'png', 'gif', 'webp', 'avif'] as $format) {
  try {
    $image = new Imagick();
    $image->newImage(80, 60, 'red');
    $image->annotateImage(new ImagickDraw(), 5, 20, 0, 'text');
    $image->setImageFormat($format);
    $image->writeImage("/tmp/a.$format");
    (new Imagick("/tmp/a.$format"))->thumbnailImage(10, 0);
  } catch (Throwable $e) {
    $failed[] = "$format should work: {$e->getMessage()}";
  }
}

file_put_contents('/tmp/a', '<svg xmlns="http://www.w3.org/2000/svg" width="9" height="9"/>');
foreach (['svg', 'pdf', 'ps', 'mvg', 'exr', 'djvu', 'dng', 'tiff', 'heic', 'text'] as $format) {
  try {
    new Imagick("$format:/tmp/a");
    $failed[] = "$format was read";
  } catch (ImagickException $e) {
    // Any other message, such as a parse error, means that a decoder ran.
    if (! preg_match('/security policy|no decode delegate/', $e->getMessage())) {
      $failed[] = "$format was not refused by the policy: {$e->getMessage()}";
    }
  }
}

echo implode("\n", $failed);
exit($failed ? 1 : 0);
