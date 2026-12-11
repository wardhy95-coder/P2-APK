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
| 2 | Autentikasi lokal dan RBAC | DONE | Setup owner pertama, hash PIN SHA-256, login, dan role OWNER/ADMIN/CASHIER |
| 3 | Master produk dan QR | DONE | CRUD, pencarian, barcode, SKU, QR internal, stok awal |
| 4 | Kasir dan transaksi atomik | DONE | Keranjang, pembayaran, mutasi stok, dan transaksi SQLite atomik |
| 5 | Stok masuk/keluar dan opname | DONE | Mutasi masuk/keluar, riwayat, full opname, hitungan fisik |
| 6 | Absensi dan serah-terima | DONE | Absensi, buka/tutup shift, hitung expected cash, serah-terima |
| 7 | Laporan dan backup | DONE | Ringkasan penjualan/stok, riwayat transaksi, backup SQLite |
| 8 | Validasi dan build APK | DONE | Analyze/test lulus dan APK release berhasil dibangun |

## Status

Gunakan status berikut dan perbarui setelah perubahan tahap:

- `NOT STARTED`
- `IN PROGRESS`
- `DONE`
- `BLOCKED`
- `SKIPPED`

## Log Perubahan

### 2026-12-11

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
