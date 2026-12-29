FROM debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    TERM=xterm-256color \
    COLORTERM=truecolor \
    FORCE_COLOR=1 \
    CLICOLOR_FORCE=1 \
    HOME=/home/gameserver \
    SERVER_PORT=7777 \
    AUTO_UPDATE=true \
    VALIDATE_ON_UPDATE=false \
    STEAM_BETA="" \
    STEAM_BETA_PASSWORD="" \
    EXILED_AUTO_UPDATE=true \
    EXILED_VERSION="" \
    EXILED_PRE_RELEASE=false \
    SERVER_CONFIG_DIR=/data/config \
    SCP_SL_EXTRA_ARGS="" \
    ACCEPT_SCPSL_EULA=TRUE \
    CONSOLE_FIFO=/tmp/scpsl-console.in

# SteamCMD (32-bit), SCP:SL LocalAdmin (.NET), and EXILED installer dependencies
RUN dpkg --add-architecture i386 \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        tar \
        gzip \
        coreutils \
        procps \
        tzdata \
        lib32gcc-s1 \
        lib32stdc++6 \
        libicu72 \
        libssl3 \
        zlib1g \
    && rm -rf /var/lib/apt/lists/*

# Pal Game Panel contract: gameserver (10001:10001)
RUN groupadd --gid 10001 gameserver \
    && useradd --uid 10001 --gid 10001 --create-home --home-dir /home/gameserver --shell /bin/bash gameserver \
    && mkdir -p /app /data /backups /opt/steamcmd /home/gameserver/.config \
    && chown -R gameserver:gameserver /app /data /backups /opt/steamcmd /home/gameserver

# Install SteamCMD (game and EXILED files are NOT downloaded at build time)
RUN curl -fsSL "https://steamcdn-a.akamaihd.net/client/installer/steamcmd_linux.tar.gz" \
        | tar -xzf - -C /opt/steamcmd \
    && chown -R gameserver:gameserver /opt/steamcmd

# Copy management scripts
COPY --chown=gameserver:gameserver scripts/entrypoint.sh /app/entrypoint.sh
COPY --chown=gameserver:gameserver scripts/send-command.sh /app/send-command.sh
COPY --chown=gameserver:gameserver scripts/backup.sh /app/backup.sh
COPY --chown=gameserver:gameserver scripts/restore.sh /app/restore.sh

RUN chmod 0755 /app/entrypoint.sh /app/send-command.sh /app/backup.sh /app/restore.sh

USER gameserver
WORKDIR /app

EXPOSE 7777/udp

VOLUME ["/data", "/backups"]

STOPSIGNAL SIGTERM

ENTRYPOINT ["/app/entrypoint.sh"]
