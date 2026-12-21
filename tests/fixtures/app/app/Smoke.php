<?php

namespace App;

// Used by tests/smoke/workers.bats.
class Smoke
{
    // A signal cuts sleep() short, so this waits in a loop. In only prints
    // "finished" if nothing killed it.
    public static function work(string $name, int $seconds): void
    {
      echo "smoke: $name started\n";
      $end = time() + $seconds;
      while (time() < $end) {
        usleep(100_000);
      }
      echo "smoke: $name finished\n";
    }
}
