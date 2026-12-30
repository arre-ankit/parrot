#!/bin/zsh
# Runs the debug app on synthetic speech and sample history, and saves a picture of each screen.
# Uses a throwaway data folder; never pastes, records or touches the clipboard.
set -euo pipefail
cd "${0:A:h}/.."
OUT=${1:-build/shots}; T=$(mktemp -d); mkdir -p "$OUT"; OUT=${OUT:A}
say -v Samantha -o $T/a.wav --data-format=LEI16@22050 "Um, let's move the launch to Thursday. I will tell the design team, and can you check that the pricing page is ready?" &
say -v Samantha -o $T/b.wav --data-format=LEI16@22050 "Remember to book the train to Lisbon before Friday." &
wait
python3 - $T <<'P'
import json,sys,time,uuid,math,random
random.seed(4); now=time.time()-978307200; L=[]
S=[(26*3600,"com.apple.mail","Mail","Thanks for the quick turnaround. The second draft reads much better, and I have no further changes."),
(25*3600,"com.apple.Notes","Notes","Ideas for the workshop: start with a live demo, keep slides under ten, and leave twenty minutes for questions."),
(5*3600,"com.apple.MobileSMS","Messages","Running ten minutes late, order me a flat white please."),
(4*3600,"com.apple.mail","Mail","Could we move our call to three? I would like to read the numbers first."),
(3*3600,"com.apple.dt.Xcode","Xcode","Retry the download once if the checksum does not match, then show the error.")]
W="parrot launch design team page ship review draft notes meeting coffee garden signal colour tail feather song morning train ticket budget idea simple answer window letter".split()
for d in range(2,150):
    if random.random()<.45: S.append((d*86400+random.choice([0,0,1,9,12,14])*3600,"x","x","The parrot "+" ".join(random.choices(W,k=random.randint(4,60)))))
S.sort(key=lambda s:-s[0])
for ago,i,n,t in S:
    L.append(dict(id=str(uuid.uuid4()).upper(),date=now-ago,text=t,code="en",seconds=len(t)/15,appID=i,appName=n,delivery="pasted",hasAudio=True,
      bars=[max(.08,min(1,abs(math.sin(k*.5))*.6+random.random()*.4)) for k in range(44)]))
json.dump(L,open(sys.argv[1]+"/history.json","w"))
P
defaults delete dev.parrot.test 2>/dev/null || true
PARROT_HOME=$T PARROT_SPEAK=$T/b.wav,$T/a.wav PARROT_SHOTS=$OUT build/debug/Parrot.app/Contents/MacOS/Parrot & P=$!
( sleep 50; kill $P ) >/dev/null 2>&1 & W=$!
wait $P || echo "exit $?"
kill $W 2>/dev/null || true
defaults delete dev.parrot.test 2>/dev/null || true
rm -rf $T; ls "$OUT"
