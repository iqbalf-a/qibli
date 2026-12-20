# Rencana signing permanen untuk APK Qibli

Status per build #7 — belum diterapkan. APK di GitHub Releases saat ini
ditandatangani dengan kunci debug sementara milik runner. Build #6 dan #7
memiliki sertifikat berbeda. Pemilik aplikasi perlu menyimpan kunci rilis
asli dan cadangannya sebelum perpindahan.

## Tujuan

Pengguna dapat memperbarui APK dari GitHub tanpa menghapus aplikasi dan
pengaturannya. Pertahankan `applicationId` `com.example.qibli`, sertifikat
penandatangan yang sama, dan `versionCode` yang meningkat untuk tiap ABI.
Signing permanen tidak menjamin hilangnya permintaan pemindaian Play Protect.

## 1. Buat kunci sekali di komputer pemilik

- [ ] Gunakan JDK dan direktori privat di luar repositori. Di Windows, buka Command Prompt (CMD) dan jalankan `where keytool` untuk memeriksa apakah JDK tersedia di PATH. Jika keystore sudah ada, langsung verifikasi sertifikat yang ada. Untuk membuat kunci pertama kali, jalankan perintah berikut di CMD atau PowerShell dan masukkan kata sandi melalui prompt.

```sh
keytool -genkeypair -v -keystore qibli-release.jks -storetype JKS -alias qibli -keyalg RSA -keysize 3072 -validity 15000
```

- [ ] Simpan kata sandi di pengelola kata sandi. Simpan dua cadangan keystore terenkripsi di lokasi terpisah dan uji pemulihannya.
- [ ] Catat sidik jari SHA-256 sertifikat publik sebagai acuan verifikasi.

```sh
keytool -list -v -keystore qibli-release.jks -alias qibli
```

Jangan mengunggah keystore, Base64, atau kata sandi ke git, chat, log, atau
artefak publik. Base64 dapat dikembalikan ke berkas aslinya. Kehilangan
kunci dapat memutus jalur pembaruan APK yang didistribusikan langsung.

## 2. Siapkan GitHub Actions

- [ ] Tambahkan empat [Actions secrets](https://github.com/iqbalf-a/qibli/settings/secrets/actions)
      yang sudah dibaca oleh [Build APK](../.github/workflows/build-apk.yml).

| Secret | Isi |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Isi keystore dalam Base64 satu baris |
| `ANDROID_KEYSTORE_PASSWORD` | Kata sandi keystore |
| `ANDROID_KEY_ALIAS` | `qibli` |
| `ANDROID_KEY_PASSWORD` | Kata sandi kunci sesuai pilihan saat pembuatan |

### Menyalin Base64 dari Windows

Buka folder privat yang berisi `qibli-release.jks`. Pilih salah satu cara berikut.
Sebelum menyalin, matikan riwayat dan sinkronisasi clipboard agar salinan
keystore tetap lokal.

**Command Prompt (CMD)** dengan alat bawaan Windows

```bat
certutil -encodehex "qibli-release.jks" "qibli-release.b64" 0x40000001 && clip < "qibli-release.b64" && del "qibli-release.b64"
```

Opsi `0x40000001` menghasilkan Base64 satu baris tanpa header. Perintah
menyalin hasil ke clipboard dan menghapus berkas sementara `.b64` jika
penyalinan berhasil. Jika muncul kesalahan, periksa apakah berkas sementara
masih ada dan hapus hanya salinan sementara yang baru dibuat. Pertahankan
berkas asli `.jks`.

**PowerShell**

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path "qibli-release.jks").Path)) | Set-Clipboard
```

Tempelkan hasil langsung ke `ANDROID_KEYSTORE_BASE64` di GitHub Actions
secrets. Setelah menyimpan, jalankan `type nul | clip` di CMD untuk menimpa
clipboard, lalu hapus entri dari riwayat clipboard jika ada.

### Pengamanan workflow

- [ ] Batasi akses ke secrets dan tinjau perubahan workflow yang dapat membacanya.
- [ ] Simpan sidik jari sertifikat publik sebagai acuan terpisah untuk CI.
- [ ] Hentikan publikasi jika ada secret yang tidak lengkap atau sertifikat berbeda. Pertahankan pembersihan berkas sementara walaupun build gagal. Periksa juga [konfigurasi Gradle](../android/app/build.gradle.kts) yang saat ini mengizinkan kunci debug jika konfigurasi rilis tidak ada.

## 3. Verifikasi sebelum menjadikan rilis Latest

- [ ] Jalankan workflow dua kali dengan nomor build berbeda. Biarkan keduanya sebagai pre-release selama pengujian.
- [ ] Jalankan `apksigner verify --verbose --print-certs <apk>` untuk ARM64 dan ARMv7 pada kedua build. Cocokkan SHA-256 sertifikat dengan acuan pemilik. Periksa kenaikan `versionCode` untuk ABI yang sama.
- [ ] Instal build pertama pada perangkat uji, ubah lokasi, mazhab, dan pengaturan adzan, lalu pasang build kedua dengan `adb install -r <apk>`. Pastikan pengaturan tersimpan dan jadwal serta widget tetap berjalan.
- [ ] Jelaskan perpindahan satu kali kepada pengguna APK debug. Catat pengaturan sebelum menghapus versi lama karena data lokal dapat hilang. Setelah beralih, gunakan kunci rilis yang sama untuk semua pembaruan.
- [ ] Promosikan build terverifikasi menjadi Latest. Pastikan APK kedua ABI tersedia di Assets dan tautan rilis berfungsi.
