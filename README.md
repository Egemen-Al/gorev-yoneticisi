# Görev Yöneticisi (Supabase + Jira)

Sade HTML/CSS/JavaScript ile yazılmış, **Supabase** altyapısını kullanan bir görev (to-do) yönetim uygulaması. Proje yönetimi **Jira** üzerinden yapılmıştır.

- **Canlı site:** https://egemen-al.github.io/gorev-yoneticisi/
- **Jira panosu:** https://egemenal.atlassian.net/jira/software/projects/GY/boards/3

## Özellikler
- E-posta/şifre ile kayıt olma, giriş ve çıkış (Supabase Auth)
- Görev ekleme, listeleme, tamamlama ve silme (Supabase Database)
- Öncelik seviyesi (Düşük / Orta / Yüksek)
- Hepsi / Aktif / Tamamlanan filtreleri
- Kayıt olan her kullanıcının e-postası `kullanici_mailleri` tablosuna otomatik yazılır
- Row Level Security: her kullanıcı yalnızca kendi görevlerini ve kendi mail kaydını görür
- RLS test betiği ile güvenlik politikaları doğrulanır (`supabase/rls_test.sql`)

## Veritabanı (ER Diyagramı)

![ER Diyagramı](docs/er-diyagram.png)

```mermaid
erDiagram
    AUTH_USERS ||--|| KULLANICI_MAILLERI : "kayıt olunca otomatik eklenir"
    KULLANICI_MAILLERI ||--o{ TASKS : "sahibidir"

    AUTH_USERS {
        uuid id PK
        text email
        timestamptz created_at
    }
    KULLANICI_MAILLERI {
        uuid user_id PK, FK
        text email UK
        timestamptz created_at
    }
    TASKS {
        bigint id PK
        uuid user_id FK
        text title
        text priority
        boolean is_done
        timestamptz created_at
    }
```

| Tablo | Açıklama | RLS kuralı |
|---|---|---|
| `auth.users` | Supabase Auth'un kendi kullanıcı tablosu | Supabase yönetir |
| `kullanici_mailleri` | Kullanıcıların e-posta adresleri. `auth.users` tablosuna kayıt eklenince tetikleyici (trigger) ile otomatik doldurulur. | Kullanıcı yalnızca kendi kaydını **okur**; ekleme/güncelleme/silme yapamaz |
| `tasks` | Görevler. Her görev bir kullanıcıya aittir (1-N). | Kullanıcı yalnızca kendi görevlerini okur, ekler, günceller ve siler |

## RLS Kontrolü
Supabase **SQL Editor**'de `supabase/rls_test.sql` dosyasını çalıştır. Betik iki gerçek kullanıcıyı taklit ederek 10 kontrol yapar (giriş yapmamış ziyaretçi, başka kullanıcının görevini görme/güncelleme/silme, başkası adına görev ekleme, mail tablosunu değiştirme vb.). Tüm değişiklikler geri alınır; sonuç tablosunda her satır **GEÇTİ** olmalıdır.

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
├── supabase/schema.sql   # Tablolar, tetikleyici + güvenlik politikaları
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
4. RLS'i doğrulamak için `supabase/rls_test.sql` dosyasını da çalıştır.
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
