"""OST-103 P1 küme B: kaynakta olmayan "henüz / yet" eklenmemeli.

Kimlik = en+tr kaynak çiftinin özeti (assets/l10n/<dil>.json anahtarı). Kaynaklar (en, tr) "not measured",
"is not built", "has not been confirmed", "is uncertain" gibi DURUMU söyler; "henüz / yet / noch / aún / belum /
尚未 / 아직" ise "ileride olacak" vaadini ekler. Bu, durum bildirimini zamansal bir söze çevirir ve ürün
dürüstlüğü kapısının (yüzey dürüstlüğü) tuttuğu sınırı kaydırır. Bekçi kimlik×dil başına: gereken (kaynağa sadık)
kalıp VAR, kaynakta olmayan "henüz" kalıbı YOK. Anlam incelemesi yapay zeka çapraz doğrulamasıdır
(ost-103/capraz-*.md); anadil incelemesi YAPILMADI (UNRUN).
"""
import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
L10N = ROOT / "assets" / "l10n"

# (dil, kimlik, gereken kalıp, yasak eski kalıp)
CASES = [
    ("id", "db0a204bbd114a6b", "Latensi tidak diukur pada", "Latensi belum diukur pada"),
    ("zh-Hans", "db0a204bbd114a6b", "此输出未测量延迟", "此输出尚未测量延迟"),
    ("id", "232fe4a287e6a045",
     "akor tidak tersedia, dan tidak ada data guru", "akor belum dibuat, dan belum ada data guru"),
    ("ko", "232fe4a287e6a045", "화음에 맞추는 단계가 없고", "화음에 맞추는 단계가 아직 없고"),
    ("zh-Hans", "232fe4a287e6a045", "未建立扫弦到和弦的对齐步骤", "尚未建立扫弦到和弦的对齐步骤"),
    ("id", "8986dec9db2141dd", "tidak terhubung dalam versi ini", "belum dihubungkan dalam versi ini"),
    ("zh-Hans", "8986dec9db2141dd", "本版本未连接骨架", "本版本尚未连接骨架"),
    ("id", "d3671006de7d2426", "peristiwa akor tidak ada", "peristiwa akor belum ada"),
    ("zh-Hans", "d3671006de7d2426", "没有步骤将它们映射为一个和弦事件", "尚无步骤将它们映射为一个和弦事件"),
    ("id", "dcc80d521759d7d1", "Latensi tidak dikalibrasi untuk", "Latensi belum dikalibrasi untuk"),
    ("id", "f1293ff0aeecfe01", "satu bagian tidak lulus", "satu bagian belum lulus"),
    ("es-419", "4daa90081d3f5141", "deteniendo el micrófono; no se confirmó su cierre",
     "aún no se confirmó su cierre"),
    ("de", "4daa90081d3f5141", "das Schließen ist unbestätigt.", "das Schließen ist noch unbestätigt."),
    ("id", "4daa90081d3f5141", "penutupannya tidak dikonfirmasi.", "penutupannya belum dikonfirmasi."),
    ("zh-Hans", "4daa90081d3f5141", "未确认关闭。这是处理问题", "尚未确认关闭。这是处理问题"),
    ("es-419", "902333b0e23d36de", "no se confirmó su cierre. La observación",
     "aún no se confirmó su cierre. La observación"),
    ("de", "902333b0e23d36de", "das Schließen ist unbestätigt. Solange",
     "das Schließen ist noch unbestätigt. Solange"),
    ("id", "902333b0e23d36de", "penutupannya tidak dikonfirmasi. Pengamatan",
     "penutupannya belum dikonfirmasi. Pengamatan"),
    ("zh-Hans", "902333b0e23d36de", "未确认关闭。停止请求", "尚未确认关闭。停止请求"),
    ("id", "b88f3859611f68dc", "Status penutupan mikrofon tidak diketahui", "Status penutupan mikrofon belum diketahui"),
    ("id", "c75cba800e45b811", "mayor/minor tidak ditentukan di sini", "mayor/minor belum ditentukan di sini"),
    ("id", "d60d05f657793491", "ketegangannya tidak pasti", "ketegangannya belum pasti"),
    ("id", "8cae3a05aa05d083", "ketegangannya tidak pasti", "ketegangannya belum pasti"),
    ("id", "837326c59ad36b92", "atau tetap tidak pasti", "atau masih belum pasti"),
    # aynı kaynak cümlenin kardeş anahtarları ("remained uncertain" / "did not pass")
    ("id", "2ef9438b4a4757fb", "tetap sama, atau tetap tidak pasti", "tetap sama, atau masih belum pasti"),
    ("id", "5f7b3c17a141a697", "tetap sama, atau tetap tidak pasti", "tetap sama, atau masih belum pasti"),
    ("id", "13b1680dac660ea2", "satu bagian tidak lulus", "satu bagian belum lulus"),
    # gözden geçirenin bulduğu aynı cümle ailesi ("closure has not been confirmed" / "does not exist")
    ("id", "f4983b080cc3e7c3", "penutupan tidak dikonfirmasi.", "penutupan belum dikonfirmasi."),
    ("zh-Hans", "f4983b080cc3e7c3", "未确认关闭。没有生成", "尚未确认关闭。没有生成"),
    ("es-419", "f4983b080cc3e7c3", "no se confirmó su cierre. No se produjo",
     "aún no se confirmó su cierre. No se produjo"),
    ("id", "6b1b2aa47b119ab1", "tahap pemetaan menjadi akor tidak ada", "akor belum ada"),
    ("zh-Hans", "6b1b2aa47b119ab1", "没有步骤将它们映射为一个和弦", "尚无步骤将它们映射为一个和弦"),
]


def _load(tag):
    # YENİ-13: lesson text lives in assets/l10n/<tag>.<course>.json next to the main catalog.
    out = {}
    for p in [L10N / f"{tag}.json", *sorted(L10N.glob(f"{tag}.*.json"))]:
        out.update(json.loads(p.read_text(encoding="utf-8"))["messages"])
    return out


class YetEklenmemeli(unittest.TestCase):
    def test_kimlikler_katalogda(self):
        for tag, mid, _must, _old in CASES:
            self.assertIn(mid, _load(tag), f"{tag}: {mid} katalogda yok")

    def test_kaynakta_olmayan_henuz_yok(self):
        for tag, mid, must, old in CASES:
            text = _load(tag)[mid]
            self.assertIn(must, text, f"{tag}/{mid}: kaynağa sadık kalıp yok")
            self.assertNotIn(old, text, f"{tag}/{mid}: kaynakta olmayan 'henüz' kalıbı duruyor")


if __name__ == "__main__":
    unittest.main()
