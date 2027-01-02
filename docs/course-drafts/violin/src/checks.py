# Own-check lines of the entries passed by "self", and the parts of the level tests.
CHECKS = {
 "vln-s0-01": [
  ("I can point to the strings, bridge and pegs.","Telleri, eşiği ve burguları gösterebiliyorum."),
  ("I can point to the fine tuners and the bow.","Akort vidalarını ve yayı gösterebiliyorum."),
  ("I did not touch the bow hair.","Yay kılına dokunmadım.")],
 "vln-s0-02": [
  ("I stand with my weight on both feet.","Ağırlığım iki ayağımda, rahat duruyorum."),
  ("The violin rests between shoulder and jaw.","Keman omzumla çenem arasında duruyor."),
  ("My left hand can let go for a moment.","Sol elimi bir an çekebiliyorum.")],
 "vln-s0-03": [
  ("I named G, D, A and E from low to high.","Sol, Re, La ve Mi'yi kalından inceye saydım."),
  ("I listened to each string by itself.","Her teli tek tek dinledim.")],
 "vln-s0-07": [
  ("The tuner shows G, D, A and E in tune.","Akort aleti Sol, Re, La ve Mi'yi akortlu gösteriyor."),
  ("I did not force a peg.","Burguyu zorlamadım.")],
 "vln-s0-08": [
  ("My thumb is bent.","Başparmağım bükülü."),
  ("My fingers rest on the stick without squeezing.","Parmaklarım yayın çubuğunda sıkmadan duruyor."),
  ("My wrist and shoulder stay loose.","Bileğim ve omzum gevşek.")],
 "vln-s1-01": [
  ("My wrist is straight.","Bileğim düz."),
  ("My fingers come down from above.","Parmaklarım tele yukarıdan iniyor."),
  ("My thumb does not squeeze the neck.","Başparmağım sapı sıkmıyor.")],
 "vln-s1-33": [
  ("I could hear the soft and the strong bars apart.","Hafif ve güçlü ölçüler kulağa farklı geldi."),
  ("The pitch stayed the same in both.","Ses yüksekliği ikisinde de aynı kaldı.")],
 "vln-s2-16": [
  ("At the frog my wrist stays soft.","Yayın dibinde bileğim yumuşak."),
  ("At the tip my arm opens from the elbow.","Uçta kolum dirsekten açılıyor."),
  ("The bow stays parallel to the bridge.","Yay eşiğe paralel kalıyor.")],
 "vln-s2-19": [
  ("Each note grew and then faded.","Her ses önce büyüdü, sonra söndü."),
  ("The sound did not crack or stop.","Ses çatlamadı ve kesilmedi.")],
 "vln-s2-34": [
  ("I wrote down the days I will practise.","Çalışacağım günleri yazdım."),
  ("Each session has a warm-up, technique, a piece and review.","Her çalışmada ısınma, teknik, parça ve tekrar var.")],
 "vln-s3-13": [
  ("I played in the upper half of the bow.","Yayın üst yarısında çaldım."),
  ("The eighths sounded even.","Sekizlikler eşit duyuldu."),
  ("My upper arm stayed quiet.","Üst kolum sakin kaldı.")],
 "vln-s3-21": [
  ("My whole hand moved, thumb included.","Başparmakla birlikte bütün elim taşındı."),
  ("My first finger is where the third finger was.","Birinci parmağım üçüncü parmağın yerinde."),
  ("My wrist stayed straight.","Bileğim düz kaldı.")],
 "vln-s3-33": [
  ("I chose where the line grows and where it rests.","Ezginin nerede büyüyüp dinleneceğini seçtim."),
  ("I listened to my recording once.","Kaydımı bir kez dinledim.")],
 "vln-s4-14": [
  ("The bow bounced in its middle part.","Yay orta bölümünde sekti."),
  ("I did not push the bounce.","Sekmeyi zorlamadım.")],
 "vln-s4-15": [
  ("My hand rocked slowly and evenly.","Elim yavaş ve düzenli sallandı."),
  ("The note came back to its place.","Ses yerine geri döndü.")],
 "vln-s4-16": [
  ("The note started and ended in tune.","Ses doğru başladı ve doğru bitti."),
  ("The vibrato stayed gentle and even.","Vibrato yumuşak ve düzenli kaldı.")],
 "vln-s4-29": [
  ("I marked loud, soft and growth.","Güçlü, hafif ve büyüme yerlerini işaretledim."),
  ("I played it the same way twice.","İki kez aynı biçimde çaldım.")],
 "vln-s4-30": [
  ("I know how I will start.","Nasıl başlayacağımı biliyorum."),
  ("I take one calm breath before playing.","Çalmadan önce sakin bir nefes alıyorum."),
  ("I know how I will end.","Nasıl bitireceğimi biliyorum.")],
 "vln-s4-35": [
  ("I picked two pieces.","İki parça seçtim."),
  ("I wrote down the day I will return to them each week.","Her hafta onlara döneceğim günü yazdım.")],
}
# (first bar, last bar, title en, title tr)
PARTS = {
 "vln-s1-test": [(1,2,"D scale","Re dizisi"),(3,4,"Low notes","Pes sesler"),(5,6,"Eighth notes","Sekizlikler")],
 "vln-s2-test": [(1,4,"G scale, two octaves","İki oktav Sol dizisi"),(5,6,"Dot and slur","Nokta ve bağ")],
 "vln-s3-test": [(1,2,"Flat key","Bemollü dizi"),(3,4,"Third position","Üçüncü konum"),(5,5,"Syncopation","Senkop")],
 "vln-s4-test": [(1,2,"Wide range","Geniş ses alanı"),(3,3,"Shift","Konum değişimi"),(4,5,"Ending","Bitiş")],
}
