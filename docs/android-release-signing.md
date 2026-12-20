# Penandatanganan dan pembaruan APK Qibli

**Qibli memakai kunci rilis permanen sejak [build #8](https://github.com/iqbalf-a/qibli/releases/tag/build-8).**
Gunakan kembali `qibli-release.jks` untuk setiap rilis. Pemilik sudah
mengonfirmasi bahwa keystore dan kata sandi telah dicadangkan.

## Memperbarui Qibli

Periksa nomor build dan keterangan signing di [GitHub Releases](https://github.com/iqbalf-a/qibli/releases)
sebelum menghapus aplikasi. Saat pengujian #10, [Latest](https://github.com/iqbalf-a/qibli/releases/latest)
masih mengarah ke #7. Pengguna yang ingin memakai rilis stabil dapat menunggu
rilis resmi dengan keterangan `release-signed`.

- **Untuk beralih dari #7 atau versi debug sebelumnya ke kunci permanen**,
  unduh APK tujuan terlebih dahulu. Catat lokasi, mazhab, metode hisab, dan
  pengaturan adzan. Karena sertifikat berubah, hapus aplikasi lama satu kali.
  Data lokal akan ikut terhapus. Instal APK baru dan atur kembali preferensi
  serta izin.
- **Dari build #8 atau versi yang memakai kunci rilis yang sama**, pasang
  APK yang lebih baru untuk arsitektur yang sama tanpa menghapus aplikasi.
  Pilih `-arm64.apk` untuk kebanyakan ponsel modern atau `-armv7.apk` untuk
  perangkat Android 32-bit.

Google Play Protect masih dapat meminta pemindaian. Pilih **Scan app**.

## Hasil pengujian hingga build #10

| Build | Status saat pengujian | ARM64 versionCode | ARMv7 versionCode |
| --- | --- | --- | --- |
| [#7](https://github.com/iqbalf-a/qibli/releases/tag/build-7) | Latest, kunci debug | 2007 | 1007 |
| [#8](https://github.com/iqbalf-a/qibli/releases/tag/build-8) | Pre-release, kunci permanen | 2008 | 1008 |
| [#10](https://github.com/iqbalf-a/qibli/releases/tag/build-10) | Pre-release, kunci permanen | 2010 | 1010 |

Keempat APK dari #8 dan #10 memiliki sertifikat yang sama. Pada emulator
Android 11, pembaruan ARM64 dari #8 ke #10 berhasil tanpa uninstall.
ID pengguna aplikasi (UID), waktu instalasi pertama, dan izin lokasi tetap
sama. Pengujian ini belum mencakup pemasangan ARMv7, isi pengaturan Qibli,
jadwal adzan, atau widget setelah pembaruan.

[Build #9](https://github.com/iqbalf-a/qibli/actions/runs/50647987334)
tidak terbit karena pemeriksa sertifikat gagal membaca format keluaran
`apksigner` yang baru. [Build #10](https://github.com/iqbalf-a/qibli/actions/runs/50648715494)
lulus setelah pemeriksa mendukung Android Build Tools 36 dan 37.

## Memeriksa sertifikat

Sidik jari SHA-256 sertifikat publik Qibli (`CN=Qibli`) diambil dari APK
#8 dan diverifikasi kembali pada #10.

```text
5A:DB:E3:8E:B2:47:16:69:79:0C:C1:72:6C:6C:B1:C5:E8:33:14:E6:DE:3E:16:1A:4C:B1:24:83:B7:74:E7:A6
```

Di Windows CMD, buka folder privat yang berisi keystore asli atau salinan
cadangan. Masukkan kata sandi saat diminta. Jika JDK sudah ada di PATH,
Anda juga bisa menjalankan `keytool` langsung.

```bat
"C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -list -v -keystore "qibli-release.jks" -alias qibli
```

Untuk memeriksa APK unduhan, jalankan perintah berikut dari folder APK
dengan Android SDK Build Tools di PATH. Sesuaikan nama berkas untuk
build dan arsitektur yang diperiksa.

```sh
apksigner verify --verbose --print-certs qibli-1.0.0-build10-arm64.apk
aapt2 dump badging qibli-1.0.0-build10-arm64.apk
```

Bandingkan SHA-256 **sertifikat penandatangan** dengan nilai di atas.
Abaikan perbedaan huruf besar, huruf kecil, dan pemisah titik dua.
Hash seluruh berkas APK berbeda untuk setiap hasil build. Jika sertifikat
berbeda, hentikan rilis dan periksa keystore serta alias yang dipakai.

## Pengamanan GitHub Actions

[Workflow Build APK di master](https://github.com/iqbalf-a/qibli/blob/master/.github/workflows/build-apk.yml)
memerlukan keempat [repository secrets](https://github.com/iqbalf-a/qibli/settings/secrets/actions)
berikut. Semuanya telah dikonfigurasi.

| Secret | Isi |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Isi keystore dalam Base64 satu baris |
| `ANDROID_KEYSTORE_PASSWORD` | Kata sandi keystore |
| `ANDROID_KEY_ALIAS` | `qibli` |
| `ANDROID_KEY_PASSWORD` | Kata sandi kunci |

Jika salah satu secret kosong, workflow berhenti. Setelah langkah build,
workflow membersihkan berkas signing sementara meskipun build gagal.
Sebelum publikasi, `apksigner` memverifikasi kedua APK dan workflow
mencocokkan sertifikat masing-masing dengan `EXPECTED_CERT`. Kegagalan
pada satu APK memblokir publikasi keduanya.

[Gradle](../android/app/build.gradle.kts) masih mengizinkan kunci debug
untuk build lokal tanpa `android/key.properties`. Gunakan APK dari workflow
untuk distribusi. Batasi akses ke secrets dan tinjau perubahan workflow
yang dapat membacanya.

## Memulihkan konfigurasi signing

Gunakan cadangan kunci asli jika konfigurasi perlu dipulihkan. Periksa
sertifikat sebelum mengisi ulang secrets. Membuat kunci baru dengan
nama berkas dan alias yang sama akan menghasilkan sertifikat berbeda.

Simpan cadangan terenkripsi di lokasi terpisah dan uji pemulihannya.
Rahasiakan keystore, kata sandi, dan Base64 karena Base64 dapat diubah
kembali menjadi keystore. Jangan menyimpannya di Git, chat, log, atau
artefak publik.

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

## Sebelum menetapkan rilis sebagai Latest

Push ke `master` menghasilkan pre-release. Promosi menjadi **Latest**
dilakukan terpisah setelah pengujian. Pada build yang menyertakan fitur
pemberitahuan update, Qibli mengacu ke `/releases/latest` dan mengabaikan pre-release.

1. Pastikan kedua APK tersedia di **Assets**. Periksa tanda tangan,
   `applicationId` (`com.example.qibli`), dan kenaikan `versionCode`
   dibandingkan dengan build sebelumnya untuk arsitektur yang sama.
2. Pasang versi sebelumnya yang memakai kunci permanen pada perangkat
   uji. Ubah lokasi, mazhab, dan suara adzan. Pasang APK baru tanpa
   uninstall, misalnya dengan `adb install -r qibli-1.0.0-build10-arm64.apk`.
3. Periksa pengaturan, jadwal sholat, adzan, dan widget setelah pembaruan.
   Sertakan petunjuk migrasi satu kali bagi pengguna #7 di catatan rilis.
4. Setelah promosi, periksa tujuan tautan rilis resmi dan kedua unduhan.
   Pada versi lama yang sudah memiliki fitur pemberitahuan update, pastikan
   indikator muncul setelah pemeriksaan berikutnya dan membuka rilis yang tepat.
