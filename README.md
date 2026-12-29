# Pal Game Images

**Pal Game Panel (`ovh-game-panel`)** ile %100 uyumlu, birden fazla oyun sunucusu için özel Docker imajları üreten ve GitHub Actions ile GitHub Container Registry (`ghcr.io`) üzerine yayınlayan monorepo.

## Desteklenen Oyunlar

| Oyun | Dizin | İmaj Adresi | Varsayılan Port |
| --- | --- | --- | --- |
| SCP: Secret Laboratory (Vanilla) | [`images/scp-sl`](images/scp-sl/README.md) | `ghcr.io/flaouve/pal-game-images-scp-sl:latest` | `7777/udp` |
| SCP: Secret Laboratory (EXILED) | [`images/scp-sl-exiled`](images/scp-sl-exiled/README.md) | `ghcr.io/flaouve/pal-game-images-scp-sl-exiled:latest` | `7777/udp` |

## Konteyner Sözleşmesi Özeti

Tüm imajlar şu ortak kurallara uyar (detaylar için [`GEMINI.md`](GEMINI.md)):

- Kullanıcı: `gameserver` (`10001:10001`, non-root)
- Dizinler:
  - `/app` — Panel yönetim scriptleri (`send-command.sh`, `backup.sh`, `restore.sh`)
  - `/data` — Kalıcı oyun dosyaları ve yapılandırma (volume mount)
  - `/backups` — Yedek arşivleri (`.tar.gz`, volume mount)
- Oyun dosyaları Docker build aşamasında imaja gömülmez; ilk açılışta `/data` dizinine indirilir.
- `SIGTERM` / `SIGINT` sinyallerinde temiz kapanma uygulanır (`stopTimeoutSeconds: 70`).

## Geliştirme ve Yayınlama

- `main` push: Değişen oyun imajları `:sha-<short>` ve `:latest` etiketleriyle `ghcr.io`'ya yayınlanır.
- `v*` tag push (ör. `v1.0.0`): `:1.0.0` ve `:latest` etiketleriyle yayınlanır.
- `pull_request`: Push yapılmadan yalnızca build doğrulaması çalıştırılır.
- Manuel tetikleme: GitHub Actions -> **Build and Publish Game Images** -> **Run workflow** ile belirli bir oyun veya `all` seçilebilir.
