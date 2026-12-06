FROM docker.io/library/node:24-bookworm-slim@sha256:f3690d9da7fcdea20facb2f14f08cbd0f6e442164d8b4bae44f11e850597b48f AS assets

WORKDIR /app

COPY package.json package-lock.json .npmrc vite.config.js ./
RUN npm ci --ignore-scripts --no-audit --no-fund

COPY resources ./resources
COPY public ./public
RUN npm run build

FROM docker.io/dunglas/frankenphp:1-php8.5-bookworm@sha256:1c93e185caab12704e65ebd654ac2e35c9469424d9451ab75689a73f9ec935d2 AS php-base

RUN install-php-extensions zip pdo_sqlite opcache

FROM php-base AS vendor

COPY --from=docker.io/library/composer:2.11.3@sha256:5b2137f112f939a92788ceb5e55f54859d9dbf467a44037cf7760bdda949f365 /usr/bin/composer /usr/local/bin/composer

WORKDIR /app

COPY artisan composer.json composer.lock ./
COPY app ./app
COPY bootstrap ./bootstrap
COPY config ./config
COPY database ./database
COPY public ./public
COPY resources ./resources
COPY routes ./routes
COPY storage ./storage

RUN COMPOSER_ALLOW_SUPERUSER=1 composer install --no-dev --no-interaction --no-progress --prefer-dist --optimize-autoloader

FROM php-base AS runtime

WORKDIR /app

COPY --from=vendor /app /app
COPY --from=assets /app/public/build /app/public/build
COPY Caddyfile /etc/caddy/Caddyfile

RUN frankenphp validate --config /etc/caddy/Caddyfile

RUN useradd --system --uid 10001 --user-group --home-dir /app appuser \
    && install -d -o appuser -g appuser /config/caddy /data/caddy \
    && chown -R appuser:appuser /app/storage /app/bootstrap/cache \
    && setcap -r /usr/local/bin/frankenphp

ENV SERVER_NAME=:8080 \
    APP_ENV=production \
    APP_DEBUG=false \
    LOG_CHANNEL=stderr \
    CACHE_STORE=array \
    SESSION_DRIVER=cookie \
    QUEUE_CONNECTION=sync

USER 10001:10001

EXPOSE 8080

CMD ["--config", "/etc/caddy/Caddyfile", "--adapter", "caddyfile"]
