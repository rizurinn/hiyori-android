# Subtitle Jepang — Hiyori 0.7.0-alpha12

## Cara pakai

1. Buka video. Di bawah video yang belum punya subtitle, pilih **Cari subtitle online**. Bisa juga lewat pengaturan player atau kartu video di Library.
2. Periksa judul dan kolom **Ep.** sebelum mencari. Contoh: `Otakudesu.io_CRBN.P2--02_720p.mp4` dipisah menjadi `CRBN Part 2` dan episode `2`. Singkatan adalah perkiraan; bila hasil kosong, ketik `Chitose-kun wa Ramune Bin no Naka Part 2`. Kosongkan Ep. untuk mencoba penomoran lain.
3. Buka judul lalu pilih berkas sesuai rilis. Jika Ep. diisi, hanya berkas dengan nomor cocok yang muncul. Kosongkan Ep. untuk melihat semua, termasuk nama yang tidak dikenali. Jika ZIP berisi beberapa berkas, pilih satu. Periksa waktu dialog. Bila meleset, buka **Subtitle tracks › Sinkron subtitle** dan geser garis waktunya.
4. Video yang dibuka dari Library memuat kembali berkas terpasang dari penyimpanan aplikasi, termasuk saat offline. Hak baca video tetap diperlukan. Untuk sumber lain, buka **Settings › Sumber Subtitle Online**, ubah sakelar lalu pilih **Simpan**.

## Sumber

- **AJATT** aktif secara bawaan, tanpa akun. Katalog anime dari https://subtitles.ajatt.top/ dicari secara lokal (romaji, Jepang, Inggris, singkatan). Indeks dimuat di latar belakang saat aplikasi dibuka dan diperbarui setelah enam jam; indeks lama tetap langsung bisa dicari selama pembaruan atau saat pembaruan gagal. Daftar berkas dan unduhan baru memerlukan koneksi. Pilihan judul diambil dari situs AJATT dan berkas dari https://github.com/Ajatt-Tools/kitsunekko-mirror melalui raw.githubusercontent.com. Tidak ada permintaan ke kitsunekko.net untuk jalur ini. Ini katalog web, bukan API resmi; struktur halaman dapat berubah.
- **Jimaku** aktif bila diizinkan dan ada API key pribadi. Nomor episode diteruskan ke API. Kunci disimpan di perangkat, jangan kirim ke chat. Pencarian AJATT tetap berjalan bila Jimaku gagal.
- **Kitsunekko** dihapus pada alpha04: situsnya tidak terjangkau dari jaringan pengguna. Koleksinya tetap tersedia lewat mirror yang dipakai AJATT.
- **OpenSubtitles** belum diintegrasikan: pencarian tanpa kredensial ditolak. Dukungan akun, kuota, dan cakupan anime Jepang masih perlu evaluasi. Pencarian berdasarkan AniList ID juga belum tersedia.

Sumber aktif diminta secara paralel. Jawaban pencarian yang sudah diganti tidak ditampilkan. Unduhan diparsing sebelum tautan Library diubah. Batas unduhan dan total berkas subtitle hasil ekstraksi masing-masing 20 MB, maksimum 500 berkas per ZIP.

## Kriteria penerimaan

- Tidak ada permintaan ke kitsunekko.net.
- Satu provider lambat/gagal: hasil provider lain tetap bisa dibuka. Tidak ada key di log atau pesan UI.
- Coba dari Wi-Fi dan seluler pada HP pengguna: cari judul yang sama, pilih episode, pastikan dialog Jepang cocok, tutup dan buka ulang aplikasi dalam keadaan offline, lalu pastikan subtitle yang terpasang tetap ada.
- Uji impor lokal tanpa akun dan tanpa jaringan. Uji arsip multi-episode, kueri baru saat kueri lama belum selesai, key salah, kuota habis, serta dua provider kosong.

## Referensi untuk evaluasi

- Jimaku: https://jimaku.cc/api/docs dan https://jimaku.cc/api/openapi.json — otorisasi wajib, `GET /api/entries/search`, `GET /api/entries/{id}/files?episode=...`.
- OpenSubtitles: https://opensubtitles.stoplight.io/docs/opensubtitles-api/a172317bd5ccc-search-for-subtitles dan https://api.opensubtitles.com/api/v1/infos/languages — daftar bahasa memuat `ja`. Ini bukan bukti ketersediaan episode tertentu atau keberhasilan unduhan.
