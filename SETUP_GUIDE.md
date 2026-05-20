# Panduan Pemasangan Digital Store Pro

Halo! Terima kasih telah menggunakan **Digital Store Pro**. Berikut adalah panduan lengkap dan detail untuk memasang aplikasi ini dari nol hingga siap digunakan untuk berjualan.

---

## 1. Persiapan Akun & Source Code

Sebelum memulai, pastikan Anda sudah mengekstrak file source code aplikasi ini di komputer Anda.

### A. Persiapan Akun GitHub
GitHub akan digunakan untuk menyimpan source code Anda dan menghubungkannya ke Vercel.
1. Buka [github.com](https://github.com) dan login/daftar.
2. Klik tombol **New** (atau ikon **+** di pojok kanan atas) -> **New repository**.
3. Beri nama repository Anda (misal: `toko-digital`). Pilih **Private** jika Anda tidak ingin orang lain melihat kodenya. Klik **Create repository**.
4. Pada halaman berikutnya, pilih opsi **"uploading an existing file"** (ada di bagian atas instruksi setup).
5. Tarik (drag and drop) semua file dan folder dari folder project Anda ke kotak yang disediakan.
   - **PENTING:** Jangan ikut sertakan folder `node_modules` atau folder `.git` jika ada.
6. Tunggu hingga semua file ter-upload, lalu scroll ke bawah dan klik tombol **Commit changes**.

---

## 2. Persiapan Database (Supabase)

Supabase adalah backend yang menangani database dan pendaftaran pengguna.

### A. Membuat Project
1. Buka [supabase.com](https://supabase.com) dan login.
2. Klik **New Project**, pilih Organization, isi Nama Project dan Password Database (catat password ini). Pilih Region terdekat (Singapore).
3. Klik **Create new project** dan tunggu beberapa menit hingga project siap.

### B. Konfigurasi Autentikasi (Email Confirm OFF)
Agar pengguna bisa langsung login tanpa perlu verifikasi email:
1. Di menu sidebar kiri, klik **Authentication** -> **Providers**.
2. Klik pada **Email**.
3. Cari opsi **Confirm email** dan pastikan posisinya **OFF** (mati).
4. Klik **Save**.

### C. Menjalankan SQL Editor (Skema Database)
Langkah ini sangat krusial agar tabel-tabel aplikasi terbentuk.
1. Cari menu **SQL Editor** di sidebar kiri.
2. Klik **New Query**.
3. Buka file `supabase/schema.sql` yang ada di source code Anda, salin (copy) semua isinya.
4. Tempel (paste) ke dalam SQL Editor Supabase.
5. Klik tombol **Run**. Pastikan muncul pesan "Success".
6. **User Pertama Otomatis Admin:** Skema yang kami berikan sudah dilengkapi fitur otomatis. Orang pertama yang mendaftar di aplikasi Anda (Anda sendiri) akan langsung menjadi **Admin** secara otomatis.

---

## 3. Deployment ke Vercel

Vercel digunakan untuk menghosting website Anda agar bisa diakses publik.

1. Buka [vercel.com](https://vercel.com) dan login menggunakan akun GitHub Anda.
2. Klik **Add New** -> **Project**.
3. Cari repository `toko-digital` yang Anda buat tadi, klik **Import**.
4. Di bagian **Environment Variables**, masukkan variabel berikut (ambil nilainya dari dashboard Supabase -> Project Settings -> API):
   - `VITE_SUPABASE_URL` = (Ambil dari Supabase Project URL)
   - `VITE_SUPABASE_ANON_KEY` = (Ambil dari Supabase `anon` public key)
   - `SUPABASE_SERVICE_ROLE_KEY` = (Ambil dari Supabase `service_role` secret key - **Penting untuk backend**)
5. Klik **Deploy** dan tunggu hingga selesai.

---

## 4. Panduan Penggunaan Aplikasi

### A. Login Pertama (Sebagai Admin)
1. Buka URL website yang diberikan oleh Vercel.
2. Klik menu **Login** dan pilih **Daftar**.
3. Masukkan data diri Anda. Karena Anda adalah pendaftar pertama, Anda langsung menjadi Admin.
4. Setelah login, Anda akan melihat menu **Admin Panel** di navigasi/profil.

### B. Menyiapkan Toko
1. Masuk ke **Admin Panel** -> **Pengaturan**.
2. Atur Nama Toko, WhatsApp Admin, dan informasi Bank/E-Wallet untuk menerima pembayaran manual.
3. Upload gambar QRIS Anda jika ingin menerima pembayaran via QRIS.

### C. Menambah Produk
1. Masuk ke **Admin Panel** -> **Inventori**.
2. Klik **Tambah Produk Baru**.
3. Isi detail produk dan upload file produk (misal link Google Drive atau file langsung).
4. Produk akan otomatis muncul di halaman depan toko.

---

## Tips Keamanan
- Jangan bagikan `SUPABASE_SERVICE_ROLE_KEY` kepada siapapun.
- Pastikan password admin Anda kuat.
- Lakukan backup data secara berkala melalui dashboard Supabase.

Selamat berjualan! Jika ada pertanyaan, tanyakan pada penjual source code ini.
