#!/bin/zsh
# Downloads a real language pack into a throwaway folder and checks detection and live preview. Needs the network.
set -euo pipefail
cd "${0:A:h}/.."
T=$(mktemp -d)
say -v Samantha -o $T/en.wav --data-format=LEI16@22050 "The train leaves at nine, so please be at the station a little early." &
say -v Mónica -o $T/es.wav --data-format=LEI16@22050 "Mañana vamos a la playa con mis hermanos y volvemos por la noche." &
say -v Lekha -o $T/hi.wav --data-format=LEI16@22050 "नमस्ते, मैं कल सुबह दिल्ली जा रहा हूँ और शाम को वापस आऊँगा।" &
wait
python3 -c "import wave,sys;w=wave.open(sys.argv[1],'wb');w.setparams((1,2,16000,0,'NONE',''));w.writeframes(bytes(96000))" $T/quiet.wav
PARROT_HOME=$T PARROT_SHOTS=$T PARROT_MIX="en,es,hi|$T/en.wav|$T/es.wav|$T/hi.wav|$T/quiet.wav" build/debug/Parrot.app/Contents/MacOS/Parrot & P=$!
( sleep 45; kill $P ) >/dev/null 2>&1 & W=$!
wait $P || echo "exit $?"; kill $W 2>/dev/null || true
defaults delete dev.parrot.test 2>/dev/null || true; rm -rf $T
