# Catatan Pengembangan POS-APK

## Status Keseluruhan

- Framework: Flutter
- Mode: Android offline
- Database: SQLite
- Status terakhir: Tahap 8 - DONE

## Tahapan Pengerjaan

| Tahap | Nama | Status | Catatan |
|---|---|---|---|
| 1 | Fondasi Flutter, struktur aplikasi, SQLite, tema | DONE | Proyek Android, database SQLite, migrasi versi 1, tema, dan test dasar selesai |
| 2 | Autentikasi lokal dan RBAC | DONE | Setup Owner, hash PIN PBKDF2-SHA256 bersalt dengan upgrade hash lama saat login, dan role OWNER/ADMIN/CASHIER |
| 3 | Master produk dan QR | DONE | CRUD, pencarian, barcode, SKU, QR internal, stok awal |
| 4 | Kasir dan transaksi atomik | DONE | Keranjang, pembayaran, mutasi stok atomik, validasi harga minimum, dan ID transaksi idempoten |
| 5 | Stok masuk/keluar dan opname | DONE | Mutasi Owner/Admin, hitungan lengkap, dan persetujuan Owner untuk selisih besar |
| 6 | Absensi dan serah-terima | DONE | Absensi berurutan, shift wajib untuk checkout, kas berdasarkan shift, dan konfirmasi setoran Owner/Admin |
| 7 | Laporan dan backup | DONE | Ringkasan, backup lokal, serta pemulihan dengan validasi dan penggantian atomik |
| 8 | Validasi dan build APK | DONE | Analyzer/test lulus dan APK release dibangun ulang; signing produksi tetap diperlukan |

## Status

Gunakan status berikut dan perbarui setelah perubahan tahap:

- `NOT STARTED`
- `IN PROGRESS`
- `DONE`
- `BLOCKED`
- `SKIPPED`

## Log Perubahan

### 2026-12-11

- Menambahkan migrasi SQLite versi 6 untuk master Add-On global/khusus produk, snapshot Add-On pada item transaksi dan antrian, serta mengizinkan beberapa konfigurasi item produk yang sama dalam satu pesanan.
- Menambahkan kelola Add-On Owner/Admin dengan audit_log, pilihan Add-On dan jumlah per item di kasir, hitung subtotal/diskon, rincian di struk dan detail laporan. Snapshot transaksi/antrian tidak mengikuti perubahan master.
- Verifikasi Add-On: `flutter analyze` tanpa isu, `flutter test` seluruh tes lulus, simulasi migrasi SQLite v6 menjaga data antrian dan foreign key, serta `flutter build apk --release` berhasil.
- Menambahkan migrasi SQLite versi 5: tabel kategori produk dengan nama unik tanpa membedakan kapitalisasi dan relasi `products.category_id` opsional `ON DELETE SET NULL`; produk lama tetap tanpa kategori. Perubahan kategori dicatat atomik di `audit_log`.
- Menambahkan kelola kategori Owner/Admin, pilihan kategori pada form produk, filter kategori dinamis "By Category" di POS, serta foto kamera/galeri yang disimpan di direktori dokumen aplikasi. Thumbnail memakai placeholder saat file hilang atau rusak.
- Dependensi `image_picker` dan `path_provider` serta izin kamera sudah tersedia; galeri menggunakan Android Photo Picker sehingga tidak menambah izin penyimpanan media.
- Flutter dipilih sebagai framework awal.
- SDK Flutter stable 3.50.3 dipasang di lingkungan pengembangan.
- Menentukan tahapan implementasi menjadi 8 tahap.
- Membuat proyek Flutter Android dan struktur fondasi.
- Menambahkan SQLite beserta migrasi versi 1 dan indeks SKU/barcode/QR/client transaction ID.
- Menjalankan `flutter analyze` tanpa isu dan `flutter test` lulus.
- Menambahkan modul master produk, kasir atomik, stok/opname, absensi/shift, laporan, dan backup lokal.
- Menyiapkan Android SDK API 36 dan build tools.
- Berhasil menjalankan `flutter analyze` tanpa isu dan `flutter test` lulus.
- Berhasil membangun `build/app/outputs/flutter-apk/app-release.apk`.
- Menambahkan scan kamera untuk SKU/barcode di form produk dan scan QR/barcode untuk kasir.
- Menambahkan pengaturan printer Bluetooth klasik ESC/POS, uji cetak, dan cetak struk transaksi.
- Memperbaiki UI/UX dashboard dan kasir: navigasi modul berbentuk kartu, layout kasir responsif untuk layar ponsel, keranjang terpisah tanpa tumpang tindih, kontrol tambah/kurangi jumlah yang jelas, serta ringkasan kembalian/kurang bayar saat pembayaran.
- Menambahkan dashboard Manajemen Workforce khusus Owner untuk memantau absensi/shift hari ini dan mengelola akun Admin/Kasir. Validasi dilakukan tanpa membangun APK.
- Membuat gaya input dan widget form bersama, lalu menerapkannya pada login, setup Owner, master produk, pembayaran, dan identitas toko.
- Menambahkan pengaturan nama, alamat, dan logo toko lokal; logo disimpan sebagai BLOB di SQLite agar ikut dalam backup, serta nama/alamat/logo dicetak pada header struk. Skema SQLite dimigrasikan ke versi 2.
- Menambahkan antrian pesanan pelanggan yang tersimpan di SQLite, dapat dibuka kembali untuk menambah item, dan dihapus secara atomik saat pembayaran berhasil. Skema SQLite dimigrasikan ke versi 3.
- Mengadaptasi navigasi dashboard: bottom navigation untuk layar sempit, NavigationRail untuk layar lebar/landscape, dengan tab dan akses menu berdasarkan RBAC.
- Menambahkan format input dan tampilan nominal Rupiah otomatis (mis. `100.000` / `Rp 100.000,-`) serta format kuantitas Indonesia (mis. `1.000,5 pcs`) pada form harga, kasir, stok, opname, absensi/shift, laporan, dan struk.
- Memperbaiki transaksi kasir agar menolak submit paralel, memakai ulang `client_tx_id` pada retry, memeriksa total/harga minimum/stok di repository, serta mengikat penjualan ke shift aktif.
- Membatasi mutasi produk/stok ke Owner/Admin; opname wajib menghitung semua barang, menolak jumlah negatif, dan menyediakan daftar sesi tertunda serta persetujuan selisih oleh Owner.
- Menambahkan penerimaan setoran Owner/Admin dan menghitung kas dari transaksi yang terikat ke shift.
- Membuat migrasi versi 4 atomik/restart-safe serta menghubungkan transaksi lama ke shift yang mencakup waktunya.
- Mengamankan PIN baru dengan PBKDF2-SHA256 bersalt dan memigrasikan hash SHA-256 lama saat login berhasil.
- Menambahkan pemulihan backup lokal melalui UI dengan pemeriksaan integritas SQLite dan penggantian atomik.
- Menambahkan tes regresi untuk batas diskon, total transaksi, kuantitas, harga minimum, dan verifikasi hash PIN.
- Menjalankan ulang `flutter analyze` dan `flutter test` setelah remediasi; seluruh tes lulus.
- Membangun ulang `build/app/outputs/flutter-apk/app-release.apk` setelah remediasi. APK tetap ditandatangani dengan sertifikat debug dan hanya untuk uji lokal.
- Catatan rilis: `android/app/build.gradle.kts` masih memakai sertifikat debug untuk variant release. APK tersebut hanya untuk uji lokal; konfigurasi signing produksi memerlukan keystore milik pemilik aplikasi dan belum disiapkan.
- Audit lanjutan: checkout dan mutasi stok dikunci selama opname terbuka/menunggu persetujuan; retry checkout dicatat secara persisten; perubahan profil toko dibatasi Owner/Admin; dan rekonsiliasi setoran menyimpan alasan selisih.
- Skema SQLite dimigrasikan ke versi 7. Tes integrasi menggunakan SQLite FFI untuk menguji konflik opname, retry setelah database dibuka kembali, RBAC profil toko, dan rekonsiliasi serah-terima.
- Release tidak lagi menggunakan debug key atau menghasilkan fallback APK unsigned: task release gagal cepat sampai application ID dan keystore produksi dikonfigurasi.

## Identitas Aplikasi dan Signing Android

Variant release tidak menggunakan debug signing. Build release ditolak jika
identitas paket atau konfigurasi keystore belum disediakan. Untuk pengujian lokal,
gunakan build debug; tetapkan identitas paket milik aplikasi dan simpan properti
signing di `~/.gradle/gradle.properties` untuk merilis (jangan commit nilai
rahasia ke repository):

```properties
posApplicationId=com.perusahaan.namaaplikasi
releaseStoreFile=/path/absolut/ke/keystore.jks
releaseStorePassword=<password-keystore>
releaseKeyAlias=<alias-kunci>
releaseKeyPassword=<password-kunci>
```

Bangun APK setelah mengonfigurasi keystore dan application ID yang benar:

```sh
flutter build apk --release
```

Build release bertanda tangan ditolak jika application ID masih memakai
`com.example.*`. Pemilik aplikasi harus membuat dan menyimpan backup keystore
secara aman; repository tidak menyediakan kunci atau identitas produksi.
