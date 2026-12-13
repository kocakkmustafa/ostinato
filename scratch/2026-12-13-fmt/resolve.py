import re
d='scratch/2026-12-13-fmt/'
def rd(n): return open(d+n).read()
def conflicts(s): return list(re.finditer(r'<<<<<<< [^\n]*\n(.*?)=======\n(.*?)>>>>>>> [^\n]*\n',s,re.S))
# evidence: theirs
s=rd('evidence_capture_test.dart.out'); m=conflicts(s); assert len(m)==1
s=s[:m[0].start()]+m[0].group(2)+s[m[0].end():]
open(d+'evidence_capture_test.dart.res','w').write(s)
# real_content
s=rd('real_content_overflow_test.dart.out'); m=conflicts(s)[0]
ours=m.group(1)
cut=ours.index('\n          if (l.kind == LessonKind.guide')
new=ours[:cut]+'\n'
rest=s[m.end():]
# remove one closing brace line (the if's close)
assert rest.startswith('          }\n')
rest=rest[len('          }\n'):]
s=s[:m.start()]+new+rest
open(d+'real_content_overflow_test.dart.res','w').write(s)
# reachable
s=rd('reachable_screens_test.dart.out'); ms=conflicts(s); assert len(ms)==2
m2,m1=ms[1],ms[0]
o2=m2.group(1); t2=m2.group(2)
i=o2.index('            // ⭐ KURULUM')
new2=o2[:i]+'            // Kurulum kontrolü ekranı kaldırıldı (OST-074): dersten kamera akışı yok.\n'
s=s[:m2.start()]+new2+s[m2.end():]
o1=m1.group(1)
new1=o1.replace('const int floorFromLaunch = 16;','const int floorFromLaunch = 15; // OST-074: 16 → 15')
s=s[:m1.start()]+new1+s[m1.end():]
open(d+'reachable_screens_test.dart.res','w').write(s)
for f,dst in [('evidence_capture_test.dart','tools/evidence/'),('real_content_overflow_test.dart','test/'),('reachable_screens_test.dart','test/')]:
    open(dst+f,'w').write(rd(f+'.res'))
for f,dst in [('lesson_scored_screen.dart','lib/app/screens/'),('library_starters_test.dart','test/')]:
    open(dst+f,'w').write(rd(f+'.out'))
