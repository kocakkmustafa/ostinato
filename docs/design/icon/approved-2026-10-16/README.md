# Ostinato — onaylı native simge, 16 Ekim 2026

Onay sürümü: `original-unchanged`. `master.png`, onay registry'sindeki
kaynakla byte eşidir: SHA-256 `6db03e9cdc6da965fc88ed28e6fd7f78aedf02a5d3fe4927bacffdd6b6a57b73`.

Mevcut iOS `AppIcon` kataloğundaki 19 kayıt / 15 benzersiz PNG ve Android
`@mipmap/ic_launcher` kaynağının 5 yoğunluk PNG'si doğrulandı. 19 PNG bu
masterdan doğrudan LANCZOS ile yenilendi; mevcut iOS 1024 PNG onaylı masterla
zaten byte eşiydi ve korunmuştur. Kare çerçeve ve RGB renk örnekleri korunur; kırpma, ek inset, yeniden
çizim, renk dönüşümü ve dosyaya gömülü köşe maskesi yoktur. Küçültülen PNG'lere
sRGB etiketi eklenir; alfa yoktur. Platform maskeleri OS tarafından uygulanır.

Dosya başına boyut, SHA-256, önceki SHA-256 ve başlangıç commit'i
[`manifest.json`](manifest.json) içindedir. Üretim, kurulu Pillow ve mevcut
`tools/uret_ikon_launch.py` (Lissom) içindeki native boyut/LANCZOS tarifini
kullanır; eski kaynak seçimi ve launch döngüsü çalıştırılmaz.

Tekrar üretmek için repo kökünden mevcut Pillow ile, bu manifestteki her
`assets` kaydı için aşağıdaki işlemi uygulayın:

```python
import json, shutil
from pathlib import Path
from PIL import Image, PngImagePlugin
m = json.loads(Path("docs/design/icon/approved-2026-10-16/manifest.json").read_text())
source = Path(m["master"]["path"])
tag = PngImagePlugin.PngInfo()
tag.add(b"sRGB", b"\x00")
with Image.open(source) as image:
    for asset in m["assets"]:
        size = tuple(asset["dimensions"])
        if image.size == size:
            shutil.copyfile(source, asset["path"])
        else:
            image.resize(size, Image.Resampling.LANCZOS).save(asset["path"], pnginfo=tag)
```

Ana ürünün iOS ve Android dışında shipping platform hedefi yoktur. Android'de
adaptive XML veya ayrı round icon yoktur; mevcut legacy launcher yapısı korunur.
Ostinato'nun üçüncü parti örnekleri ve `tools/midi_spike/macos` ürün hedefi değildir.

Görsel kontrol: 180/120/60/48 px simgeler ile örnek yuvarlak/yuvarlatılmış OS
maskelerinde ana figür korunur; tam kare kaynak kaybı yoktur. Bu, kaynak/asset
kontrolüdür; gerçek launcher veya native kurulum kabulü değildir.

Eski adaylar ve kullanıcı görselleri tarihsel olarak korunmuştur. LaunchImage
ve splash kaynakları ayrı görsellerdir. Yeni simge entegrasyonu mağaza ekran
görüntülerinin veya mağaza görsellerinin hazır olduğu anlamına gelmez.
Build/simülatör, push/PR/CI ve mağaza yüklemesi bu çalışmada yapılmadı.

Odaklı kontroller: 20 PNG boyutu/PNG bütünlüğü/SHA-256/RGB/alfasızlık/sRGB ve
masterdan piksel eşliği PASS; 19 iOS katalog kaydı ve Android launcher
bağlantısı PASS. Ayrıntılı kontrol sonuçları manifesttedir.

## Source of the design (added 2026-12-23)

The icon itself was not changed.

- Known: the file `docs/store/icon-candidates/D-rhythm-O-dark-selected-reference.png` (1254 x 1254, SHA-256 `8ad401ceaaa4c0580c8fc4e18491c8be846a6e6eeeb1ed319c6b66ae71381e77`) shows the same design and carries content credentials. They name ChatGPT with gpt-image, are dated 2026-09-23 and mark the picture as made by an AI model (`trainedAlgorithmicMedia`). The entry was read; its signature was not verified.
- Known: `master.png` came into the repository on 2026-09-25 (`606bacdc`) as `D-rhythm-O-dark-App-Store-1024.png`, the same bytes. It carries no credentials of its own. The candidates' record says it was sized from the reference.
- Known: all smaller icons come from `master.png` with the recipe above.
- Not exactly repeatable: one new resize of the reference to 1024 (ImageMagick, Lanczos) is very close to `master.png` but not the same pixel for pixel. The tool and settings of that first resize are unknown.
- Unknown: the prompt, the account and its plan, and whether a person changed anything by hand.
