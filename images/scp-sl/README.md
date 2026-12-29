# SCP: Secret Laboratory (Vanilla)

Pal Game Panel (`ovh-game-panel`) ile %100 uyumlu, vanilla **SCP: Secret Laboratory Dedicated Server** (Steam App ID `996560`) Docker imajı.

> Bu sürüm yalnızca vanilla SCP:SL içerir (EXILED / LabAPI / plugin yok).

## İmaj Adresi

```text
ghcr.io/flaouve/pal-game-images-scp-sl:latest
```

## Environment Variables

| Değişken | Varsayılan | Açıklama |
| --- | --- | --- |
| `SERVER_PORT` | `7777` | Oyun sunucusunun dinleyeceği UDP port numarası (`1-65535`). |
| `AUTO_UPDATE` | `true` | `true` ise başlangıçta SteamCMD ile `/data` dizini güncellenir (`LocalAdmin` yoksa her durumda indirilir). |
| `VALIDATE_ON_UPDATE` | `false` | `true` ise SteamCMD güncellemesine `validate` parametresi eklenir. |
| `STEAM_BETA` | `""` | İsteğe bağlı Steam beta branch adı (ör. `public-beta`). Boşsa varsayılan `public` sürümü indirilir. |
| `STEAM_BETA_PASSWORD` | `""` | Seçilen Steam beta branch parola gerektiriyorsa kullanılır (loglara yazılmaz). |
| `SERVER_CONFIG_DIR` | `/data/config` | Kalıcı SCP:SL yapılandırma kök dizini (`XDG_CONFIG_HOME` buraya yönlendirilir). |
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
| `/app/backup.sh` | `docker exec -u gameserver -w /app <container> /app/backup.sh` | `/data` içeriğini `/backups/scp-sl-backup-<timestamp>.tar.gz` olarak yedekler (canlı ve offline çalışır). |
| `/app/restore.sh` | `/app/restore.sh /backups/<arsiv>.tar.gz` | Path traversal ve symlink doğrulamasıyla yedeği `/data` içine geri yükler. |
