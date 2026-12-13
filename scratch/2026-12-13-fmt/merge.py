import subprocess, os, sys, shutil
d='scratch/2026-12-13-fmt'
files=['lib/app/screens/lesson_scored_screen.dart','test/library_starters_test.dart','test/real_content_overflow_test.dart','tools/evidence/evidence_capture_test.dart','test/reachable_screens_test.dart']
env=dict(os.environ); env['PATH']=os.path.expanduser('~/.cargo/bin')+':'+env['PATH']
for f in files:
    n=os.path.basename(f)
    main=subprocess.check_output(['git','show','origin/main:'+f])
    open(f'{d}/{n}.main','wb').write(main)
    open(f'{d}/{n}.base','wb').write(main)
    subprocess.run(['dart','format',f'{d}/{n}.base'],capture_output=True)
    shutil.copy(f'{d}/{n}.main',f'{d}/{n}.out')
    r=subprocess.run(['git','merge-file',f'{d}/{n}.out',f'{d}/{n}.base',f],capture_output=True)
    print(n,'conflicts',r.returncode)
