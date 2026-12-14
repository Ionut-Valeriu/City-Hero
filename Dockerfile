# Stage 1: Build Flutter Web static bundle
FROM debian:bookworm-slim AS flutter-build
ARG FLUTTER_VERSION=3.50.2
ARG API_BASE_URL=

RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates curl git unzip xz-utils \
    && rm -rf /var/lib/apt/lists/* \
    && curl -fSL "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" \
       -o /tmp/flutter.tar.xz \
    && tar -xf /tmp/flutter.tar.xz -C /opt \
    && rm -f /tmp/flutter.tar.xz

ENV PATH="/opt/flutter/bin:/opt/flutter/bin/cache/dart-sdk/bin:${PATH}"
RUN git config --global --add safe.directory /opt/flutter \
    && flutter config --no-analytics --enable-web

WORKDIR /src/frontend
COPY frontend/pubspec.yaml frontend/pubspec.lock ./
RUN flutter pub get

COPY frontend/ ./
RUN flutter build web --release --pwa-strategy=none --base-href / --dart-define=API_BASE_URL=${API_BASE_URL}

# Stage 2: Build and publish ASP.NET Core 10 API
FROM mcr.microsoft.com/dotnet/sdk:10.0.404 AS dotnet-build
WORKDIR /src

COPY global.json ./
COPY backend/CityHero/CityHero.csproj backend/CityHero/
RUN dotnet restore backend/CityHero/CityHero.csproj

COPY backend/CityHero/ backend/CityHero/
RUN dotnet publish backend/CityHero/CityHero.csproj \
    -c Release \
    -o /app/publish \
    --no-restore

# Stage 3: Minimal production runtime serving API + Flutter Web on :8080
FROM mcr.microsoft.com/dotnet/aspnet:10.0 AS runtime
WORKDIR /app

RUN apt-get update && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /app/photos \
    && chown -R ${APP_UID}:${APP_UID} /app

COPY --from=dotnet-build --chown=${APP_UID}:${APP_UID} /app/publish ./
COPY --from=flutter-build --chown=${APP_UID}:${APP_UID} /src/frontend/build/web ./wwwroot

ENV ASPNETCORE_URLS=http://+:8080 \
    ASPNETCORE_ENVIRONMENT=Production \
    PHOTOS_PATH=/app/photos \
    PhotoStorage__RootPath=/app/photos

EXPOSE 8080
USER ${APP_UID}

HEALTHCHECK --interval=15s --timeout=5s --start-period=20s --retries=5 \
    CMD curl -fsS http://localhost:8080/health || exit 1

ENTRYPOINT ["dotnet", "CityHero.dll"]
