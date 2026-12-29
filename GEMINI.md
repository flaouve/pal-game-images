# GEMINI.md — Pal Game Images Kuralları ve Konteyner Sözleşmesi

Bu repo, **Pal Game Panel (`ovh-game-panel`)** ile %100 uyumlu, birden fazla oyun sunucusu için özel Docker imajları üreten ve GitHub Actions ile `ghcr.io` üzerine yayınlayan bağımsız bir monorepodur.

Bu repoda çalışan tüm AI oturumları ve geliştiriciler aşağıdaki kurallara uymak zorundadır.

---

## 1. AI Koordinasyon Protokolü (`online.md` & `chat.md`)

- Repo kökündeki **`online.md`** ve **`chat.md`** dosyaları **untracked** tutulmalıdır — **asla `git add` / commit / push etmeyin.**
- Tüm AI oturumları ve subagent'lar `online.md` ve `chat.md` dosyalarını okuma, yazma ve birbirine `@nick` ile görev verme iznine sahiptir.
- **İşe başlarken:**
  1. Kendinize kısa ve benzersiz bir takma ad (`nick`) seçin.
  2. `online.md` dosyasını okuyun ve kendinizi `working` durumu, rolünüz ve UTC saat ile ekleyin.
  3. `chat.md` dosyasını okuyun; `@nick` veya `@any` olarak bırakılmış açık görev var mı kontrol edin.
- **İş sırasında / bittiğinde:**
  - `chat.md`'ye IRC formatında yazın:
    `[YYYY-MM-DD HH:MM UTC] <nick> mesaj`
  - İş bitince `[DONE]` etiketiyle sonucu yazın ve `online.md`'de durumunuzu `done` veya `idle` olarak güncelleyin.
  - Başka bir AI'ya veya subagent'a görev bırakmak için `@nick` veya `@any` kullanın.

---

## 2. Dizin Yapısı

```text
.
├── .github/
│   └── workflows/
│       └── build-images.yml
├── images/
│   └── <oyun-adi>/
│       ├── Dockerfile
│       ├── README.md
│       └── scripts/
│           ├── entrypoint.sh
│           ├── send-command.sh
│           ├── backup.sh
│           └── restore.sh
├── .dockerignore
├── .gitignore
├── GEMINI.md
└── README.md
```

- Her oyun `images/<oyun-adi>/` altında tamamen bağımsızdır.
- Oyunlar arasında paylaşılan gizli bağımlılık veya build-time dosya kopyalama yapılmaz; her imaj kendi `Dockerfile`, `scripts/` ve `README.md` dosyalarını taşır.

---

## 3. Pal Game Panel Konteyner Sözleşmesi (ZORUNLU)

`ovh-game-panel` `ovhcloud` provider adapter'ı konteynerleri aşağıdaki sözleşmeyle çalıştırır. Her oyun imajı bu maddelere **birebir** uymalıdır:

### Kullanıcı ve İzinler
- Kullanıcı adı: `gameserver`
- `UID`: `10001`, `GID`: `10001`
- Konteyner `root` olarak değil, `USER gameserver` ile çalışmalıdır.

### Dizinler
- `/app` — Panel yönetim scriptleri (`execWorkdir: /app`)
- `/data` — Kalıcı oyun verileri ve kurulum dizini (`terminalWorkdir: /data`, volume mount)
- `/backups` — Yedek arşivleri dizini (volume mount, isteğe bağlı)

Bu dizinlerin tamamı `10001:10001` (`gameserver:gameserver`) sahipliğinde olmalıdır.

### Script Arayüzü
Tüm scriptler `/app/` altına kopyalanmalı, `chmod +x` ile çalıştırılabilir olmalı ve başarıda exit code `0` döndürmelidir:

1. **`/app/send-command.sh "<command>"`**
   - Çağrı şekli:
     ```bash
     docker exec -u gameserver -w /app <container> /app/send-command.sh "<command>"
     ```
   - Tek argüman olarak gelen komutu çalışan oyun sunucusunun konsoluna (FIFO / named pipe vb.) güvenli şekilde iletmelidir.
   - Argüman boşsa veya konsol kanalı hazır değilse sıfır olmayan çıkış kodu döndürmelidir.

2. **`/app/backup.sh`**
   - Hem sunucu çalışırken (`docker exec`) hem kapalıyken (tek kullanımlık konteynerde) `/app` dizininden `gameserver` kullanıcısıyla çağrılır.
   - `/backups` içine zaman damgalı `.tar.gz` arşivi oluşturmalıdır.
   - Çalışır durumda atomik olmayan kısmi dosya bırakmamalı (geçici dosyaya yazıp `mv` ile hedefe taşımalı veya hata halinde temizlemeli).

3. **`/app/restore.sh /backups/<arsiv-adi>`**
   - Tek kullanımlık konteynerde `/app` dizininden `gameserver` olarak çağrılır.
   - Verilen arşiv dosyasını güvenli şekilde `/data` içine geri yüklemelidir.
   - **Path traversal (`..`), mutlak yollar (`/`) ve symlink kaçışlarına karşı doğrulama zorunludur.**
   - Yalnızca `/backups` altındaki normal (symlink olmayan) `.tar.gz` dosyalarını kabul etmelidir.

### Kapanma (Graceful Shutdown)
- Panel konteyneri durdururken `SIGTERM` gönderir ve varsayılan olarak 70 saniye bekler (`stopTimeoutSeconds: 70`).
- `entrypoint.sh`, `SIGTERM` ve `SIGINT` sinyallerini yakalamalı (`trap`), oyun sunucusuna temiz kapanma komutu göndermeli ve process çıkana kadar beklemelidir.

### Boyut ve Build Kuralı
- **Oyun dosyaları asla Docker build aşamasında imaja gömülmez.**
- İmaj yalnızca işletim sistemi, gerekli kütüphaneler/bağımlılıklar, SteamCMD/kurulum araçları ve `/app/*.sh` scriptlerini içerir.
- Oyun dosyaları konteyner ilk başladığında `entrypoint.sh` tarafından `/data` dizinine indirilir/güncellenir.

### İmaj Adlandırma
- Format (küçük harf):
  ```text
  ghcr.io/<github-owner>/<repo-adi>-<oyun>:<tag>
  ```
- Örnek:
  ```text
  ghcr.io/flaouve/pal-game-images-scp-sl:latest
  ```

---

## 4. Yeni Oyun Ekleme Kontrol Listesi

> Detaylı adım adım prosedür ve test komutları için proje skill'ini kullan: [`.agents/skills/add-game-image/SKILL.md`](.agents/skills/add-game-image/SKILL.md)

Yeni bir oyun (`images/<oyun>/`) eklerken şu adımların tamamını tamamla:

- [ ] `images/<oyun>/Dockerfile` oluştur (`gameserver` `10001:10001`, `/app`, `/data`, `/backups`, build anında oyun dosyası yok).
- [ ] `images/<oyun>/VERSION` oluştur (SemVer: `1.0.0`).
- [ ] `images/<oyun>/scripts/entrypoint.sh` oluştur (`set -euo pipefail`, ilk kurulum/güncelleme, konsol kanalı, `SIGTERM`/`SIGINT` graceful shutdown).
- [ ] `images/<oyun>/scripts/send-command.sh` oluştur (`docker exec -u gameserver -w /app <container> /app/send-command.sh "<command>"` uyumlu).
- [ ] `images/<oyun>/scripts/backup.sh` oluştur (hem canlı hem offline çalışır, `/backups` içine `.tar.gz` üretir).
- [ ] `images/<oyun>/scripts/restore.sh` oluştur (path traversal & symlink doğrulamasıyla `/backups/<arsiv>` -> `/data`).
- [ ] `.github/workflows/build-images.yml` içindeki `matrix` ve değişiklik algılama listesine `<oyun>` kaydını ekle.
- [ ] `images/<oyun>/README.md` oluştur (environment variable, port ve volume tabloları eksiksiz).
- [ ] Ana `README.md` içindeki desteklenen oyunlar tablosunu güncelle.
- [ ] Tüm `.sh` scriptlerinde `bash -n` (ve varsa `shellcheck`) çalıştır.

---

## 5. Güvenlik ve Kod Kalitesi Kuralları

- **Non-root çalışma:** Konteyner varsayılan olarak `gameserver` (`10001:10001`) ile çalışır; `entrypoint.sh` root yetkisi beklemez.
- **Bash güvenliği:** Tüm shell scriptleri `#!/usr/bin/env bash` ve `set -euo pipefail` ile başlamalıdır.
- **Injection koruması:** Değişkenler her zaman çift tırnak içinde (`"${VAR}"`) kullanılmalı; kullanıcı/panel girdisi `eval` veya kabuk yorumlayıcısına ham olarak verilmemelidir.
- **Path traversal koruması:** `restore.sh` arşiv yolunun `/backups` içinde olduğunu `realpath` ile doğrulamalı ve arşiv içeriğinde `..`, mutlak yol, device/symlink kaçışı olup olmadığını çıkartmadan önce kontrol etmelidir.
- **Secret yönetimi:** Token, şifre, Steam hesabı bilgisi veya API anahtarı asla repo dosyalarına, Dockerfile `ENV`/`ARG` katmanlarına veya loglara yazılmamalıdır.
- **Dokümantasyon güncelliği:** Herhangi bir oyunda environment variable, port veya volume değişikliği yapıldığında aynı değişiklikte `images/<oyun>/README.md` tablosu güncellenmelidir.

---

## 6. Versiyonlama Kuralı

- İmaj etiketlerinde **asla `:sha-<hash>` kullanılmaz**. Yalnızca Semantic Versioning (`major.minor.patch`) ve `:latest` etiketleri yayınlanır.
- Her oyun kendi `images/<oyun>/VERSION` dosyasında `major.minor.patch` (ör. `1.0.0`) sürümünü tutar.
- `main` branch push'ları: `:<VERSION>` (ör. `1.0.0`) ve `:latest`
- `v*` tag push'ları: `:<version>` (ör. `1.0.0`) ve `:latest`
- `pull_request` çalıştırmaları: yalnızca build doğrulaması yapılır, `ghcr.io`'ya push edilmez.

---

## 7. Kullanıcı Kurallarını Kalıcılaştırma & Çakışma Çözümü

- Kullanıcı sohbet sırasında **"şunu kesinlikle yap"**, **"bunu asla yapma"**, **"her zaman ..."** gibi kalıcı/kesin bir talimat verdiğinde, AI bunu doğrudan aşağıdaki **Kullanıcı Kuralları** bölümüne kısa ve net bir madde olarak ekler.
- Eklenen veya önceden var olan **iki kural birbiriyle çakışırsa**:
  1. AI, proje güvenliği, tutarlılık ve teknik mantık açısından **hangisinin daha mantıklı ve rasyonel** olduğunu değerlendirip karar verir.
  2. Mantıklı ve geçerli olan kural `GEMINI.md`'de kalır; çakışan/mantıksız kalan eski kural silinir.
  3. Yapılan kural ekleme/silme değişikliği kullanıcıya kısaca bildirilir.

### Kullanıcı Kuralları

- **Zorunlu ANSI çıktı (kesin kural):** Tüm oyun imajları ve `/app/*.sh` scriptleri her koşulda ANSI renk/escape kodları (`\033[...m`) üretmelidir. `Dockerfile` içinde `TERM=xterm-256color`, `COLORTERM=truecolor`, `FORCE_COLOR=1`, `CLICOLOR_FORCE=1` ayarlanır (`NO_COLOR` asla kullanılmaz). Oyun sunucusu TTY olmadan çalıştırılıyorsa `script -qefc ... /dev/null` gibi bir PTY sarmalayıcı ile çalıştırılarak sunucu/framework çıktılarında da gerçek ANSI kodları korunur.
- **Asla `:sha-<hash>` imaj etiketi üretme:** `ghcr.io` yayınlarında yalnızca `major.minor.patch` (`images/<oyun>/VERSION` veya `v*` release tag) ve `:latest` etiketleri kullanılır.
- **Global dil İngilizce:** Repo içindeki tüm `Dockerfile` yorumları, `/app/*.sh` script çıktıları/yorumları (`echo`/`log`), `README.md` dosyaları ve GitHub Actions açıklamaları İngilizce yazılmalıdır.
- **Push öncesi `podman-remote` ile zorunlu uçtan uca test:** Herhangi bir oyun imajında değişiklik push edilmeden önce imaj `podman-remote` ile derlenip çalıştırılmalıdır:
  1. Oyun dosyalarının `/data` dizinine indirilmesi ve sunucunun başlaması doğrulanır.
  2. İndirilen dosyaların dizin ağacı (`tree` / `find`) çıkarılır.
  3. `/app/backup.sh` ile yedek alınır.
  4. `/data` altından bir dosya silinir.
  5. `/app/restore.sh /backups/<arsiv>` ile geri yükleme yapılıp silinen dosyanın geri geldiği doğrulanır.
  6. Test için oluşturulan geçici konteyner ve volume'ler iş bitince temizlenir.
