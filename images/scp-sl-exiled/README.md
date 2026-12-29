# SCP: Secret Laboratory (EXILED)

Pal Game Panel (`ovh-game-panel`) ile %100 uyumlu, **EXILED framework** kurulu **SCP: Secret Laboratory Dedicated Server** (Steam App ID `996560`) Docker imajı.

> Oyun dosyaları ve EXILED framework'ü Docker build aşamasında imaja gömülmez; konteyner başlangıcında `/data` dizinine indirilir/güncellenir.

## İmaj Adresi

```text
ghcr.io/flaouve/pal-game-images-scp-sl-exiled:latest
```

## Environment Variables

| Değişken | Varsayılan | Açıklama |
| --- | --- | --- |
| `SERVER_PORT` | `7777` | Oyun sunucusunun dinleyeceği UDP port numarası (`1-65535`). |
| `AUTO_UPDATE` | `true` | `true` ise başlangıçta SteamCMD ile `/data` dizini güncellenir (`LocalAdmin` yoksa her durumda indirilir). |
| `VALIDATE_ON_UPDATE` | `false` | `true` ise SteamCMD güncellemesine `validate` parametresi eklenir. |
| `STEAM_BETA` | `""` | İsteğe bağlı Steam beta branch adı (ör. `public-beta`). Boşsa varsayılan `public` sürümü indirilir. |
| `STEAM_BETA_PASSWORD` | `""` | Seçilen Steam beta branch parola gerektiriyorsa kullanılır (loglara yazılmaz). |
| `EXILED_AUTO_UPDATE` | `true` | `true` ise başlangıçta resmi `Exiled.Installer-Linux` ile EXILED kurulur/güncellenir (`/data/config/EXILED` yoksa her durumda kurulur). |
| `EXILED_VERSION` | `""` | İsteğe bağlı EXILED hedef sürümü (ör. `9.15.3`). Boş veya `latest` ise en güncel sürüm kurulur. |
| `EXILED_PRE_RELEASE` | `false` | `true` ise EXILED pre-release/beta sürümleri de dahil edilir (`--pre-releases`). |
| `SERVER_CONFIG_DIR` | `/data/config` | Kalıcı SCP:SL ve EXILED yapılandırma kök dizini (`XDG_CONFIG_HOME` ve `--appdata` buraya yönlendirilir). |
| `SCP_SL_EXTRA_ARGS` | `""` | `LocalAdmin`'e iletilecek ek başlatma argümanları. |
| `ACCEPT_SCPSL_EULA` | `TRUE` | `LocalAdmin` EULA kabul ortam değişkeni. |

## Portlar

| Port | Protokol | Açıklama |
| --- | --- | --- |
| `7777` | `UDP` | Varsayılan SCP:SL oyun portu (`SERVER_PORT` ile değiştirilebilir). |

## Volume / Mount Noktaları

| Konteyner Yolu | Açıklama |
| --- | --- |
| `/data` | Kalıcı oyun dosyaları, `LocalAdmin` ve yapılandırma (`config/`). |
| `/backups` | `backup.sh` / `restore.sh` tarafından kullanılan `.tar.gz` yedek dizini. |

## Yönetim Scriptleri (`/app`)

| Script | Kullanım | Açıklama |
| --- | --- | --- |
| `/app/send-command.sh` | `docker exec -u gameserver -w /app <container> /app/send-command.sh "<command>"` | Çalışan `LocalAdmin` konsoluna FIFO üzerinden tek satır komut gönderir. |
| `/app/backup.sh` | `docker exec -u gameserver -w /app <container> /app/backup.sh` | `/data` içeriğini `/backups/scp-sl-exiled-backup-<timestamp>.tar.gz` olarak yedekler (canlı ve offline çalışır). |
| `/app/restore.sh` | `/app/restore.sh /backups/<arsiv>.tar.gz` | Path traversal ve symlink doğrulamasıyla yedeği `/data` içine geri yükler. |
