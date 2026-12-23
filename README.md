# Laskar Hijau – Park Cleaning Simulator 3D

Prototipe game simulasi perawatan taman untuk Android menggunakan Godot 4.

## Fitur prototipe saat ini
- Area taman 3D sederhana dengan pepohonan, bangku, lampu taman, dan jalur pejalan kaki.
- Karakter petugas Laskar Hijau berbaju hijau dengan rompi keselamatan.
- Kontrol sentuh di layar dan kontrol keyboard.
- Tujuh misi awal: sampah plastik, sampah kertas, tanaman yang perlu dipangkas, dahan, pohon, rumput liar, dan tanaman kering.
- Enam pilihan alat kerja; misi hanya dapat diselesaikan dengan alat yang sesuai.
- Sistem poin dan progres misi.

## Build APK otomatis
1. Buka tab **Actions** pada repository GitHub.
2. Pilih workflow **Build Android APK**.
3. Tekan **Run workflow** dan pilih branch `main`.
4. Tunggu sampai semua langkah berstatus hijau.
5. Buka hasil workflow dan unduh artifact **LaskarHijau-Android-APK**.
6. Ekstrak ZIP artifact untuk mendapatkan `LaskarHijau.apk`.

Workflow memakai Godot 4.3.3 dan preset Android debug. APK debug cocok untuk pengujian; distribusi Play Store memerlukan penandatanganan release dengan keystore milik pengembang.

## Menjalankan di komputer
1. Instal Godot 4.3.x.
2. Import folder repository sebagai project.
3. Jalankan scene utama.

## Catatan status
Ini masih prototipe awal. Visual karakter dan peralatan masih berupa bentuk 3D sederhana, belum model artistik final. Build perlu dijalankan di GitHub Actions dan hasil APK perlu diuji pada perangkat Android. Animasi alat, audio, level taman Jakarta, penyimpanan progres, dan optimasi performa masih menjadi pekerjaan lanjutan.
