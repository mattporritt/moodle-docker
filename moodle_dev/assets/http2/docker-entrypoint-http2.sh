#!/bin/sh
set -e

# Start php-fpm before the existing moodle-docker-php-entrypoint chain runs (unchanged) and
# eventually execs apache2-foreground as PID 1. php-fpm's default `daemonize = yes` forks it
# to the background and returns control here immediately.
# Only present when built with PHP_SAPI=fpm (the default) - skipped entirely for the
# PHP_SAPI=mod_php opt-out build, where the php-fpm binary is never compiled.
if [ -x /usr/local/sbin/php-fpm ]; then
    php-fpm
fi

exec moodle-docker-php-entrypoint "$@"
