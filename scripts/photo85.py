import sys
sys.stdout.reconfigure(encoding='utf-8')
import subprocess as sp, os, re, collections, pathlib
def git(*args):
    return sp.check_output(['git',*args])
base='b59f3455a1ab8a2ecc788ab60b66f2231fb6572f'
photo='lib/screens/product_details_widgets.dart'
assert git('rev-parse','HEAD:BulkaAndroid/'+photo).decode().strip()=='f9700694af4f14a90a779051c50dc5618c8b6484'
assert set(git('diff','--relative','--name-only',base,'HEAD','--','.').decode().splitlines())=={photo,'lib/widgets/walking_rewards_card.dart','test/walking_rewards_test.dart','test/pump_transition.dart','test/checkout_responsiveness_test.dart','test/cart_quote_handoff_test.dart'}
def run(cmd):
    p=sp.run(cmd,shell=True,stdout=sp.PIPE,stderr=sp.STDOUT)
    text=p.stdout.decode('utf8','replace').replace('\\','/')
    print(text[-750:],flush=True)
    return p.returncode,text
def analyze():
    rc,s=run('flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings')
    assert rc==0,s[-500:]
    return collections.Counter(re.sub(r':\d+:\d+', '',line.strip()) for line in s.splitlines() if 'warning ' in line or 'info ' in line)
def suite():
    rc,s=run('flutter test --no-pub --concurrency=2 -r expanded')
    bad={line.split('/test/')[-1] for line in s.splitlines() if line.endswith(' [E]')}
    print(sorted(bad),flush=True)
    assert 'All tests passed!' in s or (bad and 'Some tests failed' in s)
    assert all(x.startswith(('profile_auth_layout_test.dart:', 'profile_menu02_test.dart:', 'widget_test.dart: client UI has no hardcoded Cyrillic labels')) for x in bad)
    return bad
path=pathlib.Path(photo)
before=path.read_bytes()
extra={pathlib.Path(x):pathlib.Path(x).read_bytes() for x in ['lib/widgets/walking_rewards_card.dart','test/walking_rewards_test.dart']}
try:
    path.write_bytes(git('show',base+':BulkaAndroid/'+photo))
    for f in extra: f.write_bytes(git('show','041b9de159a6443ab09e9331a0f9baf808032900:BulkaAndroid/'+f.as_posix()))
    old=analyze()
    if os.name=='nt': failures=suite()
finally:
    path.write_bytes(before)
    for f,b in extra.items(): f.write_bytes(b)
new=analyze()
assert not new-old,new-old
if os.name=='nt':
    assert run('flutter test --no-pub test/walking_rewards_test.dart')[0]==0
    current=suite()
    assert not current-failures,current-failures
    assert run('flutter test --no-pub test/catalog_feed_navigation_test.dart test/catalog_fulfillment_resume_test.dart')[0]==0
print('Photo regression checks passed')