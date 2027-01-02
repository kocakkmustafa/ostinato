# pt-BR reading

Fresh read of all 515 texts of `pt-BR.json` against `source.json` (English and Turkish), terms compared with the app's `pt-BR.gtr.json` / `pt-BR.json`.
Fixed: 25. `python3 -B check.py`: 515 texts, 12 languages, 0 errors.

## Fixes
- `pass.mute`: você toca duas vezes -> você toca o trecho duas vezes ('play it': object was lost)
- `bass-s0-m01-02.how`: não aperte a corda até uma oitava acima -> não estique a corda até uma oitava acima (tightening is not 'apertar' (pressing))
- `bass-s0-m02-01.how`: Marque com o pé -> Marque o tempo com o pé (missing object)
- `bass-s0-m05-01.how`: Apoie um pouco o primeiro tempo -> Dê um pouco mais de peso ao primeiro tempo ('apoiar' reads as resting a finger)
- `bass-s0-m05-06.how`: Se escorregar -> Se errar (naturalness)
- `bass-s1-m01-02.title`: Mais alto na corda E -> Mais acima na corda E ('mais alto' reads as louder)
- `bass-s1-m02-05.how`: nesse meio-tempo -> enquanto isso ('meio tempo' means half a beat here)
- `bass-s1-m03-01.goal`: Ir uma corda acima -> Ir uma corda para o agudo ('acima' can be read as the thicker string)
- `bass-s1-m04-01.goal`: duas cordas acima -> duas cordas para o agudo (same)
- `bass-s1-m03-04.how`: a quinta de baixo -> a quinta abaixo ('de baixo' reads as 'of the bass')
- `bass-s1-m05-05.title`: Passeio menor -> Caminhada menor ('passeio' is an outing, not a bass walk)
- `bass-s2-m01-04.how`: chegue por um semitom abaixo -> chegue vindo de um semitom abaixo (grammar)
- `bass-s2-m02-03.goal`: Segurar uma nota além do tempo -> Sustentar uma nota por cima do próximo tempo ('além do tempo' unclear; app wording)
- `bass-s2-m04-06.how`: dois de A, E, D e dois de A -> dois de A, um de E, um de D e dois de A (bar counts of E and D unclear)
- `bass-s3-m01-02.how`: uma corda abaixo -> uma corda mais para o grave ('abaixo' can be read as physically below)
- `bass-s3-m01-04.how`: Vá C E -> Siga C E (grammar)
- `bass-s3-m03-01.how`: Comece a fundamental com o médio -> Comece com o médio na fundamental (grammar)
- `bass-s3-m03-04.goal`: de uma sétima dominante -> de um acorde de sétima dominante (read as an interval)
- `bass-s3-m03-05.how`: Em maj7 a sétima -> No maj7, a sétima ('Em maj7' reads as the E minor chord)
- `bass-s3-m04-06.title`: Linha com aproximações -> Acompanhamento com aproximações ('backing' term consistency)
- `bass-s4-m01.module`: Mais alto no braço -> Mais acima no braço ('mais alto' reads as louder)
- `bass-s4-m01-03.title`: C maior mais alto -> C maior mais acima no braço (read as 'louder C major')
- `bass-s4-m01-06.title`: no alto -> mais acima no braço (unclear)
- `bass-s4-m04-04.pass`: O slide se ouve -> Dá para ouvir o slide (naturalness)
- `bass-s4-m04-06.how`: e marque o que o compasso faz antes de começar -> e, antes de começar, marque o que o compasso faz ('antes de começar' attached to the bar)

## Open
- `bass-s0-m04-03.how`: follows the English "thicker string below"; on a held bass it is physically above (already in SOURCE-FAULTS.md).
- `bass-s2-m03-01.how`: counts "ta-ca-ti-ca" (English "one e and a", Turkish "ta ka di mi"); a local teacher should confirm.
- `walking`, `shuffle`, `slide`, `hammer-on`, `pull-off`, `virada` (fill): usage choices, not confirmed by a Brazilian bass player.
- No native speaker checked it; nothing was seen on a screen.

`course.title` was added after this reading.
