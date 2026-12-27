"""OST-103 P1 küme I: P1 çapraz doğrulamasının ORTA kalıntıları (4 hücre; ayrı gözden geçiren ONAY).

- bf1c5eb8be44474e (O2-116 öncesi 26c6e2bdc2e5996e; mikrofon kapanışı bekleyen durum metni; kaynak artık "…this does not turn listening on.",
  çünkü bu ekranda hiç kayıt yapılmaz):
  it "nuova osservazione con il microfono" ve ja "新しいマイク観察" kaynaktaki "recording" terimini bozuyordu →
  it "nuova registrazione", ja "新しい録音" idi; kaynak değişince it "non attiva l’ascolto", ja "聞き取りはオンになりません".
- 91d1a448673aff22 (kaynak: "Position linking becomes a large stretch…" = sorun TESPİTİ): ko düz eylem cümlesiydi
  ("…큰 벌림으로 포지션을 연결합니다") → betim ("…크게 벌리는 동작이 됩니다").
- b5a6de44a2647f38 hi: "louder" için "ज़्यादा ज़ोर" (güç/baskı okunur) → "ज़्यादा तेज़ आवाज़".
Bekçi: onaylı hücrede metin TAM olarak onaylı değerdir; eski kalıp YOKTUR. Anadil incelemesi YAPILMADI (UNRUN).
"""
import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
L10N = ROOT / "assets" / "l10n"


def _load(lang):
    return json.loads((L10N / f"{lang}.json").read_text(encoding="utf-8"))["messages"]


def _text(value):
    return value if isinstance(value, str) else " ".join(value.values())


# (dil, kimlik) -> (onaylı TAM değer, değerde bulunmaması gereken eski kalıp)
HUCRE = {
    ("it", "bf1c5eb8be44474e"): (
        "Il microfono si sta ancora chiudendo, oppure il telefono non ha confermato che è chiuso. "
        "L’ascolto resta disattivato. Aggiorna lo stato; questo non attiva l’ascolto.",
        "osservazione",
    ),
    ("ja", "bf1c5eb8be44474e"): (
        "マイクを閉じている途中か、マイクが閉じたことをスマートフォンが確認できていません。聞き取りはオフのままです。"
        "状態を更新してください。更新しても聞き取りはオンになりません。",
        "マイク観察",
    ),
    ("ko", "91d1a448673aff22"): (
        "포지션 연결이 손을 떼거나 옮기지 않은 채 크게 벌리는 동작이 됩니다.",
        "연결합니다",
    ),
    ("hi", "b5a6de44a2647f38"): (
        "हर सेटअप में खुले तार की हल्की ध्वनि की तुलना करें; ज़्यादा तेज़ आवाज़ को बेहतर आसन के बराबर न मानें।",
        "ज़्यादा ज़ोर",
    ),
}


class OrtaKalinti(unittest.TestCase):
    def test_kimlikler_katalogda(self):
        for lang, mid in sorted(HUCRE):
            with self.subTest(lang=lang, id=mid):
                self.assertIn(mid, _load(lang), f"{lang}: {mid} katalogda yok")

    def test_onayli_deger(self):
        for (lang, mid), (deger, _) in sorted(HUCRE.items()):
            with self.subTest(lang=lang, id=mid):
                self.assertEqual(_text(_load(lang)[mid]), deger, f"{lang}/{mid}: onaylı değer değil")

    def test_eski_kalip_yok(self):
        for (lang, mid), (_, bad) in sorted(HUCRE.items()):
            with self.subTest(lang=lang, id=mid):
                self.assertNotIn(bad, _text(_load(lang)[mid]), f"{lang}/{mid}: eski kalıp '{bad}'")


if __name__ == "__main__":
    unittest.main()
