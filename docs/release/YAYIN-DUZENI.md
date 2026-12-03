# Yayın düzeni (OST-010, KARAR H-23)

Bu belge depoda yalnızca **kuralı** taşır. Yayın betikleri, kimlik bilgileri ve mağaza yazma yolları bu depoda yoktur ve burada açıklanmaz.

## 1. Kim, nerede, nasıl
- **Yayın derlemesi ve gönderim merkez oturumda yapılır**, **temiz ağaçtan** ve **makbuzla**: derleme yalnız izlenen, commit'lenmiş ve kirli olmayan bir ağaçtan alınır; çıktı dosyasının özeti ile kaynak commit'i bir makbuza yazılır (K10: mağaza = depo = makbuz).
- Bir kol oturumu mağazaya yazmaz, yayın derlemesi almaz, gönderim yapmaz. Mağaza **okuması** yalnız salt-okur araçla ve sürüm adayı zamanında yapılır; sonucu bekçiye `--store-builds` JSON'u olarak verilir (aşağıda).
- Eski yayın betikleri depoya **alınmaz**; ayıklanmış bir derleme betiği gerekirse Holding verir.

## 2. `release/*` dal kuralı
- Her mağaza sürümü `release/<X.Y.Z>` dalında hazırlanır. Dal adındaki sürüm, o daldaki `pubspec.yaml` sürümüyle aynıdır.
- Yayınlanmış ya da incelemeye gönderilmiş bir `release/*` dalı **donuktur**: yalnız aynı sürüm numarasının yeni bir **build** numarası gerekiyorsa, onu bağlı kalan kişi merkez oturumda ekler; başka değişiklik girmez.
- Bir sonraki yama sürümü (örn. 1.0.4) donuk dalın ucundan (`release/1.0.3`) dallanır; `main`'den değil.
- `main` her zaman **tüm** `release/*` dallarının en yüksek build'inden **büyük** bir build taşır. Bu bir kapıdır (aşağıda).
- `main`'e bir `release/*` dalındaki düzeltme alınacaksa commit tek tek değerlendirilir; eşdeğeri `main`'de varsa alınmaz (kayıt PR gövdesindedir).

## 3. Sürüm alanı
- Sürüm `pubspec.yaml` içinde `version: X.Y.Z+B` biçimindedir. **Sürüm + build çifti benzersizdir.**
- Build numarası tek yönde artar: bir `release/*` dalında ya da mağazada görülmüş hiçbir build yeniden kullanılmaz.

## 4. Sürüm bekçisi (`tools/check_release_version.py`)
Ağsız, yalnız standart kütüphane. Kurallar:
1. `main` pubspec'indeki sürüm+build çifti hiçbir `release/*` dalında yok.
2. Build, diğer `release/*` dallarının en yüksek build'inden **kesin büyük**.
3. `--store-builds <json>` verilmişse build, mağaza son build'inin **kesin üstünde** (iOS ve Android ayrı).
4. `--release-candidate`: sürüm adayında mağaza geri okuma kanıtı **zorunlu**; iki mağazadan biri build içermiyorsa kırmızı.
Bozuk ya da okunamayan girdi **yeşil sayılmaz** (çıkış 2).

`--store-builds` JSON biçimi: `{"ios": [<build>, ...], "android": [<build>, ...]}`. Bu dosyayı salt-okur mağaza okumasından (iOS: derleme listesi; Android: paket listesi) sürüm adayı zamanında merkez oturum üretir; bekçi mağazaya bağlanmaz.

## 5. Bu belge ne yapmaz
- 2.0'ın mağazada halka açılması ya da fiyat/abonelik kararı **kurucu sözündedir**; bu belge açılış değildir.
- Kimlik bilgisi, anahtar ya da sertifika adı, konumu veya değeri burada yazılmaz.
