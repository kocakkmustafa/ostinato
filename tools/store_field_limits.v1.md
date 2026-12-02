# Mağaza alan limitleri — depodaki sürümlü anlık görüntü (v1)

> Kaynak: aile katmanı `motion-core/workspace/MAGAZA-ALAN-LIMITLERI.md`, `## 📐 LİMİTLER` bölümü (2026-12-02'de kopyalandı; limitlerin asıl kaynağı Apple App Store Connect ve Google Play Console alan sınırlarıdır).
> Neden depoda: o dosya bu deponun dışındadır (pinli Core'da `workspace/` yok); temiz bir klonda ve CI'da bulunamayınca kapı KÖR kalıyordu (DEN-KT-01). `tools/validate_store_listing_limits.py` limiti BU dosyadan okur; aile dosyası yerelde erişilebilirse ikisi AYNI sayıları söylemek zorundadır (sapma = kırmızı, "bu dosyayı tazele").
> Biçim sözleşmesi: `| \`anahtar\` | **N** |` satırları (parse_limits); bu başlık ve notlar ayrıştırılmaz.

### App Store (ASC)
| alan | limit | not |
|---|---|---|
| `appStore/name` | **30** | görünen ad |
| `appStore/subtitle` | **30** | |
| `appStore/promotionalText` | **170** | inceleme olmadan güncellenebilir |
| `appStore/keywords` | **100** | **UTF-8 byte, virgüller dâhil**, tüm dize |
| `description` | **4000** | |

### Google Play
| alan | limit | not |
|---|---|---|
| `playStore/title` | **30** | opsiyonel — yoksa `appStore/name` kullanılır |
| `playStore/shortDescription` | **80** | en dar limit |
| `description` (full) | **4000** | |
