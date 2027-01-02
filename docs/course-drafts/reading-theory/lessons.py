# The lessons. Run through build.py, not on its own.
# ruff: noqa: F821
NONE = ("none", "hiçbiri")

# ======================================================================
stage(0, "First steps", "İlk adımlar")

lesson(("High and low", "İnce ve kalın"),
       ("Tell a higher sound from a lower one on paper.", "Kâğıt üzerinde ince sesi kalın sesten ayırın."),
       ("On the staff, the higher a note sits, the higher it sounds. We read from left to right.",
        "Dizekte nota ne kadar yukarıdaysa sesi o kadar incedir. Soldan sağa okuruz."),
       play("treble", "4/4", "E4:h C5:h", "F4:h E5:h"), 60,
       [ask("Which sounds higher: a note high on the staff or low on it?",
            "Hangisi daha ince duyulur: dizekte yukarıdaki nota mı, aşağıdaki mi?",
            ("the higher one", "yukarıdaki"), ("the lower one", "aşağıdaki"), ("both the same", "ikisi aynı")),
        ask("The notes climb the staff. What does the melody do?",
            "Notalar dizekte yukarı çıkıyor. Ezgi ne yapar?",
            ("goes up", "incelir"), ("goes down", "kalınlaşır"), ("stays", "aynı kalır")),
        ask("Two notes sit on the same place. How do they sound?",
            "İki nota aynı yerde duruyor. Nasıl duyulurlar?",
            ("the same pitch", "aynı yükseklikte"), ("one higher", "biri daha ince"), ("one lower", "biri daha kalın")),
        ask("In which direction do we read music?", "Müziği hangi yöne doğru okuruz?",
            ("left to right", "soldan sağa"), ("right to left", "sağdan sola"), ("bottom to top", "aşağıdan yukarıya"))])

lesson(("A steady beat", "Düzenli vuruş"),
       ("Count a steady beat aloud.", "Düzenli bir vuruşu sesli sayın."),
       ("The beat is the even pulse under the music. Tempo is its speed, in beats a minute. Clap on each count.",
        "Vuruş, müziğin altındaki eşit nabızdır. Tempo vuruşun hızıdır, dakikadaki vuruş sayısıyla belirtilir. Her sayıda el çırpın."),
       play("rhythm", "4/4", "x:q x:q x:q x:q", "x:q x:q x:q x:q"), 70,
       [ask("What is the beat?", "Vuruş nedir?", ("an even pulse", "eşit aralıklı nabız"),
            ("the loudest note", "en güçlü nota"), ("the last note", "son nota")),
        ask("You count 1 2 3 4. How should the counts be spaced?", "1 2 3 4 sayıyorsunuz. Sayılar arası nasıl olmalı?",
            ("all equal", "hepsi eşit"), ("getting shorter", "gittikçe kısalan"), ("getting longer", "gittikçe uzayan")),
        ask("What does tempo mean?", "Tempo ne demektir?", ("how fast the beat is", "vuruşun hızı"),
            ("how loud it is", "sesin gücü"), ("how high it is", "sesin inceliği")),
        ask("Which tempo is faster?", "Hangi tempo daha hızlı?", ("120 beats a minute", "dakikada 120 vuruş"),
            ("60 beats a minute", "dakikada 60 vuruş"), ("80 beats a minute", "dakikada 80 vuruş"))])

lesson(("Seven note names", "Yedi nota adı"),
       ("Say the seven note names forwards and backwards.", "Yedi nota adını ileri ve geri söyleyin."),
       ("The names are C D E F G A B, then they start again. In solfège: do re mi fa sol la si.",
        "Adlar do re mi fa sol la si diye gider, sonra baştan başlar. İngilizcede C D E F G A B."),
       play("treble", "4/4", *line(scale("C4", "major"))), 70,
       [ask("Which note comes after E?", "Mi'den sonra hangi nota gelir?", ("F", "fa"), ("D", "re"), ("G", "sol")),
        ask("Which note comes after B?", "Si'den sonra hangi nota gelir?", ("C", "do"), ("A", "la"), ("D", "re")),
        ask("Which note comes before G?", "Sol'den önce hangi nota gelir?", ("F", "fa"), ("A", "la"), ("E", "mi")),
        ask("Going down from C, which note comes next?", "Do'dan aşağı inerken hangi nota gelir?", ("B", "si"), ("D", "re"), ("A", "la"))] +
       [ask("Which letter names sol?", "Sol hangi harfle gösterilir?", ("G", "G"), ("F", "F"), ("A", "A"))])

lesson(("Lines and spaces", "Çizgiler ve aralıklar"),
       ("Find a line note and a space note.", "Çizgi notasını ve aralık notasını bulun."),
       ("The staff has five lines and four spaces, counted up. Going up, notes alternate line and space.",
        "Dizekte aşağıdan yukarı beş çizgi, dört aralık vardır. Notalar çıkarken sırayla çizgiye ve aralığa yazılır."),
       play("treble", "4/4", "E4:q F4:q G4:q A4:q", "B4:q C5:q D5:q E5:q"), 70,
       [ask("How many lines does the staff have?", "Dizekte kaç çizgi vardır?", ("five", "beş"), ("four", "dört"), ("six", "altı")),
        ask("Which line is the first line?", "Birinci çizgi hangisidir?", ("the bottom one", "en alttaki"), ("the top one", "en üstteki"), ("the middle one", "ortadaki")),
        ask("A note is on a line. Where is the next note up written?", "Bir nota çizgide. Bir üstteki nota nereye yazılır?",
            ("in the space above", "üstteki aralıkta"), ("on the next line", "sonraki çizgide"), ("two lines up", "iki çizgi yukarıda")),
        ask("How many spaces are between the five lines?", "Beş çizginin arasında kaç aralık vardır?", ("four", "dört"), ("five", "beş"), ("three", "üç"))])

lesson(("The treble clef", "Sol anahtarı"),
       ("Find G with the treble clef.", "Sol anahtarıyla sol notasını bulun."),
       ("The treble clef curls around the second line: that is G. The space above is A, the space below is F.",
        "Sol anahtarı ikinci çizgiyi sarar: o çizgi soldür. Üstündeki aralık la, altındaki aralık fa notasıdır."),
       play("treble", "4/4", "G4:h G4:h", "G4:q A4:q G4:h"), 60,
       names("treble", "G4", "A4", "F4") +
       [ask("Which line does the treble clef mark?", "Sol anahtarı hangi çizgiyi gösterir?",
            ("the second line", "ikinci çizgi"), ("the first line", "birinci çizgi"), ("the fourth line", "dördüncü çizgi"))])

lesson(("Bar lines", "Ölçü çizgileri"),
       ("See how bar lines group the beats.", "Ölçü çizgilerinin vuruşları nasıl grupladığını görün."),
       ("Bar lines cut music into bars. In 4/4 count 1 to 4 in each. A thin and a thick line together end a piece.",
        "Ölçü çizgileri müziği ölçülere böler. 4/4'lükte her ölçüde 1'den 4'e sayın. İnce ve kalın çift çizgi parçayı bitirir."),
       play("rhythm", "4/4", "x:q x:q x:q x:q", "x:h x:h", "x:w"), 70,
       [ask("What does a bar line do?", "Ölçü çizgisi ne yapar?", ("separates bars", "ölçüleri ayırır"),
            ("stops the music", "müziği bitirir"), ("makes it louder", "sesi güçlendirir")),
        ask("In 4/4, what do you count after 4 at a bar line?", "4/4'lükte ölçü çizgisinde 4'ten sonra ne sayılır?",
            ("1", "1"), ("5", "5"), ("2", "2")),
        ask("What marks the very end of a piece?", "Parçanın en sonunu ne gösterir?",
            ("a double bar, thin then thick", "biri ince biri kalın çift çizgi"), ("a single bar line", "tek ölçü çizgisi"), ("a clef", "anahtar")),
        ask("How many beats are in a 4/4 bar?", "4/4'lük bir ölçüde kaç vuruş vardır?", ("four", "dört"), ("two", "iki"), ("three", "üç"))])

# ======================================================================
stage(1, "Basics", "Temeller")

lesson(("Quarter and half notes", "Dörtlük ve ikilik"),
       ("Hold quarter and half notes for the right time.", "Dörtlük ve ikilik notaları doğru süre boyunca tutun."),
       ("A quarter note is one beat, a half note is two.", "Dörtlük nota bir vuruş, ikilik nota iki vuruştur."),
       play("rhythm", "4/4", "x:q x:q x:h", "x:h x:q x:q"), 70, values("q", "h") +
       [ask("Which is longer, a half or a quarter note?", "Hangisi daha uzundur, ikilik mi dörtlük mü?",
            ("the half note", "ikilik"), ("the quarter note", "dörtlük"), ("both the same", "ikisi aynı")),
        ask("How many quarter notes last as long as a half note?", "Bir ikilik kaç dörtlük kadar sürer?", ("two", "iki"), ("one", "bir"), ("four", "dört"))])

lesson(("Whole notes", "Birlik nota"),
       ("Hold a whole note for four beats.", "Birlik notayı dört vuruş tutun."),
       ("A whole note is an open head with no stem. It lasts four beats.",
        "Birlik notanın içi boştur ve sapı yoktur. Dört vuruş sürer."),
       play("rhythm", "4/4", "x:w", "x:h x:h", "x:w"), 70, values("w", "h", "q") +
       [ask("How many half notes fill the time of a whole note?", "Bir birlik notanın süresine kaç ikilik sığar?", ("two", "iki"), ("one", "bir"), ("four", "dört"))])

lesson(("Rests", "Suslar"),
       ("Count through silent beats.", "Sessiz vuruşları da sayın."),
       ("A rest is counted silence. On the staff a whole rest hangs under line 4; a half rest sits on line 3.",
        "Sus, sayılan sessizliktir. Dizekte birlik sus 4. çizgiden sarkar, ikilik sus 3. çizginin üstünde oturur."),
       play("treble", "4/4", "B4:q r:q B4:q r:q", "B4:h r:h", "r:w"), 70,
       [ask("What do you do on a rest?", "Susta ne yaparsınız?", ("stay silent and keep counting", "susup saymayı sürdürürüm"),
            ("stop counting", "saymayı bırakırım"), ("hold the last note", "son notayı uzatırım")),
        ask("Which rest hangs under the fourth line?", "Hangi sus dördüncü çizgiden aşağı sarkar?",
            ("whole rest", "birlik sus"), ("half rest", "ikilik sus"), ("quarter rest", "dörtlük sus")),
        ask("Which rest sits on the third line?", "Hangi sus üçüncü çizginin üstünde oturur?",
            ("half rest", "ikilik sus"), ("whole rest", "birlik sus"), ("eighth rest", "sekizlik sus")),
        ask("How many beats is a half rest in 4/4?", "4/4'lükte ikilik sus kaç vuruştur?", ("two", "iki"), ("one", "bir"), ("four", "dört"))])

lesson(("Eighth notes", "Sekizlik notalar"),
       ("Play two even notes in one beat.", "Bir vuruşa iki eşit nota sığdırın."),
       ("Two eighth notes fill one beat. Count 1 and 2 and.", "İki sekizlik bir vuruş eder. Bir ve iki ve diye sayın."),
       play("rhythm", "4/4", "x:e x:e x:q x:e x:e x:q", "x:e x:e x:e x:e x:h"), 70, values("e", "q", "h") +
       [ask("How many eighth notes fill one beat?", "Bir vuruşa kaç sekizlik sığar?", ("two", "iki"), ("one", "bir"), ("four", "dört"))])

lesson(("Treble lines", "Sol anahtarında çizgiler"),
       ("Name the five line notes.", "Beş çizgi notasını adlandırın."),
       ("From the bottom the lines are E G B D F.", "Çizgiler aşağıdan yukarı mi sol si re fa notalarıdır."),
       play("treble", "4/4", "E4:q G4:q B4:q D5:q", "F5:w"), 60, names("treble", "E4", "G4", "B4", "D5", "F5"))

lesson(("Treble spaces", "Sol anahtarında aralıklar"),
       ("Name the four space notes.", "Dört aralık notasını adlandırın."),
       ("From the bottom the spaces are F A C E.", "Aralıklar aşağıdan yukarı fa la do mi notalarıdır."),
       play("treble", "4/4", "F4:q A4:q C5:q E5:q", "E5:q C5:q A4:q F4:q"), 60, names("treble", "F4", "A4", "C5", "E5"))

lesson(("Middle C and D", "Orta do ve re"),
       ("Read the notes just below the treble staff.", "Sol anahtarında dizeğin hemen altındaki notaları okuyun."),
       ("Middle C sits on a short extra line below the staff. D sits just under the first line.",
        "Orta do dizeğin altındaki kısa ek çizgide durur. Re birinci çizginin hemen altındadır."),
       play("treble", "4/4", "C4:q D4:q E4:h", "E4:q D4:q C4:h"), 60, names("treble", "C4", "D4", "E4") +
       [ask("Where is middle C in the treble clef?", "Sol anahtarında orta do nerededir?",
            ("on a short line below the staff", "dizeğin altındaki kısa çizgide"), ("on the first line", "birinci çizgide"), ("in the first space", "birinci aralıkta"))])

lesson(("Notes above the staff", "Dizeğin üstündeki notalar"),
       ("Read the G and A above the staff.", "Dizeğin üstündeki sol ve la notalarını okuyun."),
       ("G sits just above the top line, A on the first extra line above.",
        "İnce sol en üst çizginin hemen üstünde, ince la ise üstteki ilk ek çizgidedir."),
       play("treble", "4/4", "E5:q F5:q G5:q A5:q", "A5:h G5:h"), 60, names("treble", "G5", "A5", "F5", "E5"))

lesson(("The bass clef", "Fa anahtarı"),
       ("Find F with the bass clef.", "Fa anahtarıyla fa notasını bulun."),
       ("The two dots of the bass clef sit around the fourth line. That line is F.",
        "Fa anahtarının iki noktası dördüncü çizgiyi arasına alır. O çizgi fa notasıdır."),
       play("bass", "4/4", "F3:h F3:h", "F3:q E3:q F3:h"), 60,
       names("bass", "F3", "E3", "G3") +
       [ask("Which clef is used for low sounds?", "Kalın sesler için hangi anahtar kullanılır?",
            ("bass clef", "fa anahtarı"), ("treble clef", "sol anahtarı"), NONE)])

lesson(("Bass lines", "Fa anahtarında çizgiler"),
       ("Name the five line notes in the bass clef.", "Fa anahtarında beş çizgi notasını adlandırın."),
       ("From the bottom the lines are G B D F A.", "Çizgiler aşağıdan yukarı sol si re fa la notalarıdır."),
       play("bass", "4/4", "G2:q B2:q D3:q F3:q", "A3:w"), 60, names("bass", "G2", "B2", "D3", "F3", "A3"))

lesson(("Bass spaces", "Fa anahtarında aralıklar"),
       ("Name the four space notes in the bass clef.", "Fa anahtarında dört aralık notasını adlandırın."),
       ("From the bottom the spaces are A C E G.", "Aralıklar aşağıdan yukarı la do mi sol notalarıdır."),
       play("bass", "4/4", "A2:q C3:q E3:q G3:q", "G3:q E3:q C3:q A2:q"), 60, names("bass", "A2", "C3", "E3", "G3"))

lesson(("Middle C in both clefs", "İki anahtarda orta do"),
       ("See that one note joins the two staves.", "İki dizeği birleştiren notayı görün."),
       ("Middle C is one line above the bass staff and one line below the treble staff.",
        "Orta do fa dizeğinin bir çizgi üstünde, sol dizeğinin bir çizgi altındadır."),
       play("bass", "4/4", "A3:q B3:q C4:h", "C4:q B3:q A3:h"), 60,
       names("bass", "C4", "B3") + names("treble", "C4") +
       [ask("Is the middle C of both clefs the same sound?", "İki anahtardaki orta do aynı ses mi?",
            ("yes, the same", "evet, aynı"), ("no, one is lower", "hayır, biri daha kalın"), ("no, one is higher", "hayır, biri daha ince"))])

lesson(("Time signatures", "Ölçü sayısı"),
       ("Read 4/4, 3/4 and 2/4.", "4/4, 3/4 ve 2/4 ölçü sayılarını okuyun."),
       ("The top number says how many beats are in a bar. The bottom 4 means a quarter note is one beat.",
        "Üstteki sayı ölçüde kaç vuruş olduğunu söyler. Alttaki 4, dörtlük notanın bir vuruş olduğunu gösterir."),
       play("rhythm", "3/4", "x:q x:q x:q", "x:h x:q"), 80,
       [ask("How many beats in a 3/4 bar?", "3/4'lük ölçüde kaç vuruş vardır?", ("three", "üç"), ("four", "dört"), ("two", "iki")),
        ask("How many beats in a 2/4 bar?", "2/4'lük ölçüde kaç vuruş vardır?", ("two", "iki"), ("four", "dört"), ("three", "üç")),
        ask("What does the top number tell?", "Üstteki sayı neyi söyler?", ("beats in a bar", "ölçüdeki vuruş sayısı"),
            ("the speed", "hızı"), ("the number of bars", "parçadaki ölçü adedi")),
        ask("Which bar fits 3/4?", "3/4'lüğe hangi ölçü uyar?", ("half + quarter", "ikilik + dörtlük"),
            ("two half notes", "iki ikilik"), ("one whole note", "bir birlik"))] +
       [ask("How many beats in a 4/4 bar?", "4/4 ölçü sayısı bir ölçüde kaç vuruş ister?", ("four", "dört"), ("three", "üç"), ("two", "iki"))])

lesson(("Three beats in a bar", "Üç vuruşlu ölçü"),
       ("Feel the strong first beat in 3/4.", "3/4'lükte güçlü ilk vuruşu hissedin."),
       ("Count 1 2 3 and lean a little on 1. A dotted half note lasts three beats.", "1 2 3 diye sayın, 1'e ağırlık verin. Noktalı ikilik üç vuruş sürer."),
       play("treble", "3/4", "C4:q E4:q G4:q", "C5:h G4:q", "E4:q D4:q D4:q", "C4:h."), 90,
       values("h.", "h", "q") +
       [ask("Which beat is strongest in a bar?", "Ölçüde en güçlü vuruş hangisidir?", ("the first", "birinci"), ("the second", "ikinci"), ("the third", "üçüncü"))])

lesson(("Sharps", "Diyez"),
       ("Read a sharp sign.", "Diyez işaretini okuyun."),
       ("A sharp raises a note by a half step, until the end of the bar.",
        "Diyez notayı yarım ses inceltir; etkisi ölçü sonuna kadar sürer."),
       play("treble", "4/4", "F4:q F#4:q G4:h", "C5:q C#5:q D5:h"), 60,
       names("treble", "F#4", "C#5", "G#4") +
       [ask("What does a sharp do?", "Diyez ne yapar?", ("raises by a half step", "yarım ses inceltir"),
            ("lowers by a half step", "yarım ses kalınlaştırır"), ("raises by a whole step", "bir tam ses inceltir"))])

lesson(("Flats", "Bemol"),
       ("Read a flat sign.", "Bemol işaretini okuyun."),
       ("A flat lowers a note by a half step, until the end of the bar.",
        "Bemol notayı yarım ses kalınlaştırır; etkisi ölçü sonuna kadar sürer."),
       play("treble", "4/4", "B4:q Bb4:q A4:h", "E5:q Eb5:q D5:h"), 60,
       names("treble", "Bb4", "Eb5", "Ab4") +
       [ask("What does a flat do?", "Bemol ne yapar?", ("lowers by a half step", "yarım ses kalınlaştırır"),
            ("raises by a half step", "yarım ses inceltir"), ("makes it silent", "sesi susturur"))] +
       [ask("B flat, then another B in the same bar. Is it flat too?", "Aynı ölçüde önce si bemol, sonra yine si var. O da bemol mü?", ("yes", "evet"), ("no", "hayır"), ("only if it is short", "yalnız kısaysa"))])

lesson(("Naturals", "Natürel"),
       ("Cancel a sharp or a flat.", "Diyez ya da bemolü kaldırın."),
       ("A natural brings the note back to its plain name.", "Natürel işareti notayı yalın haline döndürür."),
       play("treble", "4/4", "F#4:q F4:q G4:h", "Bb4:q B4:q C5:h"), 60,
       [ask("What does a natural do?", "Natürel ne yapar?", ("cancels a sharp or flat", "diyez ya da bemolü kaldırır"),
            ("raises a note", "notayı inceltir"), ("ends the piece", "parçayı bitirir")),
        ask("F sharp, then a natural on F in the same bar. What sounds?", "Aynı ölçüde önce fa diyez, sonra natürelli fa. Ne duyulur?",
            ("F", "fa"), ("F sharp", "fa diyez"), ("G", "sol")),
        ask("A sharp is written on F. Is a later F in the same bar sharp?", "Fa'nın önünde diyez var. Aynı ölçüdeki sonraki fa da diyez mi?",
            ("yes", "evet"), ("no", "hayır"), ("only if it is long", "yalnız uzunsa")),
        ask("Does that sharp still count after the bar line?", "Bu diyez ölçü çizgisinden sonra da geçerli mi?",
            ("no", "hayır"), ("yes", "evet"), ("only for one beat", "yalnız bir vuruş"))])

lesson(("Reading a short tune", "Kısa bir ezgi okuma"),
       ("Read names and rhythm together.", "Nota adlarını ve ritmi birlikte okuyun."),
       ("First clap the rhythm, then say the names, then do both in time.",
        "Önce ritmi çırpın, sonra adları söyleyin, sonra ikisini tempoda birleştirin."),
       play("treble", "4/4", "E4:q E4:q F4:q G4:q", "G4:q F4:q E4:q D4:q", "C4:q C4:q D4:q E4:q", "E4:q D4:q D4:h"), 70,
       names("treble", "E4", "G4", "D4", "C4"))

# ======================================================================
stage(2, "Scales and keys", "Diziler ve tonlar")

lesson(("Half and whole steps", "Yarım ve tam ses"),
       ("Tell a half step from a whole step.", "Yarım sesi tam sesten ayırın."),
       ("A half step is the next key or fret; a whole step is two half steps. E to F and B to C are half steps.",
        "Yarım ses en yakın tuş ya da perdedir; tam ses iki yarım sestir. Mi-fa ve si-do arası yarım sestir."),
       play("treble", "4/4", "E4:h F4:h", "B4:h C5:h", "C4:h D4:h"), 60,
       steps(("E4", "F4"), ("C4", "D4"), ("B4", "C5"), ("F4", "G4")))

lesson(("The C major scale", "Do majör dizisi"),
       ("Read and say the C major scale.", "Do majör dizisini okuyup söyleyin."),
       ("A major scale goes: whole, whole, half, whole, whole, whole, half.",
        "Majör dizi şöyle ilerler: tam, tam, yarım, tam, tam, tam, yarım."),
       play("treble", "4/4", *line(scale("C4", "major"))), 70,
       degrees("C4", "major", 3, 5, 7) +
       [ask("Where are the half steps of a major scale?", "Majör dizide yarım sesler nerededir?",
            ("3-4 and 7-8", "3-4 ve 7-8 arası"), ("2-3 and 5-6", "2-3 ve 5-6 arası"), ("1-2 and 4-5", "1-2 ve 4-5 arası"))])

lesson(("G major", "Sol majör"),
       ("Read the G major scale with its F sharp.", "Sol majör dizisini fa diyeziyle okuyun."),
       ("G major needs one sharp, F sharp, to keep the major pattern.",
        "Majör düzeni korumak için sol majörde tek diyez vardır: fa diyez."),
       play("treble", "4/4", *line(scale("G4", "major")), keys="1#"), 70,
       degrees("G4", "major", 3, 7, 4) + sigs(("G", "major")))

lesson(("F major", "Fa majör"),
       ("Read the F major scale with its B flat.", "Fa majör dizisini si bemolüyle okuyun."),
       ("F major needs one flat, B flat.", "Fa majörde tek bemol vardır: si bemol."),
       play("treble", "4/4", *line(scale("F4", "major")), keys="1b"), 70,
       degrees("F4", "major", 4, 3, 5) + sigs(("F", "major")))

lesson(("Key signatures", "Donanım"),
       ("Apply a key signature to the whole line.", "Donanımı bütün satıra uygulayın."),
       ("Sharps or flats written beside the clef hold for every such note in the piece.",
        "Anahtarın yanına yazılan diyez ve bemoller parçadaki o adlı bütün notalar için geçerlidir."),
       play("treble", "4/4", "G4:q A4:q B4:q C5:q", "D5:q E5:q F#5:q G5:q", keys="1#"), 70,
       sigs(("C", "major"), ("G", "major"), ("F", "major")) +
       [ask("One sharp beside the clef: which note is raised?", "Anahtarın yanında tek diyez: hangi nota incelir?",
            ("every F", "bütün fa notaları"), ("every C", "bütün do notaları"), ("only the first F", "yalnız ilk fa"))])

lesson(("D major", "Re majör"),
       ("Read the D major scale.", "Re majör dizisini okuyun."),
       ("D major has two sharps: F sharp and C sharp.", "Re majörde iki diyez vardır: fa diyez ve do diyez."),
       play("treble", "4/4", *line(scale("D4", "major")), keys="2#"), 70,
       degrees("D4", "major", 3, 7, 4) + sigs(("D", "major")))

lesson(("B flat major", "Si bemol majör"),
       ("Read the B flat major scale.", "Si bemol majör dizisini okuyun."),
       ("B flat major has two flats: B flat and E flat.", "Si bemol majörde iki bemol vardır: si bemol ve mi bemol."),
       play("treble", "4/4", *line(scale("Bb3", "major")), keys="2b"), 70,
       degrees("Bb3", "major", 4, 2, 6) + sigs(("Bb", "major")))

lesson(("Interval numbers", "Aralık sayıları"),
       ("Name an interval by counting letters.", "Nota adlarını sayarak aralığı adlandırın."),
       ("Count both notes. C to E is a third: C, D, E.", "İki notayı da sayın. Do ile mi arası üçlüdür: do, re, mi."),
       play("treble", "4/4", "C4:h E4:h", "C4:h G4:h"), 60,
       numbers(("C4", "E4"), ("C4", "G4"), ("D4", "E4"), ("E4", "A4"), ("C4", "C5")))

lesson(("Steps and skips", "Yanaşık ve atlamalı hareket"),
       ("See whether a melody moves by step or skips.", "Ezginin yanaşık mı atlamalı mı ilerlediğini görün."),
       ("Line to next space is a step. Line to next line is a skip of a third.",
        "Çizgiden hemen üstteki aralığa gitmek yanaşık harekettir. Çizgiden sonraki çizgiye gitmek üçlü atlamadır."),
       play("treble", "4/4", "C4:q D4:q E4:q F4:q", "G4:q E4:q C4:h"), 70,
       numbers(("E4", "G4"), ("G4", "A4"), ("F4", "C5"), ("D4", "B4")))

lesson(("Dotted half notes", "Noktalı ikilik"),
       ("Hold a dotted note for the right time.", "Noktalı notayı doğru süre tutun."),
       ("A dot adds half of the note's own length.", "Nokta, notaya kendi süresinin yarısını ekler."),
       play("rhythm", "3/4", "x:h.", "x:h x:q", "x:h."), 80, values("h.", "h", "w", "q"))

lesson(("Dotted quarter notes", "Noktalı dörtlük"),
       ("Count a dotted quarter with its eighth.", "Noktalı dörtlüğü ardındaki sekizlikle sayın."),
       ("A dotted quarter is one and a half beats. An eighth usually completes the second beat.",
        "Noktalı dörtlük bir buçuk vuruştur. İkinci vuruşu çoğunlukla bir sekizlik tamamlar."),
       play("rhythm", "4/4", "x:q. x:e x:h", "x:q. x:e x:q x:q"), 70, values("q.", "e", "h.", "q"))

lesson(("Ties", "Bağ"),
       ("Join two notes into one longer sound.", "İki notayı tek uzun ses yapın."),
       ("A tie joins two notes of the same pitch. Play once and hold for both.",
        "Uzatma bağı aynı sesteki iki notayı birleştirir. Bir kez çalın, ikisinin süresince tutun."),
       play("treble", "4/4", "C5:q C5:q C5:q C5:q~", "C5:h G4:h"), 70,
       [ask("How many times do you strike two tied notes?", "Uzatma bağıyla bağlı iki nota kaç kez çalınır?", ("once", "bir"), ("twice", "iki"), ("three times", "üç")),
        ask("A half tied to a quarter lasts how long?", "Dörtlüğe uzatma bağıyla bağlanan ikilik ne kadar sürer?", ("three beats", "üç vuruş"), ("two beats", "iki vuruş"), ("one beat", "bir vuruş")),
        ask("Can a tie cross a bar line?", "Uzatma bağı ölçü çizgisini aşabilir mi?", ("yes", "evet"), ("no", "hayır"), ("only in 3/4", "yalnız 3/4'lükte")),
        ask("A tie joins notes of which pitch?", "Uzatma bağı hangi notaları birleştirir?", ("the same pitch", "aynı sesteki"),
            ("any two pitches", "herhangi iki sesi"), ("an octave apart", "bir oktav uzaktaki"))])

lesson(("The pickup bar", "Eksik ölçü"),
       ("Start before the first strong beat.", "İlk güçlü vuruştan önce başlayın."),
       ("A piece may open with a short bar. Count the missing beats first.",
        "Parça kısa bir ölçüyle başlayabilir. Eksik vuruşları önceden sayın."),
       play("treble", "3/4", "G4:q", "C5:q C5:q D5:q", "E5:h E5:q", "D5:h.", pickup=True), 90,
       [ask("What is a pickup?", "Eksik ölçü nedir?", ("a short bar before the first full bar", "ilk tam ölçüden önceki kısa ölçü"),
            ("the last bar", "son ölçü"), ("an extra long bar", "fazladan uzun bir ölçü")),
        ask("3/4 with a one-beat pickup: which count does it start on?", "3/4'lükte tek vuruşluk eksik ölçü hangi sayıda başlar?",
            ("3", "3"), ("1", "1"), ("2", "2")),
        ask("4/4 with a one-beat pickup: which count does it start on?", "4/4'lükte tek vuruşluk eksik ölçü hangi sayıda başlar?",
            ("4", "4"), ("1", "1"), ("2", "2")),
        ask("Where does the strong beat fall after a pickup?", "Eksik ölçüden sonra güçlü vuruş nereye düşer?",
            ("first note of the next bar", "sonraki ölçünün ilk notasına"), ("on the pickup note", "eksik ölçünün notasına"), ("at the end", "en sona"))])

lesson(("Ledger lines", "Ek çizgiler"),
       ("Read low and high notes outside the staff.", "Dizeğin dışındaki kalın ve ince notaları okuyun."),
       ("Short extra lines carry the staff further up or down.", "Kısa ek çizgiler dizeği yukarı ve aşağı uzatır."),
       play("treble", "4/4", "A3:q B3:q C4:h", "A5:q B5:q C6:h"), 60,
       names("treble", "A3", "B3", "B5", "C6"))

lesson(("Low bass notes", "Kalın fa anahtarı notaları"),
       ("Read E2 and F2 below the bass staff.", "Fa dizeğinin altındaki mi ve fa notalarını okuyun."),
       ("F sits just under the bottom line, E on the first extra line below.",
        "Fa en alt çizginin hemen altında, mi alttaki ilk ek çizgidedir."),
       play("bass", "4/4", "G2:q F2:q E2:h", "E2:q F2:q G2:h"), 60,
       names("bass", "E2", "F2", "G2", "D3"))

lesson(("Dynamics", "Gürlük işaretleri"),
       ("Read how loud to play.", "Ne kadar güçlü çalınacağını okuyun."),
       ("p means soft, f means loud, m means medium. A widening hairpin < means get louder.", "p hafif, f güçlü, m orta demektir. Açılan çatal < giderek güçlen demektir."),
       play("treble", "4/4", "C4:q E4:q G4:h", "G4:q E4:q C4:h", marks="1:p; 1:< hairpin; 2:f"), 70,
       [ask("What does p mean?", "p ne demektir?", ("soft", "hafif"), ("strong", "güçlü"), ("fast", "hızlı")),
        ask("What does f mean?", "f ne demektir?", ("loud", "güçlü"), ("soft", "hafif"), ("slow", "yavaş")),
        ask("Which is louder?", "Hangisi daha güçlüdür?", ("f", "f"), ("mf", "mf"), ("mp", "mp")),
        ask("What does a widening hairpin mean?", "Açılan çatal işareti ne demektir?", ("get louder", "giderek güçlen"),
            ("get softer", "giderek hafifle"), ("get faster", "giderek hızlan"))] +
       [ask("Which is louder, mf or mp?", "mf mi, mp mi daha güçlüdür?", ("mf", "mf"), ("mp", "mp"), ("both the same", "ikisi aynı"))])

lesson(("Repeat signs", "Tekrar işaretleri"),
       ("Follow repeat signs and two endings.", "Tekrar işaretlerini ve iki dolabı izleyin."),
       ("Dots by a double bar send you back, to the start if no opening sign. Brackets 1 and 2 are two endings.",
        "Noktalı çift çizgi geri gönderir; açılış işareti yoksa en başa dönülür. 1 ve 2 numaralı ayraçlar iki dolaptır."),
       play("treble", "4/4", "C4:q D4:q E4:q F4:q", "G4:h D4:h", "C4:w",
            marks="2:first ending; 2:repeat back; 3:second ending"), 70,
       [ask("What does a repeat sign ask?", "Tekrar işareti ne ister?", ("play the part again", "bölümü yeniden çal"),
            ("stop here", "burada dur"), ("play slower", "yavaş çal")),
        ask("With no opening repeat sign, where do you return?", "Başta açılış tekrar işareti yoksa nereye dönülür?",
            ("to the beginning", "en başa"), ("to the previous bar", "önceki ölçüye"), ("to the end", "en sona")),
        ask("On the second time, which ending do you play?", "İkinci seferde hangi dolap çalınır?", ("ending 2", "2. dolap"), ("ending 1", "1. dolap"), ("both", "ikisi de")),
        ask("What do you skip on the second time?", "İkinci seferde ne atlanır?", ("ending 1", "1. dolap"), ("ending 2", "2. dolap"), ("the first bar", "ilk ölçü"))])

lesson(("Tempo words", "Tempo sözcükleri"),
       ("Know the common tempo words.", "Sık kullanılan tempo sözcüklerini tanıyın."),
       ("Adagio is slow, Andante walks, Allegro is quick. rit. means slow down gradually.", "Adagio yavaş, Andante yürür gibi, Allegro hızlıdır. rit. giderek yavaşla demektir."),
       play("treble", "4/4", "C5:q B4:q A4:q G4:q", "F4:q E4:q D4:q C4:q", marks="1:Andante; 2:rit."), 80,
       [ask("Which word means slow?", "Hangi sözcük yavaş demektir?", ("Adagio", "Adagio"), ("Allegro", "Allegro"), ("Presto", "Presto")),
        ask("Which word means quick?", "Hangi sözcük hızlı demektir?", ("Allegro", "Allegro"), ("Adagio", "Adagio"), ("Largo", "Largo")),
        ask("What does Andante suggest?", "Andante neyi anlatır?", ("a walking pace", "yürüme hızını"), ("as fast as possible", "olabildiğince hızlı"), ("no pulse", "vuruşsuzluk")),
        ask("What does ritardando (rit.) ask?", "Ritardando (rit.) ne ister?", ("slow down gradually", "giderek yavaşla"),
            ("speed up", "hızlan"), ("get louder", "güçlen"))])

# ======================================================================
stage(3, "Intervals and chords", "Aralıklar ve akorlar")

lesson(("Major and minor seconds", "Büyük ve küçük ikili"),
       ("Tell the two seconds apart.", "İki ikiliyi birbirinden ayırın."),
       ("A minor second is one half step, a major second is two.",
        "Küçük ikili bir yarım ses, büyük ikili iki yarım sestir."),
       play("treble", "4/4", "E4:h F4:h", "E4:h F#4:h"), 60,
       intervals(("E4", "m2"), ("E4", "M2"), ("A4", "M2"), ("A4", "m2"), pool=["m2", "M2"]))

lesson(("Major and minor thirds", "Büyük ve küçük üçlü"),
       ("Tell the two thirds apart.", "İki üçlüyü birbirinden ayırın."),
       ("A major third is four half steps, a minor third is three.",
        "Büyük üçlü dört, küçük üçlü üç yarım sestir."),
       play("treble", "4/4", "C4:h E4:h", "C4:h Eb4:h"), 60,
       intervals(("C4", "M3"), ("D4", "m3"), ("G4", "M3"), ("E4", "m3"), pool=["M2", "m3", "M3", "P4"]))

lesson(("Fourths and fifths", "Dörtlü ve beşli"),
       ("Name perfect fourths and fifths.", "Tam dörtlü ve tam beşliyi adlandırın."),
       ("A perfect fourth is five half steps, a perfect fifth is seven.",
        "Tam dörtlü beş, tam beşli yedi yarım sestir."),
       play("treble", "4/4", "C4:h F4:h", "C4:h G4:h"), 60,
       intervals(("C4", "P4"), ("C4", "P5"), ("A3", "P5"), ("G4", "P4"), pool=["M3", "P4", "P5", "M6"]))

lesson(("The tritone", "Üç tam ses"),
       ("See the augmented fourth and diminished fifth.", "Artık dörtlüyü ve eksik beşliyi tanıyın."),
       ("F to B is an augmented fourth, B to F a diminished fifth. Both are six half steps.",
        "Fa ile si artık dörtlü, si ile fa eksik beşlidir. İkisi de altı yarım sestir."),
       play("treble", "4/4", "F4:h B4:h", "B4:h F5:h"), 60,
       intervals(("F4", "A4"), ("B4", "d5"), ("C4", "A4"), ("E4", "d5"), pool=["P4", "A4", "d5", "P5"]))

lesson(("Sixths and sevenths", "Altılı ve yedili"),
       ("Name sixths and sevenths.", "Altılı ve yedilileri adlandırın."),
       ("Sixths are 8 (minor) or 9 (major) half steps. Sevenths are 10 (minor) or 11 (major).",
        "Altılı 8 (küçük) ya da 9 (büyük), yedili 10 (küçük) ya da 11 (büyük) yarım sestir."),
       play("treble", "4/4", "C4:h A4:h", "C4:h Bb4:h"), 60,
       intervals(("C4", "M6"), ("E4", "m6"), ("D4", "m7"), ("C4", "M7"), pool=["m6", "M6", "m7", "M7"]))

lesson(("A minor", "La minör"),
       ("Read the natural A minor scale.", "Doğal la minör dizisini okuyun."),
       ("A minor uses the same notes as C major but starts on A.", "La minör, do majörle aynı sesleri kullanır ama la'dan başlar."),
       play("treble", "4/4", *line(scale("A3", "natural"))), 70,
       degrees("A3", "natural", 3, 6, 7) +
       [ask("Which major key shares the notes of A minor?", "La minörle aynı sesleri paylaşan majör ton hangisi?",
            ("C major", "do majör"), ("A major", "la majör"), ("G major", "sol majör"))])

lesson(("Harmonic and melodic minor", "Armonik ve melodik minör"),
       ("See which notes the two minor forms raise.", "İki minör biçiminin hangi sesleri yükselttiğini görün."),
       ("Harmonic minor raises the 7th. Melodic minor raises the 6th and 7th going up.",
        "Armonik minör 7. sesi yükseltir. Melodik minör çıkarken 6. ve 7. sesi yükseltir."),
       play("treble", "4/4", *line(scale("A3", "harmonic")), *line(scale("A3", "melodic"))), 70,
       degrees("A3", "harmonic", 7, 6) + degrees("A3", "melodic", 6, 7))

lesson(("Relative keys", "İlgili tonlar"),
       ("Find the minor key of a signature.", "Bir donanımın minör tonunu bulun."),
       ("The relative minor starts on the 6th note of the major scale.",
        "İlgili minör, majör dizinin 6. sesinden başlar."),
       play("treble", "4/4", *line(scale("E4", "natural")), keys="1#"), 70,
       sigs(("E", "natural"), ("D", "natural"), ("B", "natural"), ("G", "natural")) +
       [ask("Which minor key has one sharp?", "Hangi minör tonda tek diyez vardır?", ("E minor", "mi minör"), ("D minor", "re minör"), ("B minor", "si minör"))])

lesson(("A and E major", "La majör ve mi majör"),
       ("Read keys with three and four sharps.", "Üç ve dört diyezli tonları okuyun."),
       ("Sharps arrive in this order: F, C, G, D.", "Diyezler şu sırayla gelir: fa, do, sol, re."),
       play("treble", "4/4", *line(scale("A3", "major")), *line(scale("E4", "major")), keys="3# 3# 4# 4#"), 70,
       sigs(("A", "major"), ("E", "major")) + degrees("A3", "major", 7) + degrees("E4", "major", 3))

lesson(("E flat and A flat major", "Mi bemol ve la bemol majör"),
       ("Read keys with three and four flats.", "Üç ve dört bemollü tonları okuyun."),
       ("Flats arrive in this order: B, E, A, D.", "Bemoller şu sırayla gelir: si, mi, la, re."),
       play("treble", "4/4", *line(scale("Eb4", "major")), *line(scale("Ab3", "major")), keys="3b 3b 4b 4b"), 70,
       sigs(("Eb", "major"), ("Ab", "major")) + degrees("Eb4", "major", 4) + degrees("Ab3", "major", 2))

lesson(("Major chords", "Majör akor"),
       ("Build a major chord.", "Majör akor kurun."),
       ("A triad has a root, third and fifth. Major: a major third and perfect fifth. Minor: a minor third.",
        "Üç sesli akorda kök, üçlü ve beşli vardır. Majörde büyük üçlü ve tam beşli bulunur; minörde üçlü küçüktür."),
       play("treble", "4/4", *stacked(("C4", "maj"), ("F4", "maj"), ("G4", "maj"))), 60,
       chords(("C4", "maj"), ("G4", "maj"), ("D4", "min"), ("F4", "maj"), pool=["maj", "min"]))

lesson(("Minor chords", "Minör akor"),
       ("Build a minor chord.", "Minör akor kurun."),
       ("A minor triad has a minor third on the root and a perfect fifth.",
        "Minör akorda kökün üstünde küçük üçlü ve tam beşli bulunur."),
       play("treble", "4/4", *stacked(("A3", "min"), ("D4", "min"), ("E4", "min"))), 60,
       chords(("A3", "min"), ("E4", "min"), ("C4", "maj"), ("G4", "min"), pool=["maj", "min"]))

lesson(("Diminished and augmented", "Eksik ve artık akor"),
       ("Learn the other two triads.", "Üç sesli akorun öteki iki türünü tanıyın."),
       ("Diminished: two minor thirds. Augmented: two major thirds.",
        "Eksik akor iki küçük üçlüden, artık akor iki büyük üçlüden oluşur."),
       play("treble", "4/4", *stacked(("B3", "dim"), ("C4", "aug"))), 60,
       chords(("B3", "dim"), ("C4", "aug"), ("D4", "dim"), ("F4", "aug")))

lesson(("Sixteenth notes", "Onaltılık notalar"),
       ("Fit four notes into one beat.", "Bir vuruşa dört nota sığdırın."),
       ("Four sixteenths make one beat. Count 1 e and a.", "Dört onaltılık bir vuruş eder. Her vuruşu dörde bölerek sayın."),
       play("rhythm", "2/4", "x:s x:s x:s x:s x:q", "x:e x:s x:s x:q", "x:s x:s x:e x:q"), 60, values("s", "e", "q") +
       [ask("How many sixteenth notes fill one beat?", "Bir vuruşa kaç onaltılık sığar?", ("four", "dört"), ("two", "iki"), ("three", "üç"))])

lesson(("Six eight time", "6/8'lik ölçü"),
       ("Count 6/8 in two big beats.", "6/8'liği iki büyük vuruşla sayın."),
       ("There are six eighths in a bar, felt as two groups of three.",
        "Ölçüde altı sekizlik vardır; üçerli iki grup olarak hissedilir."),
       play("rhythm", "6/8", "x:e x:e x:e x:e x:e x:e", "x:q. x:q.", "x:q x:e x:q x:e"), 60,
       [ask("How many eighth notes fill a 6/8 bar?", "6/8'lik ölçüye kaç sekizlik sığar?", ("six", "altı"), ("four", "dört"), ("eight", "sekiz")),
        ask("How many big beats do you feel in 6/8?", "6/8'likte kaç büyük vuruş hissedilir?", ("two", "iki"), ("three", "üç"), ("six", "altı")),
        ask("Which note is one big beat in 6/8?", "6/8'likte bir büyük vuruş hangi notadır?", ("dotted quarter", "noktalı dörtlük"),
            ("quarter", "dörtlük"), ("half", "ikilik")),
        ask("How are the eighths grouped in 6/8?", "6/8'likte sekizlikler nasıl gruplanır?", ("3 + 3", "3 + 3"), ("2 + 2 + 2", "2 + 2 + 2"), ("4 + 2", "4 + 2"))])

lesson(("Chord symbols", "Akor simgeleri"),
       ("Read C, Am and other chord symbols.", "C, Am gibi akor simgelerini okuyun."),
       ("A letter alone means a major chord; a small m means minor. The letter is the root.",
        "Tek harf majör akordur; küçük m minör demektir. Harf, akorun kökünü gösterir."),
       play("treble", "4/4", *stacked(("C4", "maj"), ("A3", "min"), ("F4", "maj"), ("G4", "maj")), marks="1:C; 2:Am; 3:F; 4:G"), 70,
       [ask("What is Am?", "Am nedir?", ("A minor chord", "la minör akoru"), ("A major chord", "la majör akoru"), ("E minor chord", "mi minör akoru")),
        ask("What is G?", "G nedir?", ("G major chord", "sol majör akoru"), ("G minor chord", "sol minör akoru"), ("C major chord", "do majör akoru")),
        ask("What is Dm?", "Dm nedir?", ("D minor chord", "re minör akoru"), ("D major chord", "re majör akoru"), ("B minor chord", "si minör akoru")),
        ask("What is the root of F?", "F akorunun kökü nedir?", ("F", "fa"), ("A", "la"), ("C", "do"))])

lesson(("Chords in C major", "Do majörde akorlar"),
       ("Find the chord on each step of C major.", "Do majörün her basamağındaki akoru bulun."),
       ("Build thirds on each note of the scale. C, F and G come out major.",
        "Dizinin her sesine üçlüler ekleyin. Do, fa ve sol akorları majör çıkar."),
       play("treble", "4/4", *stacked(("C4", "maj"), ("D4", "min"), ("E4", "min"), ("F4", "maj"), ("G4", "maj"), ("A4", "min"), ("B4", "dim"))), 60,
       chords(("D4", "min"), ("F4", "maj"), ("B3", "dim"), ("E4", "min"), pool=["maj", "min", "dim"]))

lesson(("Accent and articulation", "Vurgu ve çalış biçimi"),
       ("Read staccato, legato and accents.", "Staccato, legato ve vurguyu okuyun."),
       ("A dot means short, a slur means smooth, > means accent, a fermata means hold longer.",
        "Nokta kısa, eğri bağ bağlı ve akıcı, > vurgulu çal demektir. Puandorg, yazılandan uzun tut demektir."),
       play("treble", "4/4", "C4:q C4:q E4:q E4:q", "G4:h C5:h", marks="1:staccato; 1:accent on the first note; 2:slur; 2:fermata on the last note"), 80,
       [ask("A dot above a note head means?", "Nota başının üstündeki nokta ne demektir?", ("short and detached", "kısa ve ayrık"),
            ("longer by half", "yarısı kadar uzun"), ("louder", "daha güçlü")),
        ask("What does legato mean?", "Legato ne demektir?", ("smooth and joined", "bağlı ve akıcı"), ("short", "kısa"), ("very loud", "çok güçlü")),
        ask("What does > above a note mean?", "Notanın üstündeki > ne demektir?", ("accent it", "vurgula"), ("hold it", "uzat"), ("skip it", "atla")),
        ask("What does a fermata ask?", "Puandorg ne ister?", ("hold longer than written", "yazılandan uzun tut"),
            ("play shorter", "kısa çal"), ("repeat the note", "notayı yinele"))])

# ======================================================================
stage(4, "Harmony and form", "Armoni ve biçim")

lesson(("First inversion", "Birinci çevrim"),
       ("Find the root when the third is lowest.", "Üçlü en alttayken kökü bulun."),
       ("In first inversion the third is lowest; the chord keeps its root and name. C/E: C chord, E lowest.",
        "Birinci çevrimde üçlü en alttadır; kök ve ad değişmez. C/E, altında mi olan do akorudur."),
       play("treble", "4/4", [["C4:w", "E4:w", "G4:w"]], [["E4:w", "G4:w", "C5:w"]]), 60,
       [ask("E G C from the bottom: which chord is it?", "Alttan mi sol do: bu hangi akor?", ("C major", "do majör"), ("E minor", "mi minör"), ("G major", "sol majör")),
        ask("A C F from the bottom: which chord is it?", "Alttan la do fa: bu hangi akor?", ("F major", "fa majör"), ("A minor", "la minör"), ("C major", "do majör")),
        ask("Which chord tone is lowest in first inversion?", "Birinci çevrimde en altta akorun hangi sesi vardır?",
            ("the third", "üçlü"), ("the root", "kök"), ("the fifth", "beşli")),
        ask("What does C/E mean?", "C/E ne demektir?", ("C chord with E at the bottom", "altta mi olan do akoru"),
            ("C chord, then E chord", "önce do, sonra mi akoru"), ("E chord with C at the bottom", "altta do olan mi akoru"))])

lesson(("Second inversion", "İkinci çevrim"),
       ("Find the root when the fifth is lowest.", "Beşli en alttayken kökü bulun."),
       ("In second inversion the fifth is lowest. G/D is a G chord with D at the bottom.", "İkinci çevrimde beşli en alttadır. G/D, altında re olan sol akorudur."),
       play("treble", "4/4", [["G4:w", "C5:w", "E5:w"]], [["D4:w", "G4:w", "B4:w"]]), 60,
       [ask("G C E from the bottom: which chord is it?", "Alttan sol do mi: bu hangi akor?", ("C major", "do majör"), ("G major", "sol majör"), ("E minor", "mi minör")),
        ask("E A C from the bottom: which chord is it?", "Alttan mi la do: bu hangi akor?", ("A minor", "la minör"), ("C major", "do majör"), ("E major", "mi majör")),
        ask("Which chord tone is lowest in second inversion?", "İkinci çevrimde en altta akorun hangi sesi vardır?",
            ("the fifth", "beşli"), ("the third", "üçlü"), ("the root", "kök")),
        ask("What does G/D mean?", "G/D ne demektir?", ("G chord with D at the bottom", "altta re olan sol akoru"),
            ("D chord with G at the bottom", "altta sol olan re akoru"), ("G chord, then D chord", "önce sol, sonra re akoru"))])

lesson(("The dominant seventh", "Dominant yedili"),
       ("Read a seventh chord such as G7.", "G7 gibi yedili akoru okuyun."),
       ("G7 is G B D F: a major triad with a minor seventh on top.",
        "G7 sol si re fa seslerinden oluşur: majör akorun üstüne küçük yedili eklenir."),
       play("treble", "4/4", *stacked(("G3", "dom7"), ("C4", "maj")), marks="1:G7; 2:C"), 60,
       chords(("G3", "dom7"), ("D4", "dom7"), ("C4", "dom7"), ("A3", "dom7"), pool=["maj7", "dom7", "min7", "hdim7"]))

lesson(("Major and minor sevenths", "Majör ve minör yedili akorlar"),
       ("Tell Cmaj7, C7 and Cm7 apart.", "Cmaj7, C7 ve Cm7 akorlarını ayırın."),
       ("maj7 and 7 stand on a major triad, m7 on a minor one. Only maj7 has a major seventh.",
        "maj7 ve 7 majör akora, m7 minör akora dayanır. Büyük yedili yalnız maj7'de vardır."),
       play("treble", "4/4", *stacked(("C4", "maj7"), ("C4", "dom7"), ("C4", "min7")), marks="1:Cmaj7; 2:C7; 3:Cm7"), 60,
       chords(("C4", "maj7"), ("D4", "min7"), ("F4", "maj7"), ("A3", "min7"), pool=["maj7", "dom7", "min7", "hdim7"]))

lesson(("Diminished sevenths", "Eksik yedili akorlar"),
       ("See the two diminished seventh chords.", "İki eksik yedili akor türünü görün."),
       ("Both stand on a diminished triad. Half-diminished adds a minor seventh, diminished seventh a smaller one.",
        "İkisi de eksik akora dayanır: yarı eksiğe küçük, eksik yedili akora yarım ses daha dar bir yedili eklenir."),
       play("treble", "4/4", *stacked(("B3", "hdim7"), ("B3", "dim7"))), 60,
       chords(("B3", "hdim7"), ("B3", "dim7"), ("C#4", "dim7"), ("E4", "hdim7"), pool=["dom7", "min7", "hdim7", "dim7"]))

lesson(("Roman numerals", "Romen rakamları"),
       ("Name chords by their step in the key.", "Akorları tondaki basamağıyla adlandırın."),
       ("I is the chord on the first note. Capitals are major, small letters minor.",
        "I, birinci sesteki akordur. Büyük rakam majör, küçük rakam minör demektir."),
       play("treble", "4/4", *stacked(("C4", "maj"), ("F4", "maj"), ("G4", "maj"), ("A4", "min")), marks="1:I; 2:IV; 3:V; 4:vi"), 70,
       [ask("In C major, which chord is V?", "Do majörde V hangi akordur?", ("G", "sol majör"), ("F", "fa majör"), ("A minor", "la minör")),
        ask("In C major, which chord is vi?", "Do majörde vi hangi akordur?", ("A minor", "la minör"), ("E minor", "mi minör"), ("D minor", "re minör")),
        ask("In G major, which chord is IV?", "Sol majörde IV hangi akordur?", ("C", "do majör"), ("D", "re majör"), ("A minor", "la minör")),
        ask("In D major, which chord is ii?", "Re majörde ii hangi akordur?", ("E minor", "mi minör"), ("G", "sol majör"), ("B minor", "si minör"))])

lesson(("I IV V", "I IV V"),
       ("Find the three main chords of a key.", "Bir tonun üç ana akorunu bulun."),
       ("I, IV and V carry many songs. Find them by counting the scale.",
        "I, IV ve V pek çok şarkıyı taşır. Diziyi sayarak bulun."),
       play("treble", "4/4", *stacked(("G3", "maj"), ("C4", "maj"), ("D4", "maj"), ("G3", "maj")), marks="1:I; 2:IV; 3:V; 4:I"), 80,
       [ask("What are I IV V in G major?", "Sol majörde I IV V nedir?", ("G C D", "sol do re"), ("G A B", "sol la si"), ("G B D", "sol si re")),
        ask("What are I IV V in D major?", "Re majörde I IV V nedir?", ("D G A", "re sol la"), ("D E F#", "re mi fa diyez"), ("D A B", "re la si")),
        ask("What are I IV V in F major?", "Fa majörde I IV V nedir?", ("F Bb C", "fa si bemol do"), ("F B C", "fa si do"), ("F A C", "fa la do")),
        ask("What are I IV V in A major?", "La majörde I IV V nedir?", ("A D E", "la re mi"), ("A C E", "la do mi"), ("A B C#", "la si do diyez"))])

lesson(("Cadences", "Kadanslar"),
       ("Recognise how a phrase ends.", "Bir cümlenin nasıl bittiğini tanıyın."),
       ("V-I is an authentic cadence, ending on V a half one, IV-I plagal, V-vi deceptive.",
        "V-I tam kadans, V'te kalmak yarım kadans, IV-I plagal kadans, V-vi kırık kadanstır."),
       play("treble", "4/4", *stacked(("G4", "maj"), ("C4", "maj"), ("F4", "maj"), ("C4", "maj")), marks="1:V; 2:I; 3:IV; 4:I"), 60,
       [ask("Which pair is an authentic cadence?", "Tam kadans hangisidir?", ("V - I", "V - I"), ("IV - I", "IV - I"), ("I - V", "I - V")),
        ask("A phrase stops on V. What is it called?", "Cümle V'te kalıyor. Buna ne denir?", ("half cadence", "yarım kadans"),
            ("authentic cadence", "tam kadans"), ("plagal cadence", "plagal kadans")),
        ask("IV to I is called?", "IV - I'e ne denir?", ("plagal cadence", "plagal kadans"), ("half cadence", "yarım kadans"), ("deceptive cadence", "kırık kadans")),
        ask("V to vi is called?", "V - vi'ya ne denir?", ("deceptive cadence", "kırık kadans"), ("plagal cadence", "plagal kadans"), ("authentic cadence", "tam kadans"))])

lesson(("Common progressions", "Yaygın akor dizileri"),
       ("Read a four-chord progression.", "Dört akorluk bir diziyi okuyun."),
       ("I V vi IV is heard in many songs. Read it in several keys.",
        "I V vi IV pek çok şarkıda duyulur. Onu birkaç tonda okuyun."),
       play("treble", "4/4", *stacked(("C4", "maj"), ("G3", "maj"), ("A3", "min"), ("F3", "maj")), marks="1:C; 2:G; 3:Am; 4:F"), 90,
       [ask("I V vi IV in C major is?", "Do majörde I V vi IV nedir?", ("C G Am F", "do - sol - la minör - fa"), ("C F Am G", "do - fa - la minör - sol"), ("C G Em F", "do - sol - mi minör - fa")),
        ask("I V vi IV in G major is?", "Sol majörde I V vi IV nedir?", ("G D Em C", "sol - re - mi minör - do"), ("G C Em D", "sol - do - mi minör - re"), ("G D Bm C", "sol - re - si minör - do")),
        ask("I V vi IV in D major is?", "Re majörde I V vi IV nedir?", ("D A Bm G", "re - la - si minör - sol"), ("D G Bm A", "re - sol - si minör - la"), ("D A F#m G", "re - la - fa diyez minör - sol")),
        ask("ii V I in C major is?", "Do majörde ii V I nedir?", ("Dm G C", "re minör - sol - do"), ("Em G C", "mi minör - sol - do"), ("Dm F C", "re minör - fa - do"))])

lesson(("The circle of fifths", "Beşliler çemberi"),
       ("Use fifths to find the next key signature.", "Sıradaki donanımı beşlilerle bulun."),
       ("Starting from C, each fifth up adds a sharp and each fifth down adds a flat.",
        "Do'dan başlayarak her beşli yukarı bir diyez, her beşli aşağı bir bemol ekler."),
       play("treble", "4/4", "C4:h G4:h", "D4:h A4:h", "E4:h B4:h"), 60,
       [ask("A fifth above C is?", "Do'nun beşli yukarısı nedir?", ("G", "sol"), ("F", "fa"), ("A", "la")),
        ask("A fifth above D is?", "Re'nin beşli yukarısı nedir?", ("A", "la"), ("G", "sol"), ("B", "si"))] +
       sigs(("A", "major"), ("Eb", "major"), ("E", "major")) +
       [ask("A fifth below C is?", "Do'nun beşli aşağısı nedir?", ("F", "fa"), ("G", "sol"), ("E", "mi"))])

lesson(("Syncopation", "Senkop"),
       ("Stress the notes between the beats.", "Vuruş aralarındaki notaları vurgulayın."),
       ("Syncopation puts a long or stressed note off the beat. Keep the beat in your foot.",
        "Senkop, uzun ya da vurgulu notayı vuruşun dışına koyar. Vuruşu ayağınızla sürdürün."),
       play("rhythm", "4/4", "x:e x:q x:e x:h", "x:e x:q x:q x:q x:e", "x:q x:e x:q x:e x:q"), 70,
       [ask("What is syncopation?", "Senkop nedir?", ("stress off the beat", "vurgunun vuruş dışına gelmesi"),
            ("a very slow tempo", "çok yavaş tempo"), ("a long rest", "uzun bir sus")),
        ask("In eighth, quarter, eighth: where does the quarter start?", "Sekizlik, dörtlük, sekizlik: dörtlük nerede başlar?",
            ("on the and", "1'den sonraki 've'de"), ("on beat 1", "1. vuruşta"), ("on beat 2", "2. vuruşta"))] + values("e", "q."))

lesson(("Triplets", "Üçleme"),
       ("Fit three even notes into one beat.", "Bir vuruşa üç eşit nota sığdırın."),
       ("A 3 over a group means three notes in the time of two.", "Grubun üstündeki 3, iki notalık sürede üç nota demektir."),
       play("rhythm", "2/4", "x:et x:et x:et x:q", "x:e x:e x:et x:et x:et", "x:et x:et x:et x:q"), 60,
       [ask("How many notes does an eighth triplet put in one beat?", "Sekizlik üçleme bir vuruşa kaç nota koyar?", ("three", "üç"), ("two", "iki"), ("four", "dört")),
        ask("Three eighth-triplet notes last as long as how many plain eighths?", "Üç üçleme sekizliği kaç düz sekizlik kadar sürer?", ("two", "iki"), ("three", "üç"), ("one", "bir")),
        ask("How are triplet notes spaced?", "Üçlemedeki notalar nasıl aralanır?", ("evenly", "eşit"), ("long then short", "uzun-kısa"), ("short then long", "kısa-uzun")),
        ask("Which number marks a triplet?", "Üçlemeyi hangi sayı gösterir?", ("3", "3"), ("2", "2"), ("6", "6"))])

lesson(("Jumps in the form", "Biçimde atlamalar"),
       ("Follow D.C., D.S., Coda and Fine.", "D.C., D.S., Coda ve Fine işaretlerini izleyin."),
       ("D.C. goes to the start, D.S. to the sign. Fine ends; To Coda jumps to the coda.",
        "D.C. başa, D.S. işarete döner. Fine bitirir; To Coda, coda bölümüne atlamanızı ister."),
       play("treble", "4/4", "C4:q E4:q G4:q E4:q", "D4:h C4:h", "G4:h B4:h", "D5:w",
            marks="1:segno; 2:To Coda; 3:D.S. al Coda; 4:coda sign"), 80,
       [ask("What does D.C. mean?", "D.C. ne demektir?", ("go back to the beginning", "başa dön"), ("go to the sign", "işarete dön"), ("stop", "dur")),
        ask("What does D.S. mean?", "D.S. ne demektir?", ("go back to the sign", "işarete dön"), ("go to the start", "başa dön"), ("slow down", "yavaşla")),
        ask("What does Fine mark?", "Fine neyi gösterir?", ("the end", "bitişi"), ("the loudest part", "en güçlü yeri"), ("the start", "başlangıcı")),
        ask("What is a coda?", "Coda nedir?", ("a closing section", "bitiş bölümü"), ("an opening section", "giriş bölümü"), ("a rest", "bir sus"))] +
       [ask("What does To Coda ask?", "To Coda ne ister?", ("jump to the coda", "coda bölümüne atla"), ("go back to the sign", "işarete dön"), ("end here", "burada bitir"))])

lesson(("Song form", "Şarkı biçimi"),
       ("Label the parts of a song.", "Şarkının bölümlerini harfle adlandırın."),
       ("Same music gets the same letter. AABA: two A parts, a contrast, then A again.",
        "Aynı müzik aynı harfi alır. AABA: iki A, bir karşıt bölüm, sonra yine A."),
       play("treble", "4/4", "C4:q D4:q E4:h", "C4:q D4:q E4:h", "F4:q G4:q A4:h", "C4:q D4:q E4:h", marks="1:A; 2:A; 3:B; 4:A"), 90,
       [ask("What is the B part in AABA?", "AABA'da B bölümü nedir?", ("the contrasting part", "karşıt bölüm"), ("the ending", "bitiş"), ("a repeat of A", "A'nın tekrarı")),
        ask("Verse, verse, new part, verse: which form?", "Kıta, kıta, yeni bölüm, kıta: hangi biçim?", ("AABA", "AABA"), ("ABAB", "ABAB"), ("ABC", "ABC")),
        ask("Two parts that take turns are written?", "Dönüşümlü iki bölüm nasıl yazılır?", ("ABAB", "ABAB"), ("AAAA", "AAAA"), ("AABB", "AABB")),
        ask("What do two parts with the same letter share?", "Aynı harfli iki bölümün ortak yanı nedir?", ("the music", "müziği"), ("only the words", "yalnız sözleri"), ("only the length", "yalnız uzunluğu"))])

lesson(("Transposing", "Aktarım"),
       ("Move a tune to another key.", "Bir ezgiyi başka tona taşıyın."),
       ("Move every note by the same interval and use the new key signature. Transposing instruments are not covered.",
        "Her notayı aynı aralık kadar taşıyın ve yeni donanımı kullanın. Aktarımlı çalgılar bu kursta anlatılmaz."),
       play("treble", "4/4", "C4:q D4:q E4:q C4:q", "D4:q E4:q F#4:q D4:q", keys="0 2#"), 70,
       [ask("C D E moved up a whole step is?", "Do re mi bir tam ses yukarı taşınınca ne olur?", ("D E F#", "re mi fa diyez"), ("D E F", "re mi fa"), ("E F G", "mi fa sol")),
        ask("G A B moved down a fifth is?", "Sol la si beşli aşağı taşınınca ne olur?", ("C D E", "do re mi"), ("D E F#", "re mi fa diyez"), ("B C D", "si do re")),
        ask("What stays the same after transposing?", "Aktarımdan sonra ne aynı kalır?", ("the intervals", "aralıklar"), ("the note names", "nota adları"), ("the key", "ton")),
        ask("From C major up to F major, how far does each note move?", "Do majörden yukarıdaki fa majöre her nota ne kadar taşınır?",
            ("a perfect fourth", "tam dörtlü"), ("a perfect fifth", "tam beşli"), ("a major third", "büyük üçlü"))])

lesson(("Lead sheets", "Akorlu ezgi sayfası"),
       ("Read melody and chord symbols together.", "Ezgiyi ve akor simgelerini birlikte okuyun."),
       ("A lead sheet shows a melody with chord symbols above. Each symbol holds until the next one.",
        "Akorlu ezgi sayfasında ezginin üstünde akor simgeleri bulunur. Her simge sonrakine kadar geçerlidir."),
       play("treble", "4/4", "E4:q G4:q C5:h", "F4:q A4:q C5:h", "D4:q G4:q B4:h", "C5:w", marks="1:C; 2:F; 3:G; 4:C"), 90,
       [ask("Where are the chord symbols written?", "Akor simgeleri nereye yazılır?", ("above the staff", "dizeğin üstüne"), ("inside the clef", "anahtarın içine"), ("after the last bar", "son ölçüden sonraya")),
        ask("The melody notes are C E G. Which chord fits best?", "Ezgide do mi sol var. En uygun akor hangisi?", ("C", "do majör"), ("Dm", "re minör"), ("G7", "sol yedili")),
        ask("The melody notes are F A C. Which chord fits best?", "Ezgide fa la do var. En uygun akor hangisi?", ("F", "fa majör"), ("G", "sol majör"), ("Em", "mi minör")),
        ask("How long does a chord symbol hold?", "Bir akor simgesi ne zamana kadar geçerlidir?", ("until the next symbol", "sonraki simgeye kadar"), ("for one note only", "yalnız bir nota"), ("for one beat only", "yalnız bir vuruş"))])

lesson(("Reading ahead", "İleriyi okuma"),
       ("Look one bar ahead while you play.", "Çalarken bir ölçü ileriye bakın."),
       ("Check key and time first, then keep your eyes a bar ahead. Do not stop for a slip.",
        "Önce donanımı ve ölçü sayısını görün, sonra gözünüz bir ölçü ileride olsun. Takılınca durmayın."),
       play("treble", "4/4", "D4:q F#4:q A4:q D5:q", "C#5:q A4:q B4:q G4:q", "A4:q. G4:e F#4:q E4:q", "D4:w", keys="2#"), 70,
       [ask("What do you check before starting?", "Başlamadan önce neye bakarsınız?", ("key and time signature", "donanım ve ölçü sayısı"),
            ("only the last note", "yalnız son nota"), ("the page number", "sayfa numarası")),
        ask("F sharp and C sharp in the signature: which major key?", "Donanımda fa ve do diyez: hangi majör ton?",
            ("D major", "re majör"), ("G major", "sol majör"), ("A major", "la majör")),
        ask("You miss a note while reading. What now?", "Okurken bir notayı kaçırdınız. Ne yaparsınız?", ("keep the beat and go on", "vuruşu koruyup sürdürürüm"),
            ("start over each time", "her seferinde baştan başlarım"), ("speed up", "hızlanırım")),
        ask("Where do your eyes belong?", "Gözünüz nerede olmalı?", ("a little ahead", "biraz ileride"), ("on the last bar played", "çalınan son ölçüde"), ("on the title", "başlıkta"))])
