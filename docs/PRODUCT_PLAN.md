# Hiyori (日和) Product Plan

## Ringkasan

Hiyori adalah aplikasi Android local-first untuk immersion bahasa Jepang dan Mandarin melalui video, subtitle interaktif, kamus offline, serta sentence mining. Produk ini mengambil inspirasi alur belajar Miteiru dan pengalaman mobile jidoujisho, tetapi dibangun ulang dengan Flutter, Kotlin, dan Media3 tanpa menyalin source code atau aset kedua proyek.

Target rilis pertama adalah MVP yang stabil untuk Android 8.0 ke atas. Pengguna dapat membuka video lokal, memasukkan subtitle, mengetuk kata, membaca pelafalan dan arti, lalu menyimpan konteks menjadi kartu. Setelah MVP, fokus berpindah ke tokenizer dan kamus produksi, subtitle tertanam, persistence, dan integrasi AnkiDroid.

Keputusan utama:

- **Local-first:** video, riwayat, kamus, dan kartu tetap berada di perangkat.
- **Dua bahasa:** Jepang dan Mandarin memiliki language engine terpisah di balik antarmuka yang sama.
- **Mobile-first:** player dan subtitle menjadi layar utama, bukan sekadar pelengkap perpustakaan media.
- **Distribusi modular:** kamus dan data linguistik besar dipasang sebagai language pack agar APK dasar tetap ringan.
- **Implementasi bersih:** referensi upstream dipakai untuk riset produk dan UX, bukan sebagai sumber kode.

## 1. Masalah yang Diselesaikan

Pelajar bahasa yang menggunakan anime, drama, film, atau video lokal biasanya harus berpindah antara player, kamus, catatan, dan Anki. Alur ini mengganggu immersion dan membuat sentence mining lambat. Tool desktop seperti Miteiru menawarkan subtitle interaktif, tetapi tidak melayani penggunaan Android. jidoujisho menunjukkan bahwa alur immersion dapat bekerja di perangkat mobile, tetapi repositorinya telah diarsipkan dan fokus utamanya bahasa Jepang.

Hiyori menggabungkan kebutuhan tersebut menjadi satu alur:

1. Buka video lokal.
2. Muat atau pilih subtitle.
3. Ketuk kata tanpa meninggalkan player.
4. Lihat reading, pinyin/furigana, arti, dan konteks.
5. Simpan kartu dengan sumber dan timestamp.
6. Ekspor ke AnkiDroid atau format portabel.

## 2. Sasaran Produk

### Sasaran utama

- Membuat sesi immersion 20–60 menit tetap nyaman pada layar ponsel dan tablet.
- Memangkas proses lookup menjadi satu ketukan dan proses mining menjadi maksimal dua ketukan tambahan.
- Menyediakan fungsi inti tanpa akun, server, atau koneksi internet.
- Mendukung bahasa Jepang dan Mandarin secara setara pada lapisan player dan kartu.
- Menjaga arsitektur agar bahasa baru dapat ditambahkan sebagai modul di masa depan.

### Bukan sasaran rilis awal

- Streaming dari layanan ber-DRM.
- Sinkronisasi cloud lintas perangkat.
- Kursus, latihan tata bahasa, atau sistem gamifikasi lengkap.
- Social feed atau komunitas publik.
- Penerjemahan subtitle otomatis berbasis server.
- Dukungan iOS, desktop, atau web.

## 3. Pengguna Sasaran

### Persona A: pelajar Jepang tingkat pemula–menengah

- Belajar JLPT N5–N2.
- Menonton anime, drama, vlog, dan materi belajar.
- Membutuhkan furigana, arti cepat, pause-on-lookup, dan ekspor Anki.
- Sering menggunakan subtitle Jepang eksternal dalam SRT atau ASS.

### Persona B: pelajar Mandarin tingkat pemula–menengah

- Belajar HSK 1–6.
- Menonton drama, donghua, berita, atau konten edukasi.
- Membutuhkan segmentasi kata, pinyin, normalisasi simplified/traditional, dan CC-CEDICT.
- Membutuhkan pemisahan kata yang lebih baik daripada pemilihan per karakter.

### Persona C: power user immersion

- Memiliki perpustakaan video lokal besar.
- Membutuhkan shortcut, repeat subtitle, offset, dual subtitle, dan template kartu khusus.
- Mengharapkan semua data dapat diekspor dan dicadangkan.

## 4. Prinsip Pengalaman Pengguna

1. **Video tetap dominan.** Lookup muncul sebagai bottom sheet dan tidak memindahkan pengguna ke layar lain.
2. **Subtitle adalah kontrol belajar.** Kata dapat ditekan, baris dapat diulang, dan transcript dapat dipakai untuk navigasi.
3. **Progressive disclosure.** Arti singkat muncul dahulu; detail kamus, tag, dan konteks tersedia bila dibutuhkan.
4. **Satu tangan.** Tombol penting berada di bagian bawah atau area yang mudah dijangkau.
5. **Tidak mengganggu playback.** Perilaku pause ketika lookup dapat diatur.
6. **Offline harus lengkap.** Tidak ada fungsi inti yang diam-diam memerlukan server.
7. **Teks target selalu jelas.** Reading membantu, tetapi tidak boleh menutupi bentuk asli kata.

## 5. Ruang Lingkup Fitur

### Milestone M0: scaffold fungsional

Status: selesai.

- Host Android Kotlin dengan Flutter sebagai presentation layer tunggal.
- Media3/ExoPlayer untuk video lokal.
- Pemilihan file melalui Storage Access Framework.
- Parser SRT dan sinkronisasi cue terhadap posisi playback.
- Mode bahasa Jepang dan Mandarin.
- Token subtitle interaktif dengan fallback dictionary.
- Dictionary bottom sheet.
- Transcript dan navigasi per cue.
- Mining card dalam memori dan ekspor melalui share sheet.
- Tema gelap serta launcher icon awal.

### Milestone M1: MVP alpha

Status: sedang dikerjakan; `0.7.0-alpha01` menambahkan ASS/SSA/JPSC, pemilihan track subtitle Media3, kontrol player lanjutan, fullscreen, serta player handoff. Target akhir tetap build internal yang bisa dipakai untuk sesi nyata.

- Persistence alpha untuk bahasa, kartu, offset, pause-on-lookup, dan posisi playback: selesai memakai penyimpanan privat aplikasi. Room untuk library, progress terindeks, subtitle, dan migrasi schema: belum.
- Resume playback berdasarkan URI video dan timestamp terakhir: selesai untuk alpha.
- Penanganan error file kosong, format subtitle rusak, dan URI yang tidak lagi valid.
- Kontrol repeat cue, previous/next cue, pause-on-lookup, dan subtitle offset: selesai.
- Parser WebVTT: selesai, termasuk cue ID, settings, NOTE, markup dasar, dan validasi rentang waktu.
- Impor dan ekspor kartu JSON/CSV: selesai untuk alpha, termasuk deduplikasi dan laporan hasil.
- Settings persisten: selesai untuk alpha memakai penyimpanan privat aplikasi; migrasi ke DataStore tetap direncanakan saat schema stabil.
- Unit test parser SRT/WebVTT/ASS/SSA/JPSC, codec kartu, dan mapping cue: selesai untuk jalur JVM saat ini.
- Flutter widget/unit test untuk bootstrap, navigasi, pergantian bahasa, style subtitle, aksi kartu, batas A-B repeat, dan handoff range: selesai untuk shell alpha.
- Android instrumentation test untuk open video, load subtitle, renderer track internal/eksternal, fullscreen handoff, lookup, dan save card: belum.

Kriteria keluar M1:

- Tidak crash pada 30 sesi pengujian video lokal berturut-turut.
- Progress dan kartu tetap tersedia setelah aplikasi ditutup paksa.
- Lookup sampai kartu tersimpan dapat dilakukan maksimal tiga tindakan.
- SRT dengan line ending Windows, Unix, HTML markup, dan nomor cue tidak berurutan berhasil diproses.

### Milestone M2: language packs produksi

- Japanese tokenizer produksi menggunakan library yang lisensinya kompatibel atau native engine terisolasi.
- JMdict untuk definisi dan reading.
- KANJIDIC untuk informasi kanji.
- Dukungan pitch accent sebagai paket opsional setelah audit lisensi dataset.
- Mandarin word segmentation berbasis trie atau tokenizer native.
- CC-CEDICT untuk definisi dan pinyin.
- Konversi simplified/traditional melalui data yang lisensinya kompatibel.
- Pengunduhan pack berversi dengan checksum, ukuran, changelog, dan rollback.
- Pencarian exact, deinflection, prefix, dan fallback per karakter.

Kriteria keluar M2:

- 95% kata dari korpus pengujian internal menghasilkan kandidat lookup.
- Pencarian lokal median di bawah 100 ms pada perangkat kelas menengah.
- Language pack yang gagal diverifikasi tidak pernah diaktifkan.

### Milestone M3: media dan subtitle lanjutan

Status: dimulai lebih awal pada `0.7.0-alpha01`; fondasi ASS/JPSC, track teks Media3, dan fullscreen sudah ada, tetapi validasi perangkat dan fitur mining lanjutan belum selesai.

- Parser ASS/SSA dengan penghilangan styling aman dan pemilahan style JPSC Jepang/Mandarin: selesai untuk alpha.
- Pemilihan dan rendering track subtitle internal MKV/MP4 yang didukung Media3: selesai untuk alpha; ekstraksi cue ke transkrip interaktif belum.
- Pemilihan track audio: belum.
- Dual subtitle target dan terjemahan: belum.
- Fullscreen landscape, seek ±5/10/30 detik, double-tap seek, repeat cue, speed, volume, serta Fit/Zoom/Fill: selesai di source; smoke test perangkat belum.
- Fullscreen handoff untuk posisi, play state, speed, volume, resize, dan subtitle track: selesai di source; instrumentation test belum.
- Rendering ASS akurat untuk positioning, karaoke, typesetting, font attachment, dan efek kompleks: belum; perlu keputusan libass/NDK.
- A-B repeat dan fullscreen control lock: selesai di source; smoke test lifecycle perangkat belum.
- Gesture vertikal volume/brightness, Picture-in-Picture, frame step, dan temporary speed: belum.
- Screenshot frame untuk kartu: belum.
- Pemotongan audio berdasarkan cue dengan padding yang dapat diatur: belum.
- Layout tablet yang dioptimalkan: belum.

### Milestone M4: Anki dan distribusi beta

- Integrasi AnkiDroid melalui API/intent yang tersedia.
- Mapping field dan template deck yang dapat diubah.
- Duplicate detection sebelum ekspor.
- Backup dan restore database beserta referensi media.
- Onboarding dan pemasangan language pack.
- Crash reporting bersifat opt-in dan tidak mengirim judul file media.
- Signed beta APK atau Android App Bundle.
- Privacy policy, attribution, dan dokumentasi lisensi dataset.

## 6. Alur Utama

### Membuka media

1. Pengguna menekan **Open local video**.
2. Android file picker memberi URI dengan izin baca persisten.
3. Hiyori membuat entri library berdasarkan URI, judul, bahasa, dan progress.
4. Jika subtitle belum ada, tombol subtitle ditonjolkan tanpa memblokir playback.

### Lookup kata

1. Posisi player menentukan cue aktif.
2. Language engine melakukan tokenisasi cue.
3. Pengguna mengetuk token.
4. Player berhenti jika pause-on-lookup aktif.
5. Bottom sheet menampilkan reading, arti, tag, dan kalimat.
6. Menutup sheet melanjutkan video jika opsi resume otomatis aktif.

### Membuat kartu

1. Pengguna memilih definisi.
2. Hiyori menyimpan expression, reading, meaning, sentence, bahasa, judul sumber, dan timestamp.
3. Pada milestone media, screenshot dan audio cue ditambahkan.
4. Kartu dapat dibagikan, diekspor, atau dikirim ke AnkiDroid.

## 7. Arsitektur Teknis

### Lapisan aplikasi

| Lapisan | Tanggung jawab | Teknologi |
|---|---|---|
| UI | Player, library, transcript, cards, settings | Flutter, Material UI |
| State | State layar dan event pengguna | Dart `AppState`/`ChangeNotifier`; migrasi ke state layer terpisah direncanakan |
| Media | Playback, track, timeline, screenshot/audio | AndroidX Media3 |
| Android bridge/domain | SAF, lookup, tokenisasi, mining, progress | Kotlin MethodChannel handlers dan interfaces |
| Data | Database, settings, file metadata | Room, DataStore, SAF |
| Language packs | Dictionary, tokenizer, metadata versi | File terverifikasi + engine per bahasa |

### Batas antarmuka penting

`LanguageEngine` harus tetap bebas dari komponen UI dan player. Implementasi bahasa menerima teks serta bahasa, lalu menghasilkan token dan kandidat kamus. Untuk produksi, antarmuka akan diperluas agar mendukung:

- token offset di dalam kalimat;
- beberapa kandidat lookup;
- deinflection;
- bentuk simplified dan traditional;
- frekuensi, level JLPT/HSK, serta pitch accent opsional;
- cancelable lookup pada coroutine dispatcher khusus.

### Model data minimum

- `MediaEntity`: URI, judul, durasi, bahasa, progress, lastOpenedAt.
- `SubtitleEntity`: mediaId, URI atau trackId, format, offsetMs, encoding.
- `MiningCardEntity`: expression, reading, meaning, sentence, source, timestamp, media attachment.
- `DictionaryPackEntity`: bahasa, versi, checksum, status, path.
- `UserSettings`: bahasa default, pause-on-lookup, auto-resume, audio padding, tema.

## 8. Privasi dan Keamanan

- Tidak meminta izin penyimpanan luas; semua akses memakai Storage Access Framework.
- Tidak mengunggah video, subtitle, lookup, atau kartu.
- Telemetri tidak aktif secara default.
- URI media tidak ditulis ke log produksi.
- Language pack diverifikasi dengan SHA-256 dan metadata versi sebelum dipasang.
- File impor diperlakukan sebagai input tidak tepercaya, dibatasi ukurannya, dan diparse tanpa eksekusi markup.
- Backup harus mengecualikan media berhak cipta dan hanya menyimpan metadata atau attachment yang dibuat pengguna.

## 9. Lisensi dan Kepatuhan

Hiyori adalah implementasi baru. Tidak ada source code atau aset jidoujisho dan Miteiru yang boleh disalin tanpa keputusan lisensi eksplisit.

- jidoujisho digunakan sebagai referensi workflow dan UI/UX; repositori berlisensi GPL-3.0.
- Miteiru digunakan sebagai referensi fitur; lisensinya CC BY-NC-SA 4.0 dan membatasi penggunaan komersial.
- JMdict, KANJIDIC, CC-CEDICT, tokenizer, font, pitch accent dataset, serta konverter aksara harus diaudit satu per satu.
- Distribusi publik tidak dilakukan sebelum `THIRD_PARTY_NOTICES`, atribusi, kebijakan privasi, dan lisensi project final tersedia.

Rekomendasi awal untuk kode Hiyori adalah Apache-2.0 atau GPL-3.0, dipilih setelah dependency dan model distribusi final diketahui. Sampai keputusan dibuat, repository dianggap belum memiliki izin redistribusi publik.

## 10. Kualitas dan Pengujian

### Pengujian otomatis

- Unit test parser SRT/VTT/ASS/SSA, normalisasi waktu, style JPSC, dan pemilahan bahasa.
- Unit test tokenisasi fallback serta lookup exact/fuzzy.
- Unit test pemetaan posisi player ke cue, termasuk gap dan offset.
- Unit test codec kartu JSON/CSV, alias field, multiline, invalid input, dan deduplikasi.
- Database migration test pada setiap perubahan schema setelah Room diperkenalkan.
- Flutter widget test untuk shell, navigasi, bahasa, dan aksi kartu.
- Android instrumentation test untuk player, renderer subtitle internal/eksternal, fullscreen handoff, lookup, dan save card.
- Instrumentation test Storage Access Framework menggunakan file fixture.

### Matriks perangkat

Pengujian minimum dilakukan pada:

- Android 8.0/API 26, RAM 3 GB.
- Android 11/API 30, ponsel kelas menengah.
- Android 14/API 34, ponsel modern.
- Android 15/API 35, target SDK saat ini; compile SDK 36 untuk kompatibilitas Flutter.
- Tablet 8–11 inci untuk landscape.

### Anggaran performa

- Cold start di bawah 2,5 detik pada perangkat kelas menengah.
- Lookup median di bawah 100 ms setelah pack siap.
- UI player mempertahankan 60 fps di luar keterbatasan decoding video.
- APK dasar ditargetkan di bawah 40 MB; language pack dipisahkan.
- Penggunaan memori kamus harus terukur dan tidak memuat seluruh dataset ke heap bila tidak perlu.

## 11. Metrik Produk

Karena produk local-first, metrik utama dinilai melalui pengujian beta sukarela dan data perangkat yang dilihat pengguna, bukan pelacakan wajib.

| Metrik | Target beta |
|---|---:|
| Sesi tanpa crash | ≥ 99% |
| Waktu median dari tap token ke hasil | < 100 ms |
| Waktu median membuat kartu | < 8 detik |
| Keberhasilan resume media | ≥ 98% |
| Keberhasilan impor SRT valid | ≥ 99% |
| Pengguna beta yang menyelesaikan sesi 20 menit | ≥ 60% |
| Kartu rata-rata per sesi aktif | 3–15 |

## 12. Risiko dan Mitigasi

| Risiko | Dampak | Mitigasi |
|---|---|---|
| Lisensi dataset tidak kompatibel | Distribusi tertunda | Audit sebelum integrasi dan pisahkan pack opsional |
| Tokenisasi CJK tidak akurat | Lookup terasa buruk | Korpus pengujian, kandidat alternatif, engine per bahasa |
| Codec atau container tidak didukung | Video gagal diputar | Dokumentasikan format, gunakan Media3, tampilkan error yang dapat ditindaklanjuti |
| Ekstraksi cue subtitle embedded kompleks | Transkrip/lookup internal tertunda | Pertahankan renderer Media3 dan impor eksternal sebagai jalur interaktif stabil |
| Database kartu rusak saat migrasi | Kehilangan data | Migration test, export, dan backup lokal |
| Language pack terlalu besar | Instalasi lambat | Pack modular, kompresi, delta update, checksum |
| UI terlalu padat pada ponsel kecil | Sesi tidak nyaman | Bottom sheet, mode landscape, pengujian 5–6 inci |
| Integrasi AnkiDroid berubah | Ekspor putus | Abstraksi exporter dan fallback CSV/JSON/share sheet |

## 13. Urutan Implementasi Berikutnya

1. Uji picker video, ASS/JPSC, track subtitle internal, subtitle Off, kontrol playback, dan fullscreen handoff pada emulator/perangkat API 26, 30, 35, dan 36.
2. Tambahkan Android instrumentation test untuk SAF, URI permission, renderer `OFF/EXTERNAL/INTERNAL`, Back-to-exit-fullscreen, process recreation, dan lifecycle Media3.
3. Selesaikan player immersion: dual subtitle, gesture volume/brightness, Picture-in-Picture, frame step, temporary speed, dan validasi perangkat untuk A-B repeat, control lock, serta styling subtitle.
4. Putuskan renderer ASS produksi: Media3 sebagai fallback atau libass/NDK untuk fidelity penuh.
5. Tambahkan Room dan repository untuk media, progress, subtitle, dan kartu dengan migration test.
6. Tambahkan DataStore untuk settings playback dan bahasa.
7. Pisahkan `AppState` Flutter menjadi controller/repository yang lebih mudah diuji dan tambahkan loading serta cancellation untuk file besar.
8. Tentukan lisensi kode Hiyori dan tambahkan third-party notices.
9. Lakukan spike tokenizer Jepang dan Mandarin dengan benchmark perangkat nyata, lalu implementasikan installer language pack dan dictionary database.
10. Tambahkan screenshot/audio mining, integrasi AnkiDroid, serta signed release pipeline setelah audit lisensi selesai.

## 14. Definition of Done MVP

MVP dianggap selesai ketika pengguna pada Android 8.0–15 dapat membuka video lokal, memuat SRT/VTT/ASS/SSA atau memilih track teks internal yang didukung, memakai kontrol playback dan fullscreen tanpa kehilangan posisi, melihat cue yang sinkron, mengetuk token Jepang atau Mandarin, melakukan lookup offline dari language pack produksi, menyimpan kartu persisten, melanjutkan playback, dan mengekspor kartu tanpa crash atau akun. Build harus lulus unit test, instrumentation/UI smoke test, lint kritis, serta instalasi pada minimal tiga level API. Dokumentasi build, privasi, atribusi, dan lisensi third-party harus tersedia sebelum distribusi publik.
