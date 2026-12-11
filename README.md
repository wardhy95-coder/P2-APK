# POS-APK
Rancangan Aplikasi POS Mobile & Manajemen Stok — Versi Offline APK Android
1. Ringkasan & Konsep Versi Offline APK
Aplikasi Point of Sale (POS) & Manajemen Stok versi ini dirancang sebagai aplikasi Android mandiri berformat installer .apk yang beroperasi penuh secara lokal (100% offline) tanpa ketergantungan pada server cloud, VPS, maupun koneksi internet aktif. Seluruh data master produk, mutasi stok, transaksi kasir, stok opname, absensi pegawai, shift, serah-terima setoran, serta pencetakan dan backup data diproses langsung di perangkat Android (HP, tablet kasir, atau mesin POS handheld Android).
2. Keunggulan & Batasan Operasional Mode Offline Murni
Keunggulan Utama:
Operasional transaksi dan manajemen stok berjalan instan tanpa jeda jaringan dan tetap berfungsi penuh di lokasi minim sinyal atau saat listrik/Wi-Fi padam.
Tanpa biaya operasional server bulanan dan dapat langsung dipasang ke perangkat Android melalui distribusi file .apk (sideloading).
Antarmuka fleksibel untuk usaha dengan banyak SKU (scan barcode/QR, pencarian cepat) maupun sedikit SKU (grid tombol cepat), serta mendukung harga tetap (fix) dan harga tawar.
Batasan yang Diantisipasi di Perangkat:
Data terpusat pada perangkat kasir utama (tidak ada sinkronisasi cloud otomatis ke perangkat luar).
Pemantauan Owner dan verifikasi Admin dilakukan langsung pada perangkat toko atau melalui file ekspor/laporan yang dibagikan secara berkala.
Perlindungan terhadap kerusakan atau kehilangan perangkat wajib ditangani melalui mekanisme Backup & Restore lokal yang terjadwal.
3. Arsitektur Lokal & Stack Teknologi APK
Framework Mobile (Android APK): Flutter (flutter build apk --release) atau React Native (assembleRelease / EAS build) untuk menghasilkan installer .apk tunggal yang ringan dan stabil.
Database Utama Lokal (SQLite):
Menggunakan SQLite (sqflite / drift) sebagai satu-satunya source of truth di dalam perangkat.
Indeks wajib pada kolom sku, barcode, internal_qr_code, dan client_tx_id untuk menjaga kecepatan pencarian dan mencegah duplikasi catatan.
Integrasi Perangkat Keras Lokal:
Kamera perangkat / scanner eksternal untuk pembacaan barcode pabrik dan QR internal.
Printer thermal Bluetooth / USB untuk struk penjualan dan label QR, serta ekspor PDF/gambar ke penyimpanan internal Android untuk cetak manual.
Implementasi APK saat ini menyediakan pemindaian kamera barcode/QR pada form SKU dan barcode produk serta kasir, dan cetak struk ESC/POS melalui printer Bluetooth klasik yang sudah dipasangkan di Android. Buka menu Printer Resi untuk memilih lebar kertas (58/80 mm), menghubungkan printer, dan mencetak uji; transaksi selesai menyediakan aksi cetak struk. Printer USB dan ekspor label QR/PDF belum tersedia.
Owner dan Admin dapat mengatur nama, alamat, dan logo toko melalui menu Identitas Toko. Logo disimpan sebagai BLOB di database SQLite lokal dan identitas tersebut dicetak sebagai header struk ESC/POS. Form input utama menggunakan tema dan widget field bersama untuk menjaga tampilan serta validasi yang konsisten.
Navigasi dashboard menggunakan bottom navigation pada layar ponsel dan NavigationRail pada layar lebar/landscape; akses workforce hanya untuk Owner dan pengaturan identitas toko untuk Owner/Admin.
Input nominal otomatis memakai pemisah ribuan Indonesia (mis. `100000` menjadi `100.000`), tampilan uang menggunakan format `Rp 100.000,-`, dan kuantitas memakai pemisah desimal koma (mis. `1000,5` menjadi `1.000,5 pcs`).
Kesiapan Ekspansi Masa Depan: Lapisan akses data dipisahkan melalui pola UI ↔ Service ↔ Repository ↔ SQLite sehingga apabila kelak dibutuhkan sinkronisasi ke backend Go + PostgreSQL, modul sync dapat ditambahkan tanpa merombak alur kasir maupun stok.
4. Modul & Fitur Inti di Dalam APK
A. Master Produk, Kategori, Foto & QR Code Internal
Identitas Multi-Kanal: Menyimpan sku, barcode (bawaan pabrik), internal_qr_code (buatan sistem), serta foto barang yang tersimpan di direktori internal aplikasi untuk identifikasi visual barang curah/tanpa kemasan.
Kategori Produk: Owner dan Admin dapat menambah, mengubah nama, dan menghapus kategori. Produk lama dan produk tanpa kategori tetap didukung; penghapusan kategori melepaskan produk terkait menjadi tanpa kategori. Daftar kategori kasir dimuat dinamis dan menyediakan filter "Semua".
Foto Produk: Foto dapat diambil dari kamera atau dipilih dari galeri, disalin ke direktori dokumen aplikasi, dan ditampilkan sebagai thumbnail pada master produk serta kasir. Foto yang hilang atau gagal dibaca menggunakan placeholder. Pemilih galeri Android memakai photo picker sistem; izin kamera yang telah ada dipakai untuk pengambilan foto.
Generator QR Internal & Cetak Manual:
Otomatis menghasilkan kode unik permanen (misalnya PRD-000124) untuk barang tanpa barcode pabrik.
Mendukung cetak langsung ke printer label/thermal maupun cetak manual dengan mengekspor lembar grid label QR (format PDF siap cetak A4/F4 atau gambar satuan ke galeri) berisi gambar QR, nama produk singkat, dan SKU (tanpa mencetak harga jual di label agar tetap fleksibel terhadap perubahan harga atau harga tawar).
Pengaturan Harga & Stok: base_price (HPP), selling_price (harga jual), batas harga minimum/diskon tawar, satuan barang (pcs, box, kg, dll.), dan batas stok minimum (low stock alert).
B. Kasir / Penjualan (POS) & Mutasi Stok Atomik
Alur Kasir Cepat: Mendukung scan barcode/QR internal, pencarian nama/SKU, tampilan foto produk, keranjang belanja, diskon, harga tawar terkendali, metode pembayaran (tunai, QRIS, transfer, EDC/e-wallet), serta cetak/simpan struk.
Keranjang dapat disimpan sebagai pesanan pelanggan (nama atau nomor meja), masuk ke antrian lokal, dibuka kembali untuk menambahkan item, lalu dibayar ketika siap. Pesanan tersimpan sampai dibayar atau dibatalkan; semua role kasir dapat mengelola antrian POS bersama pada perangkat.
Integritas Stok dengan stock_movements:
Setiap perubahan stok dicatat sebagai baris mutasi (SALE, STOCK_IN, STOCK_OUT, ADJUSTMENT, RETURN) dengan jumlah selisih (+ atau -), saldo sebelum/sesudah, waktu, dan ID pengguna.
Seluruh penyimpanan header transaksi, detail item, mutasi stok, dan pembaruan saldo produk dijalankan dalam transaksi SQLite atomik (BEGIN TRANSACTION ... COMMIT / ROLLBACK) dengan client_tx_id unik agar tidak terjadi selisih saldo maupun duplikasi transaksi.
C. Add-On Produk & Transaksi
Owner/Admin dapat mengelola nama, harga, status aktif, dan cakupan Add-On global atau khusus produk; kasir hanya memilih Add-On aktif saat menambahkan produk ke keranjang. Jumlah Add-On ditetapkan per unit produk, dan subtotal serta batas diskon menghitung nilai tambahannya.
Migrasi SQLite versi 6 menyimpan snapshot nama, harga, dan jumlah Add-On pada item transaksi maupun pesanan antrian. Perubahan master berikutnya tidak mengubah transaksi yang sudah tersimpan; pesanan antrian juga mempertahankan pilihan awal. Perubahan master dicatat di audit_log dalam transaksi yang sama.
D. Stok Opname & Kebijakan Owner
Mode Opname: Mendukung Cycle Count (bertahap per rak/kategori/item prioritas tanpa menutup toko) dan Full Opname (seluruh stok).
Alur Kerja: Pembukaan sesi opname (mengunci snapshot system_qty), input hitungan fisik (counted_qty via scan QR/barcode atau input manual), perhitungan otomatis variance = counted_qty - system_qty, serta finalisasi menjadi mutasi ADJUSTMENT.
Kendali Owner: Owner menetapkan batas toleransi selisih (tolerance_threshold). Selisih di dalam toleransi dapat diselesaikan sesuai aturan toko, sedangkan selisih di luar toleransi wajib dikonfirmasi/disetujui oleh Owner pada perangkat sebelum mengubah saldo stok.
E. Absensi Pegawai, Sistem Shift & Serah-Terima Setoran
Absensi Lokal (CHECK_IN / CHECK_OUT): Pegawai melakukan absensi di perangkat toko menggunakan PIN/kode pegawai atau scan QR kartu ID (opsional selfie ringan). Waktu tercatat secara lokal beserta status keterlambatan sesuai jadwal yang diatur Owner.
Konfigurasi Shift oleh Owner: Owner dapat memilih mode SHIFT_BASED (buka/tutup shift per sesi kerja dengan modal awal opening_cash) atau DAILY_ONLY (rekap harian tanpa buka/tutup laci per sesi), serta mewajibkan kaitan absensi dengan buka/tutup shift.
Rekap Tunai/Non-Tunai & Serah-Terima ke Admin Toko:
Menghitung otomatis expected_cash = opening_cash + cash_sales + cash_in - cash_out - cash_refund, membandingkannya dengan kas fisik terhitung (counted_cash) untuk mencatat cash_variance, serta memisahkan rekap pembayaran non-tunai (non_cash_total).
Saat tutup shift (SUBMITTED_HANDOVER), kasir menyerahkan uang tunai dan rekap non-tunai ke Admin Toko. Admin menghitung ulang uang diterima (received_cash) dan mengonfirmasi penerimaan (RECEIVED_BY_ADMIN) menggunakan kredensial/PIN Admin pada perangkat. Selisih di luar batas toleransi ditandai untuk tinjauan Owner.
Dashboard Manajemen Workforce khusus Owner menyediakan ringkasan staf yang sudah absen masuk hari ini, status shift terbuka, serta pengelolaan akun Admin/Kasir (buat akun, ubah role, ganti PIN, dan aktif/nonaktifkan akun). Data tetap tersimpan lokal di SQLite.
5. Manajemen Role & Hak Akses Lokal (RBAC)
Karena aplikasi berjalan di perangkat lokal tanpa server autentikasi eksternal, sistem memakai akun lokal berbasis PIN / Password terenkripsi (hash lokal) untuk pergantian pengguna cepat di perangkat:

Role
Kasir, Shift & Setoran
Stok Masuk/Keluar & Stok Opname
Pengaturan Sistem, Laporan & Backup
Owner
Mengatur mode shift & toleransi selisih kas, menyetujui selisih setoran di luar batas
Mengatur kebijakan & toleransi opname, menyetujui penyesuaian (ADJUSTMENT) di luar toleransi
Akses penuh pengaturan toko, master harga/HPP, laporan laba kotor, audit mutasi, serta Backup & Restore penuh
Admin Toko
Menerima & memverifikasi setoran kasir (RECEIVED_BY_ADMIN), meninjau selisih kas dalam batas
Kelola produk, cetak label QR, input stok masuk/keluar, membuka & merekonsiliasi sesi opname
Memantau rekap absensi, melihat laporan penjualan & stok, serta melakukan ekspor/backup data rutin
Kasir / Staf
Absen masuk/pulang, buka/tutup shift, transaksi penjualan (SALE) & ajukan serah-terima setoran
Input stok masuk/keluar dasar sesuai izin, input hitungan fisik (counted_qty) pada sesi opname
Tidak dapat menyetujui ADJUSTMENT, memverifikasi setoran sendiri, melihat HPP/laba bersih, atau menghapus backup

6. Strategi Backup, Restore & Pembaruan Versi APK
Backup Database Lokal Otomatis & Manual:
Aplikasi menyediakan fitur ekspor paket backup terenkripsi/terkompresi (.zip berisi snapshot database SQLite + folder foto produk + file hash integritas) ke penyimpanan eksternal perangkat, kartu SD, atau dibagikan langsung lewat WhatsApp/Google Drive/kabel USB ke laptop Owner.
Pengingat otomatis saat tutup shift atau tutup hari agar Admin/Owner melakukan backup rutin.
Restore Aman dengan Validasi: Proses pemulihan data (restore) hanya dapat dijalankan oleh Owner (dengan PIN/konfirmasi ganda) dan otomatis membuat cadangan darurat database aktif sebelum menimpa data.
Keystore Penandatanganan APK (Signing Key) Konsisten: Seluruh rilis pembaruan file .apk harus ditandatangani menggunakan file keystore (.jks) yang sama serta menerapkan skrip migrasi versi database SQLite (PRAGMA user_version / skema migrasi bertahap) agar pembaruan aplikasi tidak pernah menghapus riwayat transaksi dan stok yang sudah tersimpan di perangkat.
7. Standar Kode & Instruksi Wajib untuk AI Coder (Human-Maintainable First)
AI Coder wajib memprioritaskan keterbacaan, kesederhanaan, dan kemudahan maintenance oleh developer manusia daripada trik abstraksi yang rumit:
Struktur Feature-First yang Dangkal & Jelas: Pisahkan folder per fitur (auth_local, products_qr, pos_checkout, stock_movements, stock_opname, attendance, shifts_handover, reports, backup_restore, dan shared/sqlite) dengan kedalaman folder maksimal 3 tingkat (screen / service / repository) agar manusia langsung menemukan lokasi kode tanpa melompat-lompat antar banyak file.
KISS & Hindari Over-Engineering:
Dilarang membuat lapisan abstraksi berlapis-lapis (factory, generic wrapper berlebihan, atau metaprogramming yang sulit ditelusuri).
Gunakan fungsi/metode pendek dengan satu tanggung jawab jelas (idealnya di bawah 40–50 baris) dan penamaan variabel/fungsi yang deskriptif sesuai domain toko (misalnya calculateShiftExpectedCash, recordStockMovement, bukan singkatan samar).
SQL & Skema Database Eksplisit (Mudah Dibaca Tanpa Magic):
Tulis query SQLite secara eksplisit dan rapi dengan parameter terikat (parameterized query) daripada ORM berat dengan perilaku tersembunyi.
Kumpulkan seluruh skrip migrasi versi database (PRAGMA user_version) secara berurutan dan terdokumentasi di satu tempat (shared/sqlite/migrations.dart atau .ts).
Kontrak Data, Enum & Error Handling Konsisten:
Definisikan semua konstanta dan enum (OWNER, ADMIN, CASHIER; SALE, STOCK_IN, STOCK_OUT, ADJUSTMENT; OPEN, SUBMITTED_HANDOVER, RECEIVED_BY_ADMIN) di satu file yang terpusat.
Tangani error secara eksplisit dengan pesan yang jelas bagi pengguna dan log teknis yang mudah dilacak developer (dilarang menelan error kosong / silent catch).
Komentar "Mengapa" (Why), Bukan Basa-Basi: Berikan komentar singkat hanya pada aturan bisnis krusial (seperti rumus expected_cash, batas toleransi opname, atau transaksi atomik BEGIN...COMMIT) dan tulis unit test untuk alur inti agar developer manusia berani mengubah kode tanpa takut merusak fitur lain.

