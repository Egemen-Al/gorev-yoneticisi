# Görev Yöneticisi (Supabase + Jira)

Sade HTML/CSS/JavaScript ile yazılmış, **Supabase** altyapısını kullanan bir görev (to-do) yönetim uygulaması. Proje yönetimi **Jira** üzerinden yapılmıştır.

- **Canlı site:** https://egemen-al.github.io/gorev-yoneticisi/
- **Jira panosu:** https://egemenal.atlassian.net/jira/software/projects/GY/boards/3

## Özellikler
- E-posta/şifre ile kayıt olma, giriş ve çıkış (Supabase Auth)
- Görev ekleme, listeleme, düzenleme (başlık, öncelik, kategori, son tarih), tamamlama ve silme
- Kategoriler: kullanıcı kendi kategorilerini (renkli) oluşturur, görevleri kategoriye göre filtreler
- Son tarih: geciken / bugün / bu hafta durumları otomatik hesaplanır
- Görevlere yorum (not) yazma
- **Rapor ekranı:** veriler `v_kategori_raporu` ve `v_gorev_detay` View'larından gelir
- Hepsi / Yapılacak / Tamamlanan filtreleri
- 9 tema (Varsayılan, Koyu, Okyanus, Orman, Karpuz, Mor, Gül, Gece, Kızıl): seçim yalnızca tarayıcıda (localStorage) saklanır, veritabanına yazılmaz
- Row Level Security: her tabloda açık, her kullanıcı yalnızca kendi verisini görür

## Teslim Listesi Karşılığı
| İstenen | Projede |
|---|---|
| En az 4 tablo, PK ve FK ile | `kullanici_mailleri`, `kategoriler`, `tasks`, `yorumlar` (ER diyagramına bak) |
| En az 2 CHECK kuralı | 5 adet: `tasks.title` (1–200), `tasks.priority`, `kategoriler.ad` (1–50), `kategoriler.renk` (#RRGGBB), `yorumlar.icerik` (1–500) |
| 30+ satır örnek veri | `supabase/ornek_veri.sql`: 5 kategori + 22 görev + 12 yorum = 39 satır |
| 8 sorgu: JOIN, GROUP BY + HAVING, CASE, alt sorgu, CTE | `supabase/sorgular.sql` |
| En az 2 View | `v_gorev_detay`, `v_kategori_raporu` |
| Her tabloda RLS ve politika | `supabase/schema.sql` (4 tabloda 13 politika), test: `supabase/rls_test.sql` |
| Listeleme ekranı, ekleme formu, güncelleme/silme | Görevler ekranı (göreve tıklayınca düzenleme + yorumlar açılır) |
| View'dan beslenen rapor ekranı | Rapor sekmesi |
| Bonus: kullanıcı girişi | Supabase Auth ile kayıt/giriş |

## Veritabanı (ER Diyagramı)

![ER Diyagramı](docs/er-diyagram.png)

```mermaid
erDiagram
    AUTH_USERS ||--|| KULLANICI_MAILLERI : "kayıt olunca otomatik eklenir"
    KULLANICI_MAILLERI ||--o{ KATEGORILER : "sahibidir"
    KULLANICI_MAILLERI ||--o{ TASKS : "sahibidir"
    KULLANICI_MAILLERI ||--o{ YORUMLAR : "yazar"
    KATEGORILER |o--o{ TASKS : "gruplar"
    TASKS ||--o{ YORUMLAR : "yorum alır"

    AUTH_USERS {
        uuid id PK
        text email
    }
    KULLANICI_MAILLERI {
        uuid user_id PK, FK
        text email UK
        timestamptz created_at
    }
    KATEGORILER {
        bigint id PK
        uuid user_id FK
        text ad "CHECK 1-50"
        text renk "CHECK #RRGGBB"
        timestamptz created_at
    }
    TASKS {
        bigint id PK
        uuid user_id FK
        bigint kategori_id FK
        text title "CHECK 1-200"
        text priority "CHECK dusuk/orta/yuksek"
        boolean is_done
        date son_tarih
        timestamptz created_at
    }
    YORUMLAR {
        bigint id PK
        bigint gorev_id FK
        uuid user_id FK
        text icerik "CHECK 1-500"
        timestamptz created_at
    }
```

| Tablo | Açıklama | RLS kuralı |
|---|---|---|
| `kullanici_mailleri` | Kullanıcıların e-posta adresleri. `auth.users` tablosuna kayıt eklenince tetikleyici (trigger) ile otomatik doldurulur. | Yalnızca kendi kaydını **okur**; yazamaz |
| `kategoriler` | Kullanıcının kategorileri (Okul, İş, Ev...). Bir kategoride çok görev olur (1-N). | Kendi kategorilerini okur, ekler, günceller, siler |
| `tasks` | Görevler. `kategori_id` ile kategoriye bağlanır; görev yalnızca sahibinin kategorisine bağlanabilir. | Kendi görevlerini okur, ekler, günceller, siler |
| `yorumlar` | Görevlere yazılan notlar. Bir görevin çok yorumu olur (1-N). | Kendi yorumlarını okur/siler; yalnızca **kendi görevine** yorum ekleyebilir |

| View | İçerik |
|---|---|
| `v_gorev_detay` | Görev + kategori adı/rengi + yorum sayısı + `CASE` ile hesaplanan durum (gecikti, bugün, bu hafta...) |
| `v_kategori_raporu` | Kategori başına toplam, tamamlanan, aktif, geciken, yüksek öncelikli görev sayısı ve tamamlanma yüzdesi |

View'lar `security_invoker = true` ile tanımlıdır; yani sorgulayan kullanıcının RLS kurallarıyla çalışır ve herkes yalnızca kendi verisinin raporunu görür.

## SQL Dosyaları
| Dosya | Ne yapar |
|---|---|
| `supabase/schema.sql` | Tablolar, CHECK kuralları, tetikleyici, View'lar, izinler ve RLS politikaları (tekrar çalıştırılabilir) |
| `supabase/adim_adim/01…05_*.sql` | `schema.sql`'in tablo tablo bölünmüş hali (01 kullanici_mailleri, 02 kategoriler, 03 tasks, 04 yorumlar, 05 View'lar); Supabase SQL Editor'de aynı adlarla kayıtlı |
| `supabase/ornek_veri.sql` | 39 satır örnek veri ekler (ilk kayıtlı kullanıcıya ya da dosyada yazılan e-postaya) |
| `supabase/sorgular.sql` | 8 rapor sorgusu: JOIN, LEFT JOIN, GROUP BY + HAVING (2), CASE, alt sorgu, CTE (2) |
| `supabase/rls_test.sql` | 21 adımlı RLS testi (4 tablo + 2 View); her satır **GEÇTİ** olmalı |

## Kullanılan Teknolojiler
| Alan | Teknoloji |
|---|---|
| Arayüz | HTML, CSS, JavaScript |
| Backend / Veritabanı | Supabase (PostgreSQL + Auth) |
| Proje Yönetimi | Jira |
| Versiyon Kontrol | Git & GitHub |

## Proje Yapısı
```
├── index.html            # Sayfa yapısı
├── style.css             # Tasarım
├── app.js                # Uygulama mantığı (Supabase işlemleri)
├── config.js             # Supabase URL ve publishable key
├── supabase/schema.sql   # Tablolar, View'lar, tetikleyici + güvenlik politikaları
├── supabase/ornek_veri.sql # 30+ satır örnek veri
├── supabase/sorgular.sql # 8 rapor sorgusu
├── supabase/rls_test.sql # RLS kontrol betiği
├── docs/er-diyagram.png  # ER diyagramı (kaynağı: docs/er-diyagram.dot)
└── jira/jira-gorevler.csv# Jira'ya içe aktarılacak görevler
```

---

## Kurulum

### 1) Supabase
1. https://supabase.com → **Start your project** → GitHub ile giriş yap.
2. **New project** oluştur (bölge: Frankfurt / Central EU).
3. Sol menü **SQL Editor** → `supabase/schema.sql` içeriğini yapıştır → **Run**. (Dosya tekrar çalıştırılabilir.)
4. Sitede bir hesap oluşturduktan sonra `supabase/ornek_veri.sql` ile örnek verileri ekle, `supabase/rls_test.sql` ile RLS'i doğrula.
5. **Project Settings → API Keys** sayfasından `Project URL` ve `publishable` anahtarını kopyala, `config.js` dosyasına yapıştır.
6. (İsteğe bağlı) Test kolaylığı için **Authentication → Sign In / Providers → Email** altında *Confirm email* seçeneğini kapatabilirsin.

### 2) Çalıştırma
`index.html` dosyasını tarayıcıda açman yeterli. Ya da VS Code'da **Live Server** eklentisiyle aç.

### 3) Jira
1. https://www.atlassian.com/software/jira/free → ücretsiz hesap aç.
2. **Create project → Scrum** (veya Kanban) şablonu → proje adı: `Görev Yöneticisi`.
3. Görevleri içe aktar: sağ üst **Settings → System → External System Import → CSV** → `jira/jira-gorevler.csv` dosyasını seç, alanları eşleştir (Summary, Issue Type, Description, Priority, Labels).
4. **Ekip üyesi ekleme:** Proje içinde **Project settings → Access (People) → Add people** → e-posta adresini yaz → rol: *Member* (veya *Viewer*) → **Add**. Alternatif: sol alttaki **+ Invite people** butonu.
5. Görevleri sprint'e ekle, ilerledikçe *To Do → In Progress → Done* olarak taşı.
6. (İsteğe bağlı) GitHub bağlantısı: **Apps → Explore more apps → "GitHub for Jira"** kur. Commit mesajlarına Jira anahtarı yazarsan (ör. `GY-4 giriş ekranı eklendi`) commit'ler ilgili görevde görünür.

### 4) GitHub
```bash
git init
git add .
git commit -m "İlk sürüm: Supabase görev yöneticisi"
git branch -M main
git remote add origin https://github.com/KULLANICI_ADIN/gorev-yoneticisi.git
git push -u origin main
```
Yayınlamak için: depo **Settings → Pages → Branch: main / root → Save**. Birkaç dakika sonra site `https://KULLANICI_ADIN.github.io/gorev-yoneticisi/` adresinde açılır. Sonrasında Supabase'de **Authentication → URL Configuration → Site URL** alanına bu adresi gir.

> Not: `anon` anahtarı herkese açık olacak şekilde tasarlanmıştır; veriler RLS politikalarıyla korunur. `service_role` anahtarını **asla** koda koyma.
