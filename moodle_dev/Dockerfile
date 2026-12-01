# syntax=docker/dockerfile:1
FROM moodlehq/moodle-php-apache:8.3
MAINTAINER mattp pozze30@gmail.com

ENV APACHE_DOCUMENT_ROOT=/var/www/html/public

# Setup profiling requirements.
RUN apt-get -y update
RUN ACCEPT_EULA=Y apt-get upgrade -y
RUN apt-get install -y graphviz

RUN git clone https://github.com/tideways/php-xhprof-extension.git /tmp/tideways
WORKDIR /tmp/tideways
RUN phpize
RUN ./configure
RUN make
RUN make install

WORKDIR /var/www/html
RUN rm -rf /tmp/tideways

COPY assets/tideways.ini /usr/local/etc/php/conf.d/tideways.ini

# Setup debug requirements.
COPY assets/docker-php-ext-xdebug.ini /usr/local/etc/php/conf.d/docker-php-ext-xdebug.ini
# Add guzzle securiry requirements.
COPY assets/docker-php-ext-guzzle.ini /usr/local/etc/php/conf.d/docker-php-ext-guzzle.ini
# Raise memory/upload/post limits for local dev (see assets/docker-php-memory.ini).
COPY assets/docker-php-memory.ini /usr/local/etc/php/conf.d/30-docker-php-memory.ini

# SSL for Apache2
COPY assets/certs/ /etc/ssl/certs/
COPY assets/apache2_moodle_router.conf /etc/apache2/conf-enabled/apache2_moodle_router.conf
RUN a2enmod ssl

# Trust the shared root CA so PHP/curl in the container can verify every
# service cert it signed, including per-instance certs mounted at runtime.
# (update-ca-certificates only processes .crt files, hence the rename.)
COPY assets/certs/ca.pem /usr/local/share/ca-certificates/moodle-docker-ca.crt
RUN update-ca-certificates

# --- Web/PHP SAPI selection (MDL-89726 / MDL-89729 HTTP/2 investigation) ---
#
# PHP_SAPI=fpm (default): PHP-FPM + Apache mpm_event + mod_http2, so real HTTP/2 can
# negotiate with the browser. The base image's PHP is compiled apache2handler-only
# (`--with-apxs2 --disable-cgi`, see `php -i` "Configure Command"), and mod_http2 requires
# the event/worker MPM, which cannot load mod_php (mod_php requires the prefork MPM). A
# second php-fpm SAPI is compiled here from the same PHP source/version, adding only
# --enable-fpm to the existing configure flags and running `make install-fpm` (not a full
# `make install`), so the existing mod_php/CLI binaries - and every already-compiled
# extension .so under /usr/local/lib/php/extensions - are left untouched and simply reused
# by the new php-fpm SAPI (same PHP micro version => same Zend Module API).
#
# PHP_SAPI=mod_php: opt out back to the previous mod_php + mpm_prefork setup (no HTTP/2).
# Rebuild with `--build-arg PHP_SAPI=mod_php` to use this path.
#
# PHP_VERSION is left unset by default and auto-detected below from the base image's own
# `php -v` at build time, rather than hardcoded: moodlehq/moodle-php-apache:8.3 is a floating
# tag that gets rebuilt with newer 8.3.x patch releases, and a hardcoded version here previously
# drifted out of sync with it (mod_php CLI became 8.3.33 while the fpm SAPI stayed pinned to a
# hardcoded 8.3.32), which Moodle's PHPUnit environment check correctly refused to run under.
ARG PHP_SAPI=fpm
ARG PHP_VERSION=

COPY assets/443-default.conf /tmp/443-default.mod_php.conf
COPY assets/http2/443-http2.conf /tmp/443-default.fpm.conf
COPY assets/http2/www.conf /usr/local/etc/php-fpm.d/www.conf
COPY assets/http2/php-fpm.conf /etc/apache2/conf-available/php-fpm.conf
COPY assets/http2/docker-entrypoint-http2.sh /usr/local/bin/docker-entrypoint-http2.sh
RUN chmod +x /usr/local/bin/docker-entrypoint-http2.sh

RUN set -eux; \
    if [ "$PHP_SAPI" = "fpm" ]; then \
        php_version="${PHP_VERSION:-$(php -r 'echo PHP_VERSION;')}"; \
        apt-get update && apt-get install -y --no-install-recommends \
            bison libxml2-dev libssl-dev libargon2-dev libsqlite3-dev \
            libcurl4-openssl-dev libonig-dev libreadline-dev libsodium-dev; \
        curl -fsSL "https://www.php.net/distributions/php-${php_version}.tar.gz" -o /tmp/php.tar.gz; \
        mkdir /tmp/php-src; \
        tar -xzf /tmp/php.tar.gz -C /tmp/php-src --strip-components=1; \
        cd /tmp/php-src; \
        ./configure \
            --sysconfdir=/usr/local/etc \
            --with-config-file-path=/usr/local/etc/php \
            --with-config-file-scan-dir=/usr/local/etc/php/conf.d \
            --enable-option-checking=fatal \
            --with-mhash \
            --with-pic \
            --enable-mbstring \
            --enable-mysqlnd \
            --with-password-argon2 \
            --with-sodium=shared \
            --with-pdo-sqlite=/usr \
            --with-sqlite3=/usr \
            --with-curl \
            --with-iconv \
            --with-openssl \
            --with-readline \
            --with-zlib \
            --with-pear \
            --enable-fpm \
            --with-fpm-user=www-data \
            --with-fpm-group=www-data; \
        make -j"$(nproc)"; \
        make install-fpm; \
        cd /; \
        rm -rf /tmp/php-src /tmp/php.tar.gz; \
        apt-get purge -y bison libxml2-dev libssl-dev libargon2-dev libsqlite3-dev \
            libcurl4-openssl-dev libonig-dev libreadline-dev libsodium-dev; \
        apt-get autoremove -y; \
        rm -rf /var/lib/apt/lists/*; \
        cp /usr/local/etc/php-fpm.conf.default /usr/local/etc/php-fpm.conf; \
        mkdir -p /run/php; \
        (a2dismod php8 || a2dismod php || true); \
        a2dismod mpm_prefork; \
        a2enmod mpm_event proxy_fcgi setenvif http2; \
        a2disconf docker-php; \
        a2enconf php-fpm; \
        cp /tmp/443-default.fpm.conf /etc/apache2/sites-enabled/443-default.conf; \
    else \
        cp /tmp/443-default.mod_php.conf /etc/apache2/sites-enabled/443-default.conf; \
    fi; \
    rm -f /tmp/443-default.mod_php.conf /tmp/443-default.fpm.conf

ENTRYPOINT ["docker-entrypoint-http2.sh"]
CMD ["apache2-foreground"]
