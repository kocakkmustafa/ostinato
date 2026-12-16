"""OST-270: kurs listesinde "yeni sürüm" ilerleme bildirimi (SettingsCopy.progressNewerVersion), 14 dil bekçisi.

Kaynak çift en+tr; kimlik = sha256(en + NUL + tr)[:16] (üretici: build_message_ids.py --add content/ui).
Bekçi: (1) çift lib/app/screens/settings_copy.dart'ta ve content/ui/settings.json aynasında; (2) kimlik
lib/app/app_message_ids.dart haritasında; (3) 14 katalogun her birinde BEKLENEN metin birebir;
(4) katalog dosyaları H-48 biçiminde (satır başına bir mesaj; konum şartı YENİ-58 ile kalktı);
(5) hiçbir dilde vaat/henüz sözcüğü ve "bozuk/hasarlı/okunamadı" anlamı yok; sayı/yer tutucu yok.
Anadil incelemesi YAPILMADI (UNRUN; OST-261 ailesi). Onay listesine EKLENMEZ.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
L10N = ROOT / "assets" / "l10n"

EN = ("Your saved progress was written by a newer version of the app, so this version does not show it and does "
      "not save new progress. Your saved file is left as it is.")
TR = ("Kayıtlı ilerlemen uygulamanın daha yeni bir sürümü tarafından yazılmış; bu sürüm onu göstermiyor ve yeni "
      "ilerlemeni kaydetmiyor. Kayıtlı dosyan olduğu gibi duruyor.")

TEXTS = {
    "en": EN,
    "tr": TR,
    "ar": "كُتب تقدّمك المحفوظ بواسطة إصدار أحدث من التطبيق، لذلك لا يعرضه هذا الإصدار ولا يحفظ أي تقدّم جديد. يبقى ملفك المحفوظ كما هو.",
    "de": "Dein gespeicherter Fortschritt wurde von einer neueren Version der App geschrieben. Diese Version zeigt ihn nicht an und speichert keinen neuen Fortschritt. Deine gespeicherte Datei bleibt unverändert.",
    "es-419": "Tu progreso guardado fue escrito por una versión más reciente de la app, así que esta versión no lo muestra ni guarda progreso nuevo. Tu archivo guardado se queda como está.",
    "fr": "Ta progression enregistrée a été écrite par une version plus récente de l'appli : cette version ne l'affiche pas et n'enregistre pas de nouvelle progression. Ton fichier enregistré reste tel quel.",
    "hi": "आपकी सहेजी हुई प्रगति ऐप के नए संस्करण ने लिखी थी, इसलिए यह संस्करण उसे नहीं दिखाता और नई प्रगति सहेजता भी नहीं है। आपकी सहेजी हुई फ़ाइल जैसी है वैसी ही रहती है।",
    "id": "Kemajuan Anda yang tersimpan ditulis oleh versi aplikasi yang lebih baru, jadi versi ini tidak menampilkannya dan tidak menyimpan kemajuan baru. File tersimpan Anda dibiarkan apa adanya.",
    "it": "I tuoi progressi salvati sono stati scritti da una versione più recente dell'app, quindi questa versione non li mostra e non salva nuovi progressi. Il tuo file salvato resta così com'è.",
    "ja": "保存されている進捗は、より新しいバージョンのアプリによって書き込まれたため、このバージョンでは表示されず、新しい進捗も保存されません。保存済みのファイルはそのまま残ります。",
    "ko": "저장된 진행 상황은 더 새로운 버전의 앱이 기록한 것이라, 이 버전에서는 표시되지 않고 새 진행 상황도 저장되지 않습니다. 저장된 파일은 그대로 유지됩니다.",
    "pl": "Twoje postępy zostały zapisane przez nowszą wersję aplikacji, więc ta wersja ich nie pokazuje i nie zapisuje nowych postępów. Zapisany plik pozostaje bez zmian.",
    "pt-BR": "Seu progresso salvo foi gravado por uma versão mais nova do app, então esta versão não o mostra e não salva progresso novo. Seu arquivo salvo fica como está.",
    "zh-Hans": "你已保存的进度由较新版本的应用写入，因此此版本不会显示它，也不会保存新的进度。已保存的文件保持原样。",
}

# en/tr kaynağında bulunmaması gereken vaat sözcükleri (K-81/H-26: yeni vaat yok)
YASAK_EN = re.compile(r"\b(guarantee\w*|always|never|yet|soon|expert\w*|coming)\b", re.IGNORECASE)
YASAK_TR = re.compile(r"garanti|kesin|her zaman|asla|henüz|yakında|uzman", re.IGNORECASE)
# "bozuk/hasarlı/okunamadı" anlamı: bu kipte yanlış (dosya hasarlı değil). Dil başına küçük liste.
HASAR = {
    "en": r"damag|corrupt|could not be read|broken",
    "tr": r"hasar|bozuk|okunamad",
    "ar": r"تالف|تعذّر قراءة|تعذر قراءة|معطوب",
    "de": r"beschädig|defekt|konnte nicht gelesen|kaputt",
    "es-419": r"dañad|corrupt|no se pudo leer",
    "fr": r"endommag|corromp|n'a pas pu être lu|impossible à lire",
    "hi": r"क्षतिग्रस्त|खराब|पढ़ा नहीं जा",
    "id": r"rusak|tidak dapat dibaca|tidak bisa dibaca",
    "it": r"danneggiat|corrott|non è stato possibile leggere",
    "ja": r"破損|壊れ|読み取れ|読み込めません",
    "ko": r"손상|읽을 수 없",
    "pl": r"uszkodz|nie udało się odczytać",
    "pt-BR": r"danificad|corromp|não foi possível ler",
    "zh-Hans": r"损坏|无法读取|已损毁",
}


def mid(en, tr):
    return hashlib.sha256(f"{en}\0{tr}".encode("utf-8")).hexdigest()[:16]


ID = mid(EN, TR)


class YeniSurum(unittest.TestCase):
    def test_14_dil(self):
        self.assertEqual(sorted(TEXTS), sorted(p.stem for p in L10N.glob("*.json") if "." not in p.stem))

    def test_dart_kaynagi(self):
        src = (ROOT / "lib" / "app" / "screens" / "settings_copy.dart").read_text(encoding="utf-8")
        self.assertIn("progressNewerVersion", src)
        for s in (EN, TR):
            self.assertIn(s.replace("'", "\\'"), src)

    def test_json_aynasi(self):
        mirror = json.loads((ROOT / "content" / "ui" / "settings.json").read_text(encoding="utf-8"))
        self.assertIn((EN, TR), {(m["en"], m["tr"]) for m in mirror["messages"]})
        self.assertIn("progressNewerVersion", {m.get("id") for m in mirror["messages"]})

    def test_kimlik_haritada(self):
        table = (ROOT / "lib" / "app" / "app_message_ids.dart").read_text(encoding="utf-8")
        self.assertIn(f'"{ID}"', table)

    def test_katalog_metinleri(self):
        for tag, text in TEXTS.items():
            msgs = json.loads((L10N / f"{tag}.json").read_text(encoding="utf-8"))["messages"]
            self.assertEqual(msgs.get(ID), text, tag)

    def test_tek_satir_h48(self):
        """H-48 biçimi: satır başına bir mesaj, girintisiz, ayraç boşluksuz.

        YENİ-58: eski "anahtar messages'ın SONUNDA" koşulu yalnız OST-270 eklendiği an için doğruydu; sonraki
        eklemeler (OST-077 `18ac90cd63420e15`) anahtarı meşru olarak sondan bir öncekine itti. Konum yerine
        satırın yapısı sınanır: sonraki satır "}" ise virgülsüz, değilse virgüllü ve bir mesaj satırı.
        """
        for tag, text in TEXTS.items():
            lines = (L10N / f"{tag}.json").read_text(encoding="utf-8").split("\n")
            hit = [i for i, l in enumerate(lines) if l.startswith(f'"{ID}":')]
            self.assertEqual(len(hit), 1, tag)
            line = lines[hit[0]]
            self.assertEqual(line.rstrip(","), json.dumps({ID: text}, ensure_ascii=False, separators=(",", ":"))[1:-1], tag)
            nxt = lines[hit[0] + 1]
            if nxt == "}":
                self.assertFalse(line.endswith(","), f"{tag}: son anahtar virgülsüz")
            else:
                self.assertTrue(line.endswith(","), f"{tag}: ara anahtar virgüllü")
                self.assertRegex(nxt, r'^"[0-9a-f]{16}":"', f"{tag}: sonraki satır da H-48 mesaj satırı")

    def test_vaat_yok(self):
        self.assertIsNone(YASAK_EN.search(EN))
        self.assertIsNone(YASAK_TR.search(TR))
        for tag, text in TEXTS.items():
            self.assertNotRegex(text, r"\{v\d+\}", f"{tag}: yer tutucu yok")
            self.assertNotRegex(text, r"\d", f"{tag}: sayı/oran yok")

    def test_hasarli_anlami_yok(self):
        for tag, text in TEXTS.items():
            self.assertIsNone(re.search(HASAR[tag], text, re.IGNORECASE), f"{tag}: bu kipte 'hasarlı' anlamı yanlış")


if __name__ == "__main__":
    unittest.main()
