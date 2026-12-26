# Hiyori (日和): rencana produk

Keadaan pada `0.7.0-alpha12`. Riwayat tiap versi ada di [MILESTONES.md](../MILESTONES.md), rincian fitur di [README.md](../README.md).

## Untuk siapa dan untuk apa

Hiyori untuk pelajar bahasa Jepang yang belajar dari anime dan video di ponselnya sendiri. Biasanya mereka berpindah antara pemutar, kamus, dan Anki. Hiyori menjadikannya satu alur:

1. Pilih folder anime sekali. Video dan subtitle di dalamnya masuk sendiri.
2. Tonton dengan transkrip, furigana, dan terjemahan.
3. Ketuk kata untuk melihat bacaan dan arti.
4. Simpan kata ke kartu, lengkap dengan kalimat, audio, dan gambar, langsung ke AnkiDroid.
5. Kata yang sudah hafal di Anki kehilangan furigana di episode berikutnya.

## Prinsip

- **Video tetap utama.** Kamus dan pengaturan muncul di atas pemutar, bukan di layar lain.
- **Inti berjalan tanpa internet dan tanpa akun.** Pemutar, transkrip, bacaan, kamus terpasang, dan kartu tidak membutuhkan koneksi. Internet dipakai hanya untuk mencari subtitle, mengunduh kamus, dan terjemahan AI dengan kunci milik pengguna.
- **Ringan.** Kamus besar tidak ikut di dalam APK. Sasaran perangkat: Snapdragon 680, RAM 6 GB.
- **Data milik pengguna.** Tidak ada telemetri. Semua data bisa dicadangkan ke satu berkas.
- **Tidak menjadi gim.** Statistik mencatat, tanpa target harian, poin, atau pengingat.

## Sudah ada

| Bagian | Isi |
|---|---|
| Pustaka | Pindai folder dan galeri, saringan, tautan subtitle otomatis, lanjutkan posisi |
| Pemutar | Potret dengan transkrip, lanskap, PiP, A-B repeat, kecepatan, sinkron subtitle langsung |
| Subtitle | SRT, VTT, ASS/SSA; unduhan AJATT dan Jimaku; dwibahasa; ekspor `.srt` |
| Kamus | Bacaan IPADIC, JMdict, impor Yomichan, pitch accent |
| AI | Gemini dan layanan yang kompatibel dengan OpenAI, terjemahan seluruh subtitle, cache |
| Anki | Kartu dengan audio dan gambar, progres ulasan kembali ke Hiyori |
| Data | Statistik mingguan, cadangan `.zip` |

Mode Mandarin masih ada, tetapi pengembangan difokuskan ke bahasa Jepang.

## Belum ada

- Uji menyeluruh di HP fisik untuk alpha10 sampai alpha12, terutama pustaka berisi ratusan video.
- Offset tersimpan per video. Sekarang satu nilai berlaku untuk semua.
- Ukuran dan latar terpisah untuk tiap bahasa subtitle (ditunda).
- Arti dari kamus Yomichan dengan isi terstruktur (*structured content*).
- Subtitle di dalam berkas MKV atau MP4 sebagai transkrip yang bisa diketuk.
- Tampilan ASS setara libass: posisi, karaoke, dan font lampiran.
- Kata yang dikenal dari dek Anki di luar tipe catatan Hiyori.
- OpenSubtitles.

## Bukan tujuan

Streaming dari layanan ber-DRM, sinkronisasi cloud, komunitas, serta versi iOS, desktop, atau web.

## Lisensi

Hiyori ditulis sendiri. jidoujisho (GPL-3.0) dan Miteiru (CC BY-NC-SA 4.0) menjadi rujukan alur dan tampilan, bukan sumber kode. JMdict berlisensi EDRDG, dan IPADIC dibawa oleh Kuromoji beserta berkas `NOTICE`-nya.

Repositori belum punya lisensi sendiri. Memilih lisensi dan menyusun daftar atribusi pihak ketiga perlu selesai sebelum rilis stabil.
