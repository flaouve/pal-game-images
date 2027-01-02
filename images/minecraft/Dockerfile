FROM docker.io/library/eclipse-temurin:25-jre-noble

ENV DEBIAN_FRONTEND=noninteractive \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    TERM=xterm-256color \
    COLORTERM=truecolor \
    FORCE_COLOR=1 \
    CLICOLOR_FORCE=1 \
    HOME=/home/gameserver \
    SERVER_TYPE=purpur \
    MINECRAFT_VERSION=latest \
    SERVER_BUILD=latest \
    CUSTOM_JAR_URL="" \
    SERVER_PORT=25565 \
    SERVER_MEMORY=2G \
    EULA=TRUE \
    AUTO_UPDATE=true \
    USE_AIKAR_FLAGS=true \
    SYNC_SERVER_PROPERTIES=true \
    JVM_EXTRA_ARGS="" \
    SERVER_EXTRA_ARGS="" \
    MODRINTH_API_URL=https://api.modrinth.com/v2 \
    CONSOLE_FIFO=/tmp/minecraft-console.in

# Install runtime utilities (jq for API JSON parsing, util-linux for PTY script wrapper)
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        jq \
        tar \
        gzip \
        coreutils \
        procps \
        util-linux \
        tzdata \
    && rm -rf /var/lib/apt/lists/*

# Pal Game Panel contract: gameserver (10001:10001)
RUN groupadd --gid 10001 gameserver \
    && useradd --uid 10001 --gid 10001 --create-home --home-dir /home/gameserver --shell /bin/bash gameserver \
    && mkdir -p /app /data /backups /data/plugins \
    && chown -R gameserver:gameserver /app /data /backups /home/gameserver

# Copy panel contract scripts and plugin management helpers
COPY --chown=gameserver:gameserver scripts/entrypoint.sh /app/entrypoint.sh
COPY --chown=gameserver:gameserver scripts/send-command.sh /app/send-command.sh
COPY --chown=gameserver:gameserver scripts/backup.sh /app/backup.sh
COPY --chown=gameserver:gameserver scripts/restore.sh /app/restore.sh
COPY --chown=gameserver:gameserver scripts/plugins-list.sh /app/plugins-list.sh
COPY --chown=gameserver:gameserver scripts/plugin-enable.sh /app/plugin-enable.sh
COPY --chown=gameserver:gameserver scripts/plugin-disable.sh /app/plugin-disable.sh
COPY --chown=gameserver:gameserver scripts/modrinth-search.sh /app/modrinth-search.sh
COPY --chown=gameserver:gameserver scripts/modrinth-install.sh /app/modrinth-install.sh

RUN chmod 0755 \
    /app/entrypoint.sh \
    /app/send-command.sh \
    /app/backup.sh \
    /app/restore.sh \
    /app/plugins-list.sh \
    /app/plugin-enable.sh \
    /app/plugin-disable.sh \
    /app/modrinth-search.sh \
    /app/modrinth-install.sh

USER gameserver
WORKDIR /app

EXPOSE 25565/tcp 25565/udp

VOLUME ["/data", "/backups"]

STOPSIGNAL SIGTERM

ENTRYPOINT ["/app/entrypoint.sh"]
