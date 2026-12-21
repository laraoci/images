<?php

use Illuminate\Support\Facades\Route;

Route::view('/', 'welcome');

// Used by tests/smoke/app.bats.
Route::get('/env', fn () => env('SMOKE_VALUE', 'not set'));
Route::get('/slow', function () {
    sleep(5);

    return 'finished';
});
