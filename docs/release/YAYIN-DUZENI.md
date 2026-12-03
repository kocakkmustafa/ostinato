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
5. Build **≥ 1**: pubspec build'i 0 ise kırmızı; mağaza dosyasında ya da `release/*` okumasında 0/negatif build, ya da mağaza değerinin liste olmayıp metin olması ("99") okunamadı sayılır.
6. `--ci`: `release/*` listesi boşsa çıkış 2 (sığ klon ya da eksik fetch; CI klonu `fetch-depth: 0` ister).
7. HEAD ile aynı uçta duran **başka** bir `release/*` dalı da sayılır; yalnız HEAD'in kendi dalı kendine karşı sınanmaz.
Bozuk ya da okunamayan girdi **yeşil sayılmaz** (çıkış 2).

**`release/*` dalında CI mağaza kanıtı ister.** `run_gates.sh` bekçiyi `--auto-candidate` ile de koşar: dal (ya da CI'ın dal değişkenleri) `release/*` ise kural 3-4 kendiliğinden işler ve CI, `STORE_BUILDS_JSON` ortam değişkeninin gösterdiği mağaza geri okuma dosyasını ister. Bu dosyayı merkez oturum, sürüm adayı zamanında salt-okur mağaza okumasından (app-publish) üretir; bekçi ağa çıkmaz. Dosya yoksa kırmızı, okunamıyorsa çıkış 2'dir. `OSTINATO_RELEASE_CANDIDATE=1` adayı her dalda zorlar (`0` ya da boş: etkisiz; başka değer çıkış 2). CI şu an bu dosyayı kendiliğinden sağlamaz: `release/*` hedefli bir PR ya da push, dosya verilene kadar kırmızıdır (aday = kanıt şart). `release/*` olmayan dalda adım "sürüm adayı değil" diye görünür biçimde atlanır. Yalnız `main` ve sonraki `release/*` dalları etkilenir; donuk `release/1.0.3` ve önceki dallara bu değişiklikle hiçbir şey gitmez.

`--store-builds` JSON biçimi: `{"ios": [<build>, ...], "android": [<build>, ...]}`. Bu dosyayı salt-okur mağaza okumasından (iOS: derleme listesi; Android: paket listesi) sürüm adayı zamanında merkez oturum üretir; bekçi mağazaya bağlanmaz.

## 5. Bu belge ne yapmaz
- 2.0'ın mağazada halka açılması ya da fiyat/abonelik kararı **kurucu sözündedir**; bu belge açılış değildir.
- Kimlik bilgisi, anahtar ya da sertifika adı, konumu veya değeri burada yazılmaz.
