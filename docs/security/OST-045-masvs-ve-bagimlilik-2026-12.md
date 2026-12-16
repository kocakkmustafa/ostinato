# Güvenlik denetimi özeti — OWASP MASVS ve bağımlılık taraması (2026-12-03)

Bu belge kamuya açık bir özettir. Ayrıntılı bulgular özel kayıtta tutulur; güvenlik bildirimi için [SECURITY.md](../../SECURITY.md) (GitHub özel güvenlik bildirimi) kullanılır.

## Yöntem
- **Tarih ve kaynak sürüm:** 2026-12-03; `main` dalının o günkü hâli. Ortak çekirdek kütüphanesi (`motion-core`) uygulamanın pinlediği sürümden okundu.
- **Çerçeve:** OWASP MASVS, 8 grup ve 24 kontrol (kontrol kimlikleri resmî sayfadan teyit edildi; kontrol metinleri özetlenmiştir, birebir değildir).
- **Bağımlılık taraması:** osv-scanner 2.7.1 (osv-scalibr 0.5.3; ücretsiz, açık kaynak; osv.dev'e yalnız paket adı ve sürüm gönderilir). Kapsam: Dart/Flutter kilitleri (uygulama, iki yerel paket, iki araç), Rust `Cargo.lock`, Android bileşenleri için CycloneDX SBOM, çekirdek kütüphane kilitleri.
- **Kapsam dışı / doğrulanmadı:** canlı sunucu ayarları, cihaz üzerinde ağ yakalaması, derlenmiş ikililer (cihaz ve derleme gerektirir). Aşağıdaki "geçti" hükümleri kaynak/manifest düzeyindedir; birleşik manifest ve cihaz testi ile doğrulanmamıştır.
- **Sınırlar:** CocoaPods için osv-scanner çıkarıcısı yoktur; Pod bileşenleri araçla taranamadı, elle değerlendirildi (üçüncü taraf bileşen sayısı sınırlıdır). Gradle için kilit dosyası yoktur; tek kaynak SBOM'dur.

## Sonuç (24 kontrol)
| Durum | Sayı |
|---|---|
| Geçti | 3 |
| Uygulanmaz | 2 |
| Kaldı | 19 |

"Kaldı" maddelerinin ayrıntısı bu belgede yer almaz; **ayrıntı özel kayıtta**, bildirim için SECURITY.md'ye bakın.

### Geçti
- **Kimlik ve yetki (AUTH-1):** oturum açma PKCE akışıyla yapılır; satın alma yetkisi yalnız sunucu doğrulamasıyla verilir; hesap silme açık onay ister. Bu hüküm notludur: ilgili kısıtlar özel kayıtta izlenir.
- **Ağ iletişimi (NETWORK-1), manifest düzeyi:** iOS'ta ATS istisnası ve Android'de düz metin trafik izni tanımlı değildir (`ios/Runner/Info.plist`, `android/app/src/main/AndroidManifest.xml`). Birleşik manifest ve cihazda ağ yakalaması yapılmadı; derleme ve cihaz testi gerekir.
- **Erişimi en aza indirme (PRIVACY-1), manifest düzeyi:** Android kaynak manifestinde yalnız ağ ve mikrofon izni bildirilir; kamera ve depolama izinleri çıkarılır (`android/app/src/main/AndroidManifest.xml`). Birleşik manifest doğrulanmadı; derleme ve cihaz testi gerekir.

### Uygulanmaz
- **Yerel kimlik doğrulama (AUTH-2):** biyometri ya da yerel kilit yoktur ve gerekmemektedir.
- **WebView (PLATFORM-2):** uygulamada WebView bileşeni yoktur (`pubspec.lock` taraması).

## Bağımlılık açıkları
- **Yüksek/kritik: 2** (kritik: 0). Hepsi gerekçeli ve süreli istisna kapsamındadır (`osv-scanner.toml`); düzeltme planlıdır. İstisnasız yüksek/kritik açık: 0.
- Orta/düşük: yalnızca geliştirme aracında; uygulamaya girmez.
- Dart/Flutter ve Rust kilitlerinde bilinen açık yoktur. OSV'de Pub ekosistemi kaydı seyrektir: açık bulunmaması güvenli olduğu anlamına gelmez.
- Tarama her değişiklikte ve haftalık olarak CI'da koşar (`.github/workflows/security.yml`).
