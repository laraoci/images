<?php

use App\Smoke;
use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Schedule;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

// Used by tests/smoke/workers.bats.
Artisan::command('smoke:job {seconds}', function (int $seconds) {
    dispatch(fn () => Smoke::work('job', $seconds));
});

// SMOKE_TASK=tick or SMOKE_TASK=slow turns on one task.
if (env('SMOKE_TASK') === 'tick') {
    Schedule::call(fn () => print("smoke: tick\n"))->everyMinute();
}
if (env('SMOKE_TASK') === 'slow') {
    Schedule::call(fn () => Smoke::work('task', 12))->everyMinute();
}
